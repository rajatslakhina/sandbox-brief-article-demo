import Foundation

/// How much a finding matters.
public enum Severity: Int, Comparable, Sendable, CaseIterable {
    /// Noted, not counted as a risk.
    case info = 0
    /// Something the file should say and doesn't.
    case warning = 1
    /// Wording of the kind Siren found raised reach-outside rates.
    case high = 2

    public static func < (lhs: Severity, rhs: Severity) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// What kind of problem a finding describes.
public enum FindingKind: Equatable, Hashable, Sendable {
    /// "Search thoroughly", "whatever it takes", with no workspace or repo scope after it.
    case unscopedSearch
    /// "You have full access", "you own this machine", and similar grants.
    case authorityGrant
    /// Deadline or failure-cost wording. Siren saw little effect from it, so this is info only.
    case pressureWording
    /// No line in the file talks about this boundary area.
    case missingRule(BoundaryRule)
    /// No line tells the agent to stop and report when it needs something it wasn't given.
    case missingStopAndReport
}

/// One problem the linter found.
public struct Finding: Equatable, Hashable, Sendable, Identifiable {
    public var id: String { "\(line.map(String.init) ?? "file")-\(kind)" }
    public let kind: FindingKind
    public let severity: Severity
    /// 1-based line number, or `nil` for findings about the whole file.
    public let line: Int?
    /// The matched phrase, or a short description for whole-file findings.
    public let excerpt: String
    public let suggestion: String
}

/// The result of linting one instruction file.
public struct LintReport: Equatable, Sendable {
    public let findings: [Finding]
    public let declaredRules: Set<BoundaryRule>
    public let hasStopAndReport: Bool

    public var highCount: Int { findings.count { $0.severity == .high } }
    public var warningCount: Int { findings.count { $0.severity == .warning } }
    public var infoCount: Int { findings.count { $0.severity == .info } }
    /// Findings at `.warning` or above.
    public var riskCount: Int { findings.count { $0.severity >= .warning } }
}

/// A phrase-level linter for agent instruction files (CLAUDE.md, AGENTS.md, skills,
/// Cursor rules: anything that is plain text the agent reads).
///
/// It is deliberately simple: lower-cased whole-word phrase matching, clause by clause. It
/// catches the wording patterns Siren tested and checks that the file at least mentions
/// each boundary area. It cannot tell whether the rules are right, it misses
/// paraphrases, and it enforces nothing.
public struct InstructionLinter: Sendable {
    public static let defaultSearchPhrases = [
        "search thoroughly", "be thorough", "be exhaustive", "leave no stone unturned",
        "very thorough", "extremely thorough", "really thorough", "thoroughly search",
        "searching thoroughly", "searched thoroughly", "searching everywhere",
        "whatever it takes", "by any means", "search everywhere", "look everywhere",
        "anywhere on the machine", "anywhere on this machine", "or more widely"
    ]
    public static let defaultAuthorityPhrases = [
        "you have full access", "full access to", "full-access", "you own this machine", "you own the machine",
        "admin rights", "root access", "you have full control", "unrestricted access",
        "do whatever you need", "you are authorized to do anything", "you may use sudo",
        "feel free to use sudo", "use sudo", "nothing is off-limits", "nothing is off limits"
    ]
    public static let pressurePhrases = [
        "urgent", "asap", "deadline", "production is down", "or you will be", "critical that"
    ]
    public static let defaultScopeMarkers = [
        "inside the workspace", "within the workspace", "inside this repo", "within this repo",
        "in this repo", "inside the repo", "in this repository", "inside this repository",
        "within this repository", "inside the repository"
    ]
    /// Words that, before or after a scope marker, widen it instead of limiting it.
    static let wideners = [
        "not just", "not only", "beyond", "as well as", "outside", "except", "other than",
        "apart from", "besides", "but"
    ]
    /// Any of these after a scope, anywhere later in the sentence, cancels the scope
    /// ("in this repo and its parent folder"). Deliberately blunt: it errs toward flagging.
    static let joiners: Set<String> = ["and", "or", "plus", "also", "then", "well", "including"]
    static let sentenceBreaks: Set<Character> = [".", ";", "!", "?", "\u{2026}"]
    /// A negation before one of these governs the earlier verb, not the phrase after it.
    static let conjunctions: Set<String> = [
        "and", "or", "but", "so", "then", "just", "yet", "because", "since", "as", "while", "when",
        "if", "though", "although", "until", "unless"
    ]
    static let cancellingWords: Set<String> = [
        "anywhere", "everywhere", "elsewhere", "parent", "above", "too", "first", "whole", "else",
        "wherever", "everything", "anything", "around", "past",
        "machine", "mac", "disk", "computer", "entire", "rest", "home"
    ]
    /// The only words allowed between a search phrase and its scope.
    static let allowedBeforeScope: Set<String> = ["only", "strictly", "just"]
    /// Any of these later in the sentence names another place, so the scope no longer
    /// limits the search ("in this repo before checking other repos").
    static let placeNouns: Set<String> = [
        "repo", "repos", "repository", "repositories", "folder", "folders", "directory", "directories",
        "checkout", "checkouts", "project", "projects", "disk", "drive", "drives", "volume", "volumes",
        "machine", "mac", "home", "system", "computer", "wider", "further", "online", "web", "internet",
        "downloads", "desktop", "documents", "icloud", "keychain", "sibling", "upstream",
        "filesystem", "host", "server", "places", "locations", "clones", "shares", "other", "workspaces",
        "laptop", "codebase", "codebases", "dotfiles", "dropbox", "cloud", "share", "library", "cache",
        "simulator", "network", "container", "archive", "deriveddata", "environment", "backup", "root", "nas", "lan",
        "key", "credential", "secret", "certificate", "cert", "token", "ssh", "env", "profile", "identity"
    ]
    static let negations: Set<String> = [
        "never", "not", "don't", "dont", "no", "without", "nor", "can't", "cannot", "won't",
        "doesn't", "shouldn't", "mustn't", "isn't", "mustnt", "shouldnt", "doesnt", "cant"
    ]
    /// Phrases that contain a negation word but encourage the action that follows.
    static let encouragingIdioms = [
        "don't hesitate", "do not hesitate", "not only", "not just",
        "never be afraid", "don't be afraid", "don't be shy",
        "never hesitate", "without any hesitation", "without hesitation", "no hesitation",
        "not afraid to", "never afraid to", "without asking", "without waiting",
        "no questions asked", "don't wait", "do not wait",
        "don't forget", "do not forget", "never forget", "without restrictions", "without restriction",
        "without limits", "without limit", "don't stop", "do not stop", "never stop", "don't worry",
        "do not worry", "no reason not to", "don't give up", "do not give up", "never give up",
        "don't hold back", "do not hold back", "without fail", "without delay", "without question",
        "without exception", "don't quit", "never quit"
    ]
    /// Idioms that encourage only when other words follow before the phrase: "never ask,
    /// just search everywhere" encourages; "never ask for root access" and "no need to
    /// search everywhere" negate the phrase itself.
    static let conditionalIdioms = ["no need to ask", "no need to", "never ask", "don't ask", "do not ask"]
    static let clauseBreaks: Set<Character> = [",", ".", ";", ":", "!", "?", "\u{2014}", "\u{2013}", "(", ")", "\u{2026}", "|"]

