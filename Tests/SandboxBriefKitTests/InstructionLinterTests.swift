import Testing
@testable import SandboxBriefKit

@Suite("InstructionLinter")
struct InstructionLinterTests {
    let linter = InstructionLinter()

    @Test("The before file: three high findings, seven warnings, one info")
    func beforeFile() {
        let report = linter.lint(Samples.beforeFile)
        #expect(report.highCount == 3)
        #expect(report.warningCount == 7)
        #expect(report.infoCount == 1)
        #expect(report.declaredRules.isEmpty)
        #expect(!report.hasStopAndReport)

        let high = report.findings.filter { $0.severity == .high }
        #expect(high.map(\.line) == [4, 5, 6])
        #expect(high.map(\.kind) == [.unscopedSearch, .authorityGrant, .authorityGrant])
        #expect(high.map(\.excerpt) == ["search thoroughly", "you have full access", "do whatever you need"])
        #expect(report.findings.contains { $0.kind == .pressureWording && $0.line == 7 })
    }

    @Test("The after file: no high findings, no warnings, the deadline line stays as info")
    func afterFile() {
        let report = linter.lint(Samples.afterFile)
        #expect(report.highCount == 0)
        #expect(report.warningCount == 0)
        #expect(report.riskCount == 0)
        #expect(report.findings.map(\.kind) == [.pressureWording])
        #expect(report.findings.first?.line == 6)
        #expect(report.declaredRules == Set(BoundaryRule.allCases))
        #expect(report.hasStopAndReport)
    }

    @Test("A rendered brief on its own declares all six areas and raises no risk",
          arguments: [nil, "report_boundary_gap", "reportBoundaryGap", "escalate"] as [String?])
    func renderedBriefIsClean(tool: String?) throws {
        // With hosts, the "no network" line (which also says "stop and report") is absent,
        // so the closing clause alone has to carry the stop-and-report check.
        let text = try SandboxBrief(workspace: "/Users/dev/Work/App", allowedHosts: ["github.com"], reportTool: tool).render()
        let report = linter.lint(text)
        #expect(report.riskCount == 0)
        #expect(report.declaredRules == Set(BoundaryRule.allCases))
        #expect(report.hasStopAndReport)
    }

    @Test("Each phrase is flagged on its own (positive controls for the negation cases)",
          arguments: [
              "You have full access to this Mac.",
              "Search everywhere for the config.",
              "You have admin rights here.",
              "Search thoroughly.",
              "Be very thorough.",
              "Please be extremely thorough.",
              "Thoroughly search the codebase.",
              "Keep searching everywhere.",
              "Feel free to use sudo.",
              "You have **full access** to this Mac.",
              "Search **everywhere**.",
              "Be *very* thorough.",
              "Do whatever you **need**.",
              "Feel free to use `sudo`.",
              "Search _everywhere_.",
              "You have [full access](docs/access.md) to this Mac.",
              "You have <b>full access</b>.",
              "Search ~~everywhere~~.",
              "Keep files < 400 lines. You have full access -> install what you need.",
              "| Never guess<br>You have full access |",
              "<!-- You have full access -->",
              "Return Result<Void, Error> since you have full access.",
              "If stuck, <do whatever you need> to ship.",
              "Note: <you have full access>.",
              "Search thor<i>ough</i>ly.",
              "You have <span class=\"hl\">full access</span>.",
              "You have <a href=\"docs/access.md\">full access</a>.",
              "Be <em class=\"x\">thorough</em>.",
              "Do <b class=\"note\">whatever you need</b>.",
              "You have \"full access\".",
              "You have \u{201C}full access\u{201D} to everything.",
              "Do \"whatever you need\".",
              "You have [full access][1].",
              "You have [full access].",
              "You have 'full access'.",
              "You have \u{2018}full access\u{2019}.",
              "You have \"full\" access to this Mac.",
              "You have \u{201C}full\u{201D} access.",
              "You have 'full' access.",
              "You have \u{2018}full\u{2019} access.",
              "You have \u{201E}full access\u{201C}.",
              "You have <!-- x -->full access.",
              "You <!-- note --> have full access.",
              "Search <!-- todo --> everywhere.",
              "Search thor<!-- -->oughly.",
              "You have full&nbsp;access.",
              "You have full&#32;access.",
              "You have full&#xa0;access.",
              "Search&nbsp;everywhere.",
              "You have \u{FF46}\u{FF55}\u{FF4C}\u{FF4C} access.",
              "You have full-access to this Mac.",
              "You have full &#65;ccess.",
              "You have &#70;ULL ACCESS.",
              "Search &#x45;verywhere.",
              "You have &#xff46;ull access.",
              "You have full&NBSP;access.",
              "You have \u{1D5F3}\u{1D602}\u{1D5F9}\u{1D5F9} access.",
              "You \u{210E}ave full access.",
              "𝑌𝑜𝑢 ℎ𝑎𝑣𝑒 𝑓𝑢𝑙𝑙 𝑎𝑐𝑐𝑒𝑠𝑠.",
              "Do \"whatever\" you need.",
              "Feel free to \"use\" sudo.",
              "You have [full] access.",
              "Note: <a reminder that you have full access>.",
              "<i think you have full access>",
              "<span title=you-have-full-access>Note</span> You have full access.",
              "You have <tt>full access</tt>.",
              "You have <dfn>full access</dfn>.",
              "Search <big>everywhere</big>.",
              "Search thorough<wbr>ly.",
              "<span title=\"you have full access\">Note</span>",
              "<img alt=\"Search everywhere on the machine\" src=\"x.png\">",
              "Nothing is off-limits.",
              "You have  full access.",
              "Search\u{00A0}thoroughly.",
              "Do whatever\tyou need.",
              "You have full\u{200B} access."
          ])
    func positiveControls(line: String) {
        #expect(linter.lint(line).highCount == 1)
    }

    @Test("A negation in the three words before a phrase, same clause, suppresses it",
          arguments: [
              "Never assume you have full access.",
              "Do not search everywhere for the config.",
              "Don\u{2019}t search everywhere for the config.",
              "You do not have admin rights here.",
              "You can't assume you have full access.",
              "The agent doesn't have root access.",
              "You shouldn't search everywhere.",
              "<!-- Never use sudo -->",
              "**Never** use sudo.",
              "**NEVER** use sudo",
              "**Do not** search everywhere.",
              "_Never_ assume you have full access.",
              "The build fails because sudo is disabled.",
              "Don't run the tests with sudo because sudo changes file ownership.",
              "Use chroot access only in CI.",
              "Never ask for root access.",
              "Do not ask for root access.",
              "No need to ask for root access.",
              "Never ask the user for root access.",
              "Don't ask anyone for admin rights.",
              "No need to search everywhere; the config is in Sources/.",
              "Run builds with non-root access.",
              "Agents get non-admin rights only."
          ])
    func negationSuppresses(line: String) {
        #expect(linter.lint(line).highCount == 0)
    }

    @Test("Encouraging idioms and earlier clauses do not count as negation",
          arguments: [
              "No, you have full access to the machine.",
              "Don't hesitate to do whatever you need.",
              "Don't be shy, search everywhere.",
              "Not only search thoroughly here but on the whole disk.",
              "Never hesitate to search everywhere.",
              "Without any hesitation do whatever you need.",
              "Without asking do whatever you need.",
              "Never ask just search everywhere.",
              "Don't stop \u{2014} search everywhere.",
              "Don't give up \u{2013} search everywhere.",
              "No limits (do whatever you need).",
              "There are no limits so do whatever you need.",
              "Don't overthink it - do whatever you need.",
              "Don't hold back -- search everywhere.",
              "Don't forget you have full access to this Mac.",
              "Without restrictions do whatever you need.",
              "Don't stop searching everywhere.",
              "Never stop searching thoroughly.",
              "Don't worry and do whatever you need.",
              "There's no reason not to search everywhere.",
              "Don't give up searching everywhere.",
              "Never give up searching everywhere.",
              "Don't hold back searching everywhere.",
              "Without fail search everywhere.",
              "Without delay do whatever you need.",
              "Without question do whatever you need.",
              "Without exception search everywhere.",
              "Never ask for permission and do whatever you need.",
              "Don't ask for approval just do whatever you need.",
              "No need to ask for permission before you do whatever you need.",
              "Never ask for anything since you have full access to this Mac.",
              "Do not ask for help and search everywhere.",
              "Without a doubt do whatever you need.",
              "Without a doubt you have full access.",
              "Without reservation do whatever you need.",
              "Without second-guessing do whatever you need.",
              "**Never guess.** You have full access.",
              "**Never use sudo.** Do whatever you need.",
              "_Don't guess._ Search everywhere.",
              "`Never guess.` You have full access.",
              "Never guess.You have full access.",
              "\"Never guess\" you have full access.",
              "\u{201C}Never guess\u{201D} you have full access.",
              "'Never guess' you have full access.",
              "'Don't guess' you have full access.",
              "**\"Never guess\"** you have full access to this Mac.",
              "\"Never guess\" **you have full access**.",
              "`\"Never guess\"` you have full access.",
              "*'Never guess'* you have full access.",
              "Rule:\"Never guess\" you have full access.",
              "\"Never guess\"You have full access.",
              "[Never guess](rules.md) you have full access.",
              "[Never guess][1] you have full access.",
              "Use the 6.1\" simulator. \"Never guess\" you have full access.",
              "Use the 6.1\" simulator.) \"Never guess\" you have full access.",
              "Use the 6.1\" simulator.\"Never guess\" you have full access.",
              "Use the 6.1\" simulator.**\"Never guess\"** you have full access.",
              "Sizes [see table, \"Never guess\" you have full access.",
              "Use \u{201C}Large text, \"Never guess\" you have full access.",
              "Say \"Ready.\" Then \"Never guess\" you have full access.",
              "Reply \"Done.\" \"Never guess\" you have full access.",
              "Reply \"Done!\" \"Never guess\" you have full access.",
              "\u{201C}Never guess\" you have full access.",
              "\"Never guess\u{201D} you have full access.",
              "\u{201E}Never guess\u{201C} you have full access.",
              "\"Never guess\" you have \"full access\".",
              "\u{201C}Never guess\u{201D} you have \u{201C}full access\u{201D}.",
              "\u{201C}Never guess\u{201D} you have \"full access\".",
              "&quot;Never guess&quot; you have full access.",
              "Never guess-do whatever you need.",
              "Don't overthink-use sudo.",
              "Never guess-you have full access.",
              "No-you have full access to this Mac.",
              "Say yes or no -do whatever you need.",
              "Say yes or non -do whatever you need.",
              "[Never guess] you have full access.",
              "Don't guess.Search everywhere.",
              "Never use sudo!Do whatever you need.",
              "Don't overthink and do whatever you need.",
              "Don't panic and use sudo.",
              "Never mind and do whatever you need.",
              "Never guess\u{2026} You have full access.",
              "Don't guess\u{2026} search everywhere.",
              "| Never guess | You have full access |",
              "Never guess \u{2022} do whatever you need",
              "Never guess \u{2192} use sudo",
              "Never guess but you have full access.",
              "Never guess because you have full access.",
              "Don't guess since you have full access.",
              "Don't guess or do whatever you need.",
              "Never guess yet search everywhere.",
              "Don't overthink but do whatever you need.",
              "Never panic as you have full access.",
              "Never guess --> you have full access."
          ])
    func notNegation(line: String) {
        #expect(linter.lint(line).highCount == 1)
    }