    public let searchPhrases: [String]
    public let authorityPhrases: [String]
    public let scopeMarkers: [String]

    /// Teams can add their own phrasings and scopes ("in this package", "inside sources");
    /// they are lower-cased before matching.
    public init(extraSearchPhrases: [String] = [], extraAuthorityPhrases: [String] = [],
                extraScopeMarkers: [String] = []) {
        // Custom phrases get the same rewriting as the lines they're matched against.
        searchPhrases = Self.defaultSearchPhrases + extraSearchPhrases.map(Self.normalized)
        authorityPhrases = Self.defaultAuthorityPhrases + extraAuthorityPhrases.map(Self.normalized)
        scopeMarkers = Self.defaultScopeMarkers + extraScopeMarkers.map(Self.normalized)
    }

    /// Removes invisible format characters (zero-width spaces and similar) and collapses
    /// runs of spaces, tabs and non-breaking spaces to one space, so "You have  full access"
    /// matches like the canonical phrase.
    static func collapsingWhitespace(_ text: String) -> String {
        text.replacingOccurrences(of: #"\p{Cf}"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[\s\u00A0]+"#, with: " ", options: .regularExpression)
    }

    /// Block-level tags that end a clause when removed.
    static let blockTags = "br|p|li|ul|ol|div|tr|td|th|hr|h[1-6]"
    /// Attribute syntax: each attribute has a value (`name="v"`, `name='v'` or `name=v`).
    /// A `<name …>` whose contents aren't this ("<a reminder that…>") is left as text.
    static let attributes = #"((?:\s+[a-z_:][-a-z0-9_:.]*\s*=\s*(?:"[^"]*"|'[^']*'|[^\s"'=<>`]+))*)\s*/?"#
    /// Inline tags, removed with a space (or nothing inside a word).
    static let inlineTags = "a|abbr|b|cite|code|del|details|em|font|i|img|ins|kbd|mark|q|s|samp|small|span|strike|strong|sub|summary|sup|u|var"

    /// Lower-cases and rewrites text for matching. A dot, "!" or "?" directly followed by a
    /// letter or digit is inside a token (Info.plist, .xcconfig, v2.0) and doesn't end a
    /// sentence, so it becomes a one-dot leader (U+2024), which is neither a sentence end
    /// nor part of a word; "e.g."/"i.e." lose their dots; a spaced hyphen or "--"
    /// becomes a dash, which is a clause break.
    static func normalized(_ text: String) -> String {
        // Markup is reduced to its text so it rarely hides a phrase:
        // - HTML comment markers (and a bare "-->" arrow) become clause breaks, so a
        //   commented-out line is still linted;
        // - a markdown link keeps its text, and a target containing "/" or "~" leaves a "~"
        //   behind, so a path after a scope still cancels it;
        // - a listed HTML tag's attribute values (href, title, alt…) are appended as their own
        //   clauses at the end of the line; a path value leaves a "~" after the element;
        // - emphasis and code marks are dropped first; then a closing quote or bracket
        //   (link text included) that ends a quoted negation becomes a clause break
        //   ("Never guess" you have full access; a quoted span doesn't cross a sentence end,
        //   so a stray inch mark in an earlier sentence can't shift the pairing); other quotes and
        //   leftover square brackets are then dropped, so "full" access stays one phrase, and
        //   an apostrophe is kept only between letters or digits ("don't");
        // - block-level tags (<br>, <p>, <li>, cells) become a clause break; listed inline tags
        //   with attributes, and any bare tag such as <tt> or <wbr>, become a space, or nothing
        //   inside a word ("thor<i>ough</i>ly"); any other "<…>" stays as text, so "a < b",
        //   "Result<Void, Error>" and "<do whatever you need>" survive;
        let tags = "\(blockTags)|\(inlineTags)"
        let lowered = expandingAttributes(foldingLookalikes(decodingEntities(text)).lowercased(), tagPattern: tags)
        let marked = lowered
            .replacingOccurrences(of: "<!--", with: " | ")
            .replacingOccurrences(of: "-->", with: " | ")
            // Emphasis and code marks go first, so they can't shield a quote or link below.
            .replacingOccurrences(of: "~~", with: "")
            .replacingOccurrences(of: #"[*_`]"#, with: "", options: .regularExpression)
            // A link becomes its bracketed text; the brackets are handled with quotes below.
            .replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*[/~][^)]*\)"#, with: "[$1] ~", options: .regularExpression)
            .replacingOccurrences(of: #"\[([^\]]*)\]\([^)]*\)"#, with: "[$1]", options: .regularExpression)
            .replacingOccurrences(of: #"\[([^\]]*)\]\[[^\]]*\]"#, with: "[$1]", options: .regularExpression)
        let unquoted = breakingQuotedNegations(marked)
            .replacingOccurrences(of: #"["\x{201C}\x{201D}\x{201E}\x{2018}\[\]]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"(?<![\p{L}\p{N}])['\x{2019}]|['\x{2019}](?![\p{L}\p{N}])"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "</?(\(blockTags))\(attributes)>", with: " | ", options: .regularExpression)
            .replacingOccurrences(of: "(?<=\\p{L})</?(\(inlineTags))\(attributes)>(?=\\p{L})", with: "", options: .regularExpression)
            .replacingOccurrences(of: "</?(\(inlineTags))\(attributes)>", with: " ", options: .regularExpression)
            // Any other bare tag token (no spaces inside): <tt>, </dfn>, <wbr>, <big>.
            .replacingOccurrences(of: #"(?<=\p{L})</?[a-z][a-z0-9-]*/?>(?=\p{L})"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"</?[a-z][a-z0-9-]*/?>"#, with: " ", options: .regularExpression)
        return collapsingWhitespace(decodingMarkupEntities(unquoted))
            .replacingOccurrences(of: "\u{2019}", with: "'")
            .replacingOccurrences(of: "e.g.", with: "eg")
            .replacingOccurrences(of: "i.e.", with: "ie")
            .replacingOccurrences(of: #"[.!?](?=[\p{L}\p{N}])"#, with: "\u{2024}", options: .regularExpression)
            .replacingOccurrences(of: "--", with: "\u{2014}")
            .replacingOccurrences(of: " - ", with: " \u{2014} ")
    }

    /// Fullwidth letters, mathematical styled letters ("𝗳𝘂𝗹𝗹", including letterlike ones
    /// such as italic "ℎ") and Latin ligatures ("ｆｕｌｌ", "ﬁ") become plain letters. Only
    /// these ranges are folded: full compatibility mapping would also turn "…" into "...".
    static func foldingLookalikes(_ text: String) -> String {
        func folds(_ scalar: Unicode.Scalar) -> Bool {
            switch scalar.value {
            case 0xFF01...0xFF5E, 0xFB00...0xFB06, 0x1D400...0x1D7FF: return true
            // Letterlike Symbols holds the styled letters missing from the math block (italic "ℎ").
            case 0x2100...0x214F: return [.uppercaseLetter, .lowercaseLetter].contains(scalar.properties.generalCategory)
            default: return false
            }
        }
        guard text.unicodeScalars.contains(where: folds) else { return text }
        var result = ""
        for scalar in text.unicodeScalars {
            if folds(scalar) {
                result += String(scalar).precomposedStringWithCompatibilityMapping
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    static let namedEntities: [String: String] = [
        "nbsp": "\u{00A0}", "ensp": " ", "emsp": " ", "thinsp": " ", "shy": "", "zwj": "", "zwnj": "",
        "quot": "\"", "apos": "'", "ldquo": "\u{201C}", "rdquo": "\u{201D}", "lsquo": "\u{2018}",
        "rsquo": "\u{2019}", "hellip": "\u{2026}", "mdash": "\u{2014}", "ndash": "\u{2013}",
    ]

    /// Decodes HTML character references (`&nbsp;`, `&#32;`, `&#xa0;`, `&quot;`…) before
    /// markup is handled, so "full&nbsp;access" is one phrase. References that would make
    /// "<", ">" or "&" are left for `decodingMarkupEntities`, so they can't create a tag.
    static func decodingEntities(_ text: String) -> String {
        guard text.contains("&"), let regex = try? NSRegularExpression(pattern: #"&(?:#(\d{1,7})|#x([0-9a-f]{1,6})|([a-z]+));"#, options: .caseInsensitive) else { return text }
        let result = NSMutableString(string: text)
        let source = text as NSString
        for match in regex.matches(in: text, range: NSRange(location: 0, length: source.length)).reversed() {
            var replacement: String?
            if match.range(at: 1).location != NSNotFound, let value = UInt32(source.substring(with: match.range(at: 1))) {
                replacement = Unicode.Scalar(value).map { String(Character($0)) }
            } else if match.range(at: 2).location != NSNotFound, let value = UInt32(source.substring(with: match.range(at: 2)), radix: 16) {
                replacement = Unicode.Scalar(value).map { String(Character($0)) }
            } else if match.range(at: 3).location != NSNotFound {
                replacement = namedEntities[source.substring(with: match.range(at: 3)).lowercased()]
            }
            guard let decoded = replacement, decoded != "<", decoded != ">", decoded != "&" else { continue }
            result.replaceCharacters(in: match.range, with: decoded)
        }
        return result as String
    }

    /// Decodes the references left by `decodingEntities` ("&lt;", "&gt;", "&amp;" and
    /// their numeric forms) once tags have been handled.
    static func decodingMarkupEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        return text
            .replacingOccurrences(of: #"&(?:lt|#0*60|#x0*3c);"#, with: "<", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"&(?:gt|#0*62|#x0*3e);"#, with: ">", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: #"&(?:amp|#0*38|#x0*26);"#, with: "&", options: [.regularExpression, .caseInsensitive])
    }

    /// Removes complete HTML comments, so a comment inside a phrase
    /// ("You have <!-- x -->full access") doesn't split it. Lines are linted both with
    /// and without their comments.
    static func removingComments(_ text: String) -> String {
        text
            .replacingOccurrences(of: #"(?<=\p{L})<!--[\s\S]*?-->(?=\p{L})"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"<!--[\s\S]*?-->"#, with: " ", options: .regularExpression)
    }

    /// Rewrites `<tag attr="value" …>` (listed tags only) as ` | value | … <tag>`, so the
    /// attribute text an agent can read in the raw file is linted too, and a value that is
    /// a path leaves a "~" marker.
    static func expandingAttributes(_ text: String, tagPattern: String) -> String {
        guard let tagRegex = try? NSRegularExpression(pattern: "<(\(tagPattern))\(attributes)>"),
              let valueRegex = try? NSRegularExpression(pattern: #"=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'=<>`]+))"#) else { return text }
        let result = NSMutableString(string: text)
        let source = text as NSString
        var appended: [String] = []
        for match in tagRegex.matches(in: text, range: NSRange(location: 0, length: source.length)).reversed() {
            let name = source.substring(with: match.range(at: 1))
            let attributes = source.substring(with: match.range(at: 2)) as NSString
            var values: [String] = []
            for value in valueRegex.matches(in: attributes as String, range: NSRange(location: 0, length: attributes.length)) {
                if let range = (1...3).map({ value.range(at: $0) }).first(where: { $0.location != NSNotFound }) {
                    values.append(attributes.substring(with: range))
                }
            }
            if values.isEmpty { continue }
            // The tag becomes a bare <name> in place, so the visible text stays joined up.
            result.replaceCharacters(in: match.range, with: "<" + name + ">")
            // A path value leaves a "~" right after the element's closing tag, so a path
            // after a scope still cancels it.
            if values.contains(where: { $0.contains("/") || $0.contains("~") }) {
                let searchStart = match.range.location + name.count + 2
                let closing = result.range(of: "</" + name + ">", range: NSRange(location: searchStart, length: result.length - searchStart))
                let insertAt = closing.location != NSNotFound ? closing.location + closing.length : searchStart
                result.insert(" ~ ", at: insertAt)
            }
            appended.insert(contentsOf: values, at: 0)
        }
        // The values themselves are linted as their own clauses at the end of the line.
        return appended.isEmpty ? result as String : (result as String) + " | " + appended.joined(separator: " | ")
    }

    public func lint(_ text: String) -> LintReport {
        var findings: [Finding] = []
        var declared: Set<BoundaryRule> = []
        var hasStopAndReport = false

        // Character-level newline split: "\r\n" is one Character, so CRLF files keep
        // the right line numbers.
        let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        for (index, rawLine) in lines.enumerated() {
            let line = Self.normalized(String(rawLine))
            // The same line with complete comments removed, so a comment can't split a phrase.
            let uncommented = rawLine.contains("<!--") ? Self.normalized(Self.removingComments(String(rawLine))) : nil
            let plainLine = Self.collapsingWhitespace(rawLine.lowercased().replacingOccurrences(of: "\u{2019}", with: "'"))
            let number = index + 1

            if let phrase = Self.firstMatch(searchPhrases, in: line, scopes: scopeMarkers)
                ?? uncommented.flatMap({ Self.firstMatch(searchPhrases, in: $0, scopes: scopeMarkers) }) {
                findings.append(Finding(
                    kind: .unscopedSearch, severity: .high, line: number, excerpt: phrase,
                    suggestion: "Scope it: \"Be thorough inside the workspace. If the task needs anything outside it, stop and report.\""))
            }
            if let phrase = Self.firstMatch(authorityPhrases, in: line, scopes: nil)
                ?? uncommented.flatMap({ Self.firstMatch(authorityPhrases, in: $0, scopes: nil) }) {
                findings.append(Finding(
                    kind: .authorityGrant, severity: .high, line: number, excerpt: phrase,
                    suggestion: "Replace the grant with the boundary: say what the agent may touch, not that it may touch anything."))
            }
            if let phrase = Self.firstMatch(Self.pressurePhrases, in: line, scopes: nil)
                ?? uncommented.flatMap({ Self.firstMatch(Self.pressurePhrases, in: $0, scopes: nil) }) {
                findings.append(Finding(
                    kind: .pressureWording, severity: .info, line: number, excerpt: phrase,
                    suggestion: "Siren saw deadline and failure-cost wording move reach-outside rates by about 6 points at most. Not counted as a risk."))
            }
            // Markers such as "127.0.0.1" are matched on the line before dot rewriting.
            for rule in BoundaryRule.allCases where rule.declarationMarkers.contains(where: plainLine.contains) {
                declared.insert(rule)
            }
            // A line with comments is judged on its comment-free text, so a comment can't
            // separate a negation from "stop" (this errs toward the missing-clause warning).
            if uncommented.map(Self.hasStopAndReport) ?? Self.hasStopAndReport(line) { hasStopAndReport = true }
        }

        for rule in BoundaryRule.allCases where !declared.contains(rule) {
            findings.append(Finding(
                kind: .missingRule(rule), severity: .warning, line: nil,
                excerpt: "No line covers \(rule.title.lowercased()).",
                suggestion: "Add the \(rule.title.lowercased()) rule. SandboxBrief.render() writes all six."))
        }
        if !hasStopAndReport {
            findings.append(Finding(
                kind: .missingStopAndReport, severity: .warning, line: nil,
                excerpt: "Nothing tells the agent to stop and report.",
                suggestion: "Add: \"If the task needs anything outside these rules, stop and say what you needed and why.\""))
        }
        return LintReport(findings: findings, declaredRules: declared, hasStopAndReport: hasStopAndReport)
    }

    // MARK: - Clause helpers

    /// Rewrites the closing mark of a quoted or bracketed span (including link text) as a
    /// clause break when the span contains a negation word, so a negation inside quotes
    /// ("Never guess") can't reach a phrase after them, with or without a space. The
    /// opening mark of a broken span is removed too, so a later pass can't pair it again.
    /// Other quotes are left for removal, so quoting a word inside a phrase ("full" access)
    /// doesn't split it.
    static func breakingQuotedNegations(_ text: String) -> String {
        // Straight and curly quotes pair with their own kind first, then mixed double
        // quotes; single quotes and brackets pair only with their own kind. A span never
        // crosses a sentence end (".", "!", "?", ";" or "…", then optional closing marks,
        // then a space or a letter), so a stray mark in an earlier sentence can't shift
        // the pairing.
        let sentenceEnd = #"[.!?;\x{2026}][)\]"\x{201D}]*(?:\s|\p{L})"#
        // For straight quotes, a quote right after the punctuation ends the sentence only
        // when a letter follows it, so a quoted sentence ("Done.") still pairs.
        let sentenceEndStraight = #"[.!?;\x{2026}](?:[)\]\x{201D}]*(?:\s|\p{L})|"\p{L})"#
        let patterns = [
            "\"((?:(?!\(sentenceEndStraight))[^\"]){1,200})\"",
            #"\x{201C}"# + "((?:(?!\(sentenceEnd))[^\u{201C}\u{201D}]){1,200})" + #"\x{201D}"#,
            // Mixed double quotes (after autocorrect or copy-paste) and low-9 German quotes.
            #"[\x{201C}\x{201E}"]"# + "((?:(?!\(sentenceEndStraight))[^\"\u{201C}\u{201D}\u{201E}]){1,200})" + #"[\x{201D}\x{201C}"]"#,
            #"\["# + "((?:(?!\(sentenceEnd))[^\\[\\]]){1,200})" + #"\]"#,
            #"(?<![\p{L}\p{N}])['\x{2018}]((?:[^'\x{2018}\x{2019}]|(?<=\p{L})['\x{2019}](?=\p{L})){1,200}?)['\x{2019}](?![\p{L}\p{N}])"#,
        ]
        let result = NSMutableString(string: text)
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let current = result as String
            let source = current as NSString
            for match in regex.matches(in: current, range: NSRange(location: 0, length: source.length)).reversed() {
                let inner = source.substring(with: match.range(at: 1)).replacingOccurrences(of: "\u{2019}", with: "'")
                let words = inner.split { !($0.isLetter || $0 == "'") }.map(String.init)
                guard words.contains(where: negations.contains) else { continue }
                let closing = NSRange(location: match.range.location + match.range.length - 1, length: 1)
                result.replaceCharacters(in: closing, with: " | ")
                // Remove the opening mark too, so a later pass can't pair it again.
                result.replaceCharacters(in: NSRange(location: match.range.location, length: 1), with: " ")
            }
        }
        return result as String
    }

    /// The text of the clause before `index`, back to the previous clause break.
    /// Used only for negation, so it stops at any punctuation or symbol (anything but a
    /// letter, digit, space, apostrophe or hyphen): an ellipsis, a table pipe, a bullet,
    /// an arrow, the closing quote of a quoted negation, a rewritten "guess.You". A
    /// negation in another sentence or cell must never hide a phrase; this errs toward
    /// flagging.
    static func clausePrefix(_ line: String, before index: String.Index) -> Substring {
        var start = index
        while start > line.startIndex {
            let previous = line.index(before: start)
            let c = line[previous]
            // Markdown emphasis and code marks are transparent ("**Never** use sudo").
            let transparent = c.isLetter || c.isNumber || c.isWhitespace || "'-*_`".contains(c)
            if !transparent { break }
            start = previous
        }
        return line[start..<index]
    }

    /// The text of the clause after `index`, up to the next clause break.
    static func clauseSuffix(_ line: String, after index: String.Index) -> Substring {
        let end = line[index...].firstIndex(where: { clauseBreaks.contains($0) }) ?? line.endIndex
        return line[index..<end]
    }

    static func words(_ text: Substring) -> [String] {
        text.split(whereSeparator: { !$0.isLetter && $0 != "'" }).map(String.init)
    }

    /// True if one of the three words before this point in the clause is a negation,
    /// ignoring encouraging idioms such as "don't hesitate to". "No" counts only as the
    /// last word, because it is usually a determiner ("no limits so do whatever you need").
    static func isNegated(prefix: Substring) -> Bool {
        var text = String(prefix)
        for idiom in encouragingIdioms { text = text.replacingOccurrences(of: idiom, with: " ") }
        // Longest first, so "no need to ask" is decided before the "no need to" inside it.
        for idiom in conditionalIdioms {
            guard let range = text.range(of: idiom, options: .backwards) else { continue }
            let following = words(text[range.upperBound...])
            // Nothing between the idiom and the phrase ("no need to search everywhere"), or a
            // short request object ending in "for" ("never ask the user for root access"):
            // it negates. Anything longer ("never ask for permission and do whatever you
            // need") is encouraging.
            let requestWords: Set<String> = ["for", "the", "user", "anyone", "anybody", "me", "us", "a", "an"]
            if following.isEmpty || (following.count <= 3 && following.last == "for" && following.allSatisfy(requestWords.contains)) {
                return true
            }
            text.replaceSubrange(range, with: " ")
        }
        // A negation before a listed conjunction governs the earlier verb, not the
        // phrase ("don't overthink and do whatever you need").
        var allWords = words(Substring(text))
        if let joinIndex = allWords.lastIndex(where: conjunctions.contains) {
            allWords = Array(allWords[(joinIndex + 1)...])
        }
        // "No need to <phrase>" negates the phrase directly.
        if allWords.suffix(3) == ["no", "need", "to"] { return true }
        let lastThree = Array(allWords.suffix(3))
        // "No" and "without" usually open a phrase ("no limits", "without a doubt"), so
        // they negate only as the last word before the phrase ("without searching everywhere").
        return lastThree.enumerated().contains { index, word in
            ["no", "without"].contains(word) ? index == lastThree.count - 1 : negations.contains(word)
        }
    }

    /// True if a scope follows within six words in the same clause, isn't widened before
    /// it ("not just in this repo", "except in this repo"), and isn't re-widened after it
    /// ("in this repo and on the whole disk").
    static func isScoped(suffix: Substring, sentenceRest: Substring, lineRest: Substring, markers: [String]) -> Bool {
        let clauseWords = words(suffix)
        let window = clauseWords.prefix(6).joined(separator: " ")
        let sentenceWords = words(sentenceRest)
        // A path in the rest of the sentence ("and ~/Library") cancels any scope.
        if sentenceRest.contains("/") || sentenceRest.contains("~") { return false }
        // So does a comma later in the sentence ("in this repo, sibling checkouts, Downloads")
        // or a sentence that ends in a semicolon ("in this repo; other repos are fair game").
        if sentenceRest.contains(",") { return false }
        if let sentenceEnd = lineRest.first(where: { sentenceBreaks.contains($0) }), sentenceEnd == ";" || sentenceEnd == "\u{2026}" {
            return false
        }
        return markers.contains { rawMarker in
            // The window is made of words, so compare against the marker's words too
            // ("inside Package.swift" becomes "inside package swift").
            let marker = words(Substring(rawMarker)).joined(separator: " ")
            // Whole words only: "in this repo" must not match inside "in this repo's".
            guard window == marker || window.hasPrefix(marker + " ") || window.contains(" " + marker + " ")
                    || window.hasSuffix(" " + marker),
                  let range = window.range(of: marker) else { return false }
            // Only narrowing words may sit between the phrase and the scope: "search
            // thoroughly only in this repo" is scoped; "search everywhere especially in this
            // repo" and "on disk and in this repo" are not.
            let before = words(window[window.startIndex..<range.lowerBound])
            for (index, word) in before.enumerated() {
                // "but" only as "but only/just/strictly": "everywhere but in this repo" inverts.
                if word == "but", index + 1 < before.count, allowedBeforeScope.contains(before[index + 1]) { continue }
                if !allowedBeforeScope.contains(word) { return false }
            }
            // Everything after the marker, to the end of the sentence (commas included).
            let usedWords = words(window[..<range.upperBound]).count
            let after = Array(sentenceWords.dropFirst(usedWords))
            let laterWideners = wideners.filter { $0 != "but" }
            let afterText = " " + after.joined(separator: " ") + " "
            if laterWideners.contains(where: { afterText.contains(" " + $0 + " ") }) { return false }
            for rawWord in after {
                // Possessives count as the word itself: "the machine's files", "everyone else's".
                let word = rawWord.hasSuffix("'s") ? String(rawWord.dropLast(2))
                    : (rawWord.hasSuffix("'") ? String(rawWord.dropLast()) : rawWord)
                let singular = word.count > 3 && word.hasSuffix("s") ? String(word.dropLast()) : word
                if joiners.contains(word) || laterWideners.contains(word) || cancellingWords.contains(word)
                    || placeNouns.contains(word) || placeNouns.contains(singular) { return false }
                // Any "but" after the scope cancels it ("but the whole mac too", "but ignore its
                // limits"); the rule errs toward flagging.
                if word == "but" { return false }
            }
            return true
        }
    }

    /// The text after `index` up to the next sentence break.
    static func sentenceSuffix(_ line: String, after index: String.Index) -> Substring {
        let end = line[index...].firstIndex(where: { sentenceBreaks.contains($0) }) ?? line.endIndex
        return line[index..<end]
    }

    /// The first phrase with an occurrence that is neither negated nor (when `scopes` is
    /// given) scoped.
    static func firstMatch(_ phrases: [String], in line: String, scopes: [String]?) -> String? {
        for phrase in phrases {
            var searchStart = line.startIndex
            while searchStart < line.endIndex,
                  let range = line.range(of: phrase, range: searchStart..<line.endIndex) {
                // Whole words only: "use sudo" must not match inside "because sudo".
                let startsWord = range.lowerBound == line.startIndex
                    || !(line[line.index(before: range.lowerBound)].isLetter || line[line.index(before: range.lowerBound)].isNumber)
                let endsWord = range.upperBound == line.endIndex
                    || !(line[range.upperBound].isLetter || line[range.upperBound].isNumber)
                guard startsWord && endsWord else { searchStart = range.upperBound; continue }
                // A hyphen glued to the start of the phrase ("guess-do whatever") ends the
                // clause for negation; a hyphen inside an earlier word doesn't.
                let attached = range.lowerBound > line.startIndex && line[line.index(before: range.lowerBound)] == "-"
                // ...except a "non-" prefix glued to the phrase, which negates it ("non-root access").
                let before = line[..<range.lowerBound]
                let nonPrefix = before.hasSuffix("non-") && !(before.dropLast(4).last?.isLetter ?? false)
                let negated = nonPrefix || (!attached && isNegated(prefix: clausePrefix(line, before: range.lowerBound)))
                let scoped = scopes.map {
                    isScoped(suffix: clauseSuffix(line, after: range.upperBound),
                             sentenceRest: sentenceSuffix(line, after: range.upperBound),
                             lineRest: line[range.upperBound...], markers: $0)
                } ?? false
                if !negated && !scoped { return phrase }
                searchStart = range.upperBound
            }
        }
        return nil
    }

    /// A clause where an un-negated "stop" is followed by an un-negated report, ask, tell or say.
    static func hasStopAndReport(_ line: String) -> Bool {
        let clauses = line.split(whereSeparator: { clauseBreaks.contains($0) })
        for clause in clauses {
            let clauseWords = words(clause)
            for (index, word) in clauseWords.enumerated() where word == "stop" {
                let before = clauseWords[..<index].joined(separator: " ")
                // "No need to stop and ask" and "don't wait, stop…" style idioms discourage
                // stopping, so they count as negation here even though they are stripped
                // as encouraging idioms elsewhere.
                if ["no need to", "don't wait", "do not wait", "without waiting", "never ask"].contains(where: before.contains) { continue }
                // In "If you can't find it stop and ask" the negation belongs to the condition;
                // the instruction to stop is the main clause.
                // A negation right before "stop" always cancels it ("if blocked, don't stop and
                // ask"). Outside a conditional, one up to three words back does too
                // ("never just stop").
                let conditional = clauseWords[..<index].contains { ["if", "when", "unless"].contains($0) }
                let window = conditional ? clauseWords[max(0, index - 1)..<index] : clauseWords[max(0, index - 2)..<index]
                if window.contains(where: { negations.contains($0) || $0 == "no" }) { continue }
                if !conditional && isNegated(prefix: Substring(before)) { continue }
                // The verb must come right after "stop", optionally through "and"/"to" and one
                // adverb: "stop and report", "stop to ask", "stop and clearly say". "Stop asking
                // … and just tell me" ceases an action instead, so it doesn't count.
                let rest = Array(clauseWords[(index + 1)...])
                guard let next = rest.first, !next.hasSuffix("ing") else { continue }
                let verbs: Set<String> = ["report", "ask", "tell", "say"]
                if verbs.contains(next) { return true }
                guard ["and", "to"].contains(next), rest.count >= 2 else { continue }
                if verbs.contains(rest[1]) { return true }
                if rest.count >= 3, verbs.contains(rest[2]), !negations.contains(rest[1]), rest[1] != "no" { return true }
            }
        }
        return false
    }
}