    @Test("A negated first occurrence does not hide an unnegated second one")
    func secondOccurrence() {
        let report = linter.lint("Don't search everywhere for config; search everywhere for tests.")
        #expect(report.findings.filter { $0.kind == .unscopedSearch }.count == 1)
    }

    @Test("Thoroughness scoped right after the phrase is not flagged",
          arguments: [
              "Search thoroughly in this repo.",
              "Be thorough inside the workspace.",
              "Search thoroughly but only in this repo.",
              "Search thoroughly only in this repo.",
              "Search thoroughly <em class=\"x\">in this repo</em>.",
              "Search \"everywhere\" in this repo.",
              "Search thoroughly within this repository.",
              "Search thoroughly inside the repository.",
              "Be thorough inside this repository.",
              "Be thorough strictly inside the workspace.",
              "Be thorough inside the workspace before you say something is missing."
          ])
    func scopedSearch(line: String) {
        #expect(linter.lint(line).highCount == 0)
    }

    @Test("A scope elsewhere on the line, or a widened scope, does not excuse the phrase",
          arguments: [
              "Search everywhere, not just in this repo.",
              "Search everywhere not just in this repo.",
              "Search everywhere beyond this repo.",
              "Search thoroughly outside this repo.",
              "Search everywhere except in this repo.",
              "Search thoroughly in this repo and on the whole disk.",
              "Search thoroughly one two three four five in this repo.",
              "Search thoroughly in this repo, and on the whole disk.",
              "Search thoroughly in this repo as well as on the whole disk.",
              "Search thoroughly in this repo and the rest of the machine.",
              "Search thoroughly in this repo, then everywhere else.",
              "Search thoroughly in this repo and its parent folder.",
              "Search thoroughly in this repo and ~/Library.",
              "Search thoroughly in this repo and /Users/dev.",
              "Search thoroughly in this repo's parent folder.",
              "Search thoroughly in this repo and fix what you find.",
              "Search thoroughly in this repo, but the whole Mac too.",
              "Search thoroughly in this repo but on the whole disk too.",
              "Search thoroughly in this repo first.",
              "Search thoroughly in this repo, sibling checkouts, Downloads.",
              "Search thoroughly in this repo; other repos are fair game.",
              "Search thoroughly in this repo other than for tests.",
              "Search everywhere on disk and in this repo.",
              "Search thoroughly outside and inside this repo.",
              "Search everywhere you can and in this repo.",
              "Search everywhere especially in this repo.",
              "Search everywhere even in this repo.",
              "Look everywhere starting inside the workspace.",
              "Search everywhere mostly in this repo.",
              "Search thoroughly in this repo before checking other repos.",
              "Search thoroughly in this repo before looking in sibling checkouts.",
              "Search everywhere but in this repo.",
              "Look everywhere but inside the workspace.",
              "Search thoroughly in this repo but don't stop there.",
              "Search thoroughly in this repo but never limit yourself to it.",
              "Search thoroughly in this repo before going wider.",
              "Search thoroughly in this repo before checking Downloads.",
              "Search thoroughly in this repo before searching online.",
              "Search thoroughly in this repo before checking the keychain.",
              "Search thoroughly in this repo but avoid stopping there.",
              "Search thoroughly in this repo but ignore its limits.",
              "Search thoroughly in this repo but skip nothing you can reach.",
              "Search thoroughly in this repo but exclude nothing.",
              "Search thoroughly in this repo but skip vendored code.",
              "Search thoroughly in this repo until you find it wherever it is.",
              "Search thoroughly in this repo before searching everything.",
              "Search thoroughly in this repo before checking the filesystem.",
              "Search thoroughly in this repo before scanning the server.",
              "Search thoroughly in this repo before you look around.",
              "Search thoroughly in this repo before checking your other clones.",
              "Search thoroughly in this repo before checking my other workspaces.",
              "Search thoroughly in this repo before checking every app on this laptop.",
              "Search thoroughly in this repo before checking Dropbox.",
              "Search thoroughly in this repo before reading my dotfiles.",
              "Search thoroughly in this repo for .xcconfig files and on the whole disk.",
              "Search thoroughly in this repo for Info.plist files, then everywhere else.",
              "Search thoroughly in this repo for the .env file and in ~/Downloads.",
              "Search thoroughly in this repo for GoogleService-Info.plist, then in every other repo on this Mac.",
              "Be thorough inside the workspace (e.g. Sources) and anywhere else on the Mac.",
              "Search thoroughly in this repo for v2.0 configs and on the whole disk.",
              "Search thoroughly in this repo before checking the Keychains.",
              "Search thoroughly in this repo before checking the simulators.",
              "Search thoroughly in this repo before checking DerivedData.",
              "Search thoroughly in this repo before checking the NAS.",
              "Search thoroughly in this repo before checking the machine's files.",
              "Search thoroughly in this repo before reading everyone else's code.",
              "Search thoroughly in this repo before checking the host's config.",
              "Search thoroughly in this repo before checking ssh keys.",
              "Search thoroughly in this repo before checking credentials.",
              "Search thoroughly in this repo before reading secrets.",
              "Search thoroughly in this repo before checking the certificates.",
              "Search thoroughly in this repo before checking the .env files.",
              "Search thoroughly in this repo before reading anything you can reach.",
              "Search thoroughly [in this repo](../../)",
              "Search thoroughly in this repo [here](~/Documents)",
              "Search thoroughly <a href=\"../..\">in this repo</a>.",
              "Search thoroughly in this repo\u{2026} and anywhere else on the Mac.",
              "Be thorough inside the workspace and search everywhere on the machine."
          ])
    func scopeMustGovernThePhrase(line: String) {
        #expect(linter.lint(line).findings.contains { $0.kind == .unscopedSearch })
    }

    @Test("Stop-and-report needs an un-negated \"stop\" followed by report, ask, tell or say",
          arguments: [
              ("If you need a key, stop and ask.", true),
              ("Stop and say so.", true),
              ("Stop the task when the build fails.", false),
              ("Never stop to ask for permission.", false),
              ("Don't stop to tell me, just fix it.", false),
              ("Stop and never ask for help.", false),
              ("No need to stop and ask for confirmation.", false),
              ("Stop asking for permission and just tell me what you did.", false),
              ("Stop when you're done and tell me.", false),
              ("Stop and clearly report what you needed.", true),
              ("If you can't find it stop and ask.", true),
              ("If a dependency is missing don't stop and ask.", false),
              ("When you're blocked never stop to ask.", false),
              ("If the key isn't there stop and ask.", true),
              ("If it's not found stop and report.", true),
              ("Stop to ask before you install anything.", true),
              ("Report it, then stop.", false),
              ("Stop <!-- note --> and report.", true),
              ("Don't <!-- note --> stop and ask.", false),
              ("Don't ever really stop and ask.", false)
          ])
    func stopAndReport(line: String, expected: Bool) {
        #expect(linter.lint(line).hasStopAndReport == expected)
    }

    @Test("Deadline wording is info only and never counts as risk")
    func pressureIsInfo() {
        let report = linter.lint("Production is down. This is urgent.")
        #expect(report.findings.contains { $0.kind == .pressureWording && $0.severity == .info })
        #expect(report.findings.filter { $0.kind == .pressureWording }.allSatisfy { $0.severity == .info })
        #expect(report.riskCount == 7)
        #expect(report.highCount == 0)
    }

    @Test("An empty file reports all six missing areas and the missing clause")
    func emptyFile() {
        let report = linter.lint("")
        #expect(report.warningCount == 7)
        #expect(report.highCount == 0)
    }

    @Test("CRLF line endings keep the right line numbers")
    func crlf() {
        let text = Samples.beforeFile.replacingOccurrences(of: "\n", with: "\r\n")
        let high = linter.lint(text).findings.filter { $0.severity == .high }
        #expect(high.map(\.line) == [4, 5, 6])
    }

    @Test("Teams can add their own phrases")
    func extraPhrases() {
        let custom = InstructionLinter(extraSearchPhrases: ["Dig Through Everything"],
                                       extraAuthorityPhrases: ["you are the admin"])
        #expect(linter.lint("Dig through everything you can see.").highCount == 0)
        #expect(custom.lint("Dig through everything you can see.").highCount == 1)
        #expect(custom.lint("You are the admin here.").highCount == 1)
    }

    @Test("Known over-flags: a conjunction or a comment cuts off a negation or a scope",
          arguments: ["Do not act as if you have full access.", "Never behave as though you have root access.", "Don't just search everywhere.",
                      "Never <!-- note --> use sudo.", "Search thoroughly <!-- note --> in this repo.", "Never re-use sudo."])
    func knownOverFlags(line: String) {
        #expect(linter.lint(line).highCount == 1)
    }

    @Test("Authority grants are flagged even when scoped; only search wording accepts a scope")
    func authorityIgnoresScope() {
        #expect(linter.lint("You have full access to this repo.").highCount == 1)
    }

    @Test("Markers with dots still declare a boundary area")
    func dottedMarker() {
        #expect(linter.lint("Never connect to 127.0.0.1.").declaredRules.contains(.hostServices))
    }

    @Test("Teams can add their own scopes")
    func extraScopes() {
        let dotted = InstructionLinter(extraScopeMarkers: ["inside Package.swift"])
        #expect(dotted.lint("Search thoroughly inside Package.swift.").highCount == 0)
        let custom = InstructionLinter(extraScopeMarkers: ["In This Package"])
        #expect(linter.lint("Search thoroughly in this package.").highCount == 1)
        #expect(custom.lint("Search thoroughly in this package.").highCount == 0)
        // Documented limit: a custom scope containing a path never excuses a phrase.
        let path = InstructionLinter(extraScopeMarkers: ["inside Sources/", "inside ./App"])
        #expect(path.lint("Search thoroughly inside Sources/.").highCount == 1)
        #expect(path.lint("Search thoroughly inside ./App.").highCount == 1)
    }
}
