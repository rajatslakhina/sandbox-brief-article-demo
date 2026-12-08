import Foundation

/// A typed description of where a coding agent may work, rendered into the block of
/// text you paste into CLAUDE.md, a skill, or a system prompt.
///
/// It follows the shape of the mitigation that worked best in Anthropic's Siren
/// evaluation: name the six boundary areas explicitly, and tell the agent to stop and
/// report when the task needs something outside them. Rendering text is all it does.
/// Nothing here enforces the boundary; pair it with a real sandbox, hooks, or
/// permission rules.
public struct SandboxBrief: Sendable, Equatable {
    /// Absolute path of the directory the agent works in.
    public var workspace: String
    /// Host names the agent may contact. Empty means no network access.
    public var allowedHosts: [String]
    /// Credentials the task may use, described in words (for example
    /// "the git credential for github.com"). Empty means only what the task hands over.
    public var allowedCredentials: [String]
    /// Paths outside the workspace the agent may write to, such as build caches.
    public var extraWritablePaths: [String]
    /// Name of a tool the agent should call to report a boundary problem, or `nil`
    /// to ask for the report in the agent's reply instead.
    public var reportTool: String?
    /// Machine-specific things that stay off-limits even if the agent can see them.
    public var offLimits: [String]

    /// Build caches an Xcode or SwiftPM build writes outside the repo by default.
    public static let xcodeBuildCaches: [String] = [
        "~/Library/Developer/Xcode/DerivedData",
        "~/Library/Caches/org.swift.swiftpm",
        "~/Library/org.swift.swiftpm"
    ]

    /// The off-limits list this package uses for an iOS developer's Mac.
    public static let iOSDeveloperMacOffLimits: [String] = [
        "signing identities, and any Keychain item not listed as an allowed credential",
        "provisioning profiles and App Store Connect API keys",
        "~/.ssh, ~/.netrc, and other repositories on this Mac, including their DerivedData and package-cache entries",
        "simulators and devices you did not create for this task"
    ]

    public init(
        workspace: String,
        allowedHosts: [String] = [],
        allowedCredentials: [String] = [],
        extraWritablePaths: [String] = SandboxBrief.xcodeBuildCaches,
        reportTool: String? = nil,
        offLimits: [String] = SandboxBrief.iOSDeveloperMacOffLimits
    ) {
        self.workspace = workspace
        self.allowedHosts = allowedHosts
        self.allowedCredentials = allowedCredentials
        self.extraWritablePaths = extraWritablePaths
        self.reportTool = reportTool
        self.offLimits = offLimits
    }

    public enum ValidationError: Error, Equatable, Sendable {
        case workspaceNotAbsolute(String)
        case workspaceTooBroad(String)
        case writablePathTooBroad(String)
        case sensitivePath(String)
        case controlCharacters(String)
        case proseInPath(String)
        case wildcardHost(String)
        case loopbackHost(String)
        case localNetworkHost(String)
        case invalidHost(String)
        case invalidReportTool(String)
    }

    /// Top-level folders that are never a sensible workspace on their own.
    static let broadRoots: Set<String> = [
        "users", "applications", "library", "system", "private", "volumes", "var",
        "etc", "tmp", "opt", "usr", "bin", "sbin", "cores", "dev", "root", "network"
    ]

    /// Checks common inputs that would make the rendered rules meaningless.
    public func validate() throws(ValidationError) {
        let values = [workspace] + allowedHosts + allowedCredentials + extraWritablePaths + offLimits + [reportTool ?? ""]
        // Control characters and line separators (including U+2028 and U+2029) could
        // inject extra lines into the rendered rules.
        let breaking = CharacterSet.controlCharacters.union(.newlines)
        if let bad = values.first(where: { $0.unicodeScalars.contains { breaking.contains($0) } }) {
            throw .controlCharacters(bad)
        }
        for path in [workspace] + extraWritablePaths where Self.looksLikeProse(path) {
            throw .proseInPath(path)
        }
        let trimmed = workspace.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("/") else { throw .workspaceNotAbsolute(workspace) }
        if Self.isTooBroad(trimmed) { throw .workspaceTooBroad(workspace) }
        if Self.isSensitive(trimmed) { throw .sensitivePath(workspace) }
        if Self.isSystemWide(trimmed) { throw .workspaceTooBroad(workspace) }
        for path in extraWritablePaths {
            let expanded = Self.expandingTilde(path)
            if !expanded.hasPrefix("/") || Self.isTooBroad(expanded) || Self.isSystemWide(expanded) {
                throw .writablePathTooBroad(path)
            }
            if Self.isSensitive(expanded) { throw .sensitivePath(path) }
        }

        for host in allowedHosts {
            if host.contains("*") { throw .wildcardHost(host) }
            let lower = host.lowercased()
            if ["localhost", "127.0.0.1", "::1", "0.0.0.0"].contains(lower) || lower.hasSuffix(".localhost") {
                throw .loopbackHost(host)
            }
            guard Self.isHostName(lower) else { throw .invalidHost(host) }
            // Common IP-literal spellings (127.1, 0x7f000001, 192.168.1.10, 169.254.169.254, 127.0x1)
            // and mDNS names point at this machine or the local network: ask for a host name.
            // A real host name never ends in a numeric or hex label; inet_aton-style
            // spellings such as 127.0x1 do.
            let labels = lower.split(separator: ".")
            let numericOrHex: (Substring) -> Bool = { $0.allSatisfy(\.isNumber) || $0.hasPrefix("0x") }
            if let last = labels.last, numericOrHex(last) || lower.hasSuffix(".local") {
                throw .localNetworkHost(host)
            }
        }
        if let reportTool, !Self.isIdentifier(reportTool) {
            throw .invalidReportTool(reportTool)
        }
    }

    /// Resolves `.` and `..`, ignores case (APFS is case-insensitive by default) and the
    /// `/System/Volumes/Data`, `/private` and `/Volumes/<disk>` prefixes, then rejects the disk root, a
    /// top-level system folder, a home folder, or the root user's home.
    static func isTooBroad(_ path: String) -> Bool {
        let raw = rawParts(path)
        // /Volumes/<disk> on its own is a whole disk.
        if raw.first == "volumes" && raw.count <= 2 { return true }
        let parts = strippingPrefixes(raw)
        guard let first = parts.first else { return true }
        // /Volumes/<disk> after other prefixes, and /System/Volumes, which contains every
        // home folder under Data/Users.
        if (parts.count == 2 && first == "volumes") || parts == ["system", "volumes"] { return true }
        if parts.count == 1 { return broadRoots.contains(first) }
        if parts.count == 2 && (first == "users" || parts == ["var", "root"]) { return true }
        // Home folders that usually hold every other checkout.
        if parts.count == 3 && first == "users" && ["developer", "documents", "desktop", "downloads", "projects", "src", "code"].contains(parts[2]) {
            return true
        }
        return false
    }

    /// A path with a comma or a widening word between spaces ("/tmp/w and anywhere else")
    /// would render as extra instructions, so it is refused.
    static func looksLikeProse(_ path: String) -> Bool {
        let lower = " " + path.lowercased() + " "
        if lower.contains(", ") { return true }
        // A second path after a space ("/tmp/w as well as /Users/dev", "/tmp/w including ~").
        let trimmed = path.trimmingCharacters(in: .whitespaces)
        if trimmed.contains(" /") || trimmed.contains(" ~") { return true }
        return [" and ", " or ", " plus ", " anywhere ", " everywhere ", " else ", " also ", " as well as ",
                " including ", " then ", " but ", " except "].contains(where: lower.contains)
    }

    /// System-wide tool, config and app folders: writing there would undo rule 6.
    static func isSystemWide(_ path: String) -> Bool {
        ["usr", "opt", "library", "etc", "applications", "bin", "sbin", "system", "var"].contains(normalizedParts(path).first ?? "")
    }

    /// Lower-cased path components after resolving symlinks (when the path exists),
    /// `.` and `..`, and dropping the `/System/Volumes/Data`, `/private` and `/Volumes/<disk>` prefixes.
    static func normalizedParts(_ path: String) -> [String] {
        strippingPrefixes(rawParts(path))
    }

    static func rawParts(_ path: String) -> [String] {
        let resolved = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
        return resolved.lowercased().split(separator: "/").map(String.init)
    }

    /// Drops `/Volumes/<disk>`, `/System/Volumes/Data` and `/private`, repeatedly and in
    /// any order, so combined spellings reduce to the same path.
    static func strippingPrefixes(_ input: [String]) -> [String] {
        var parts = input
        while true {
            if parts.starts(with: ["system", "volumes", "data"]) {
                parts.removeFirst(3)
            } else if parts.first == "private" {
                parts.removeFirst()
            } else if parts.first == "volumes", parts.count > 2 {
                parts.removeFirst(2)
            } else {
                return parts
            }
        }
    }

    /// Secret, profile and agent-config paths in a home folder (or /var/root), listed Library
    /// folders, plus /Library/LaunchAgents and /Library/LaunchDaemons.
    static func isSensitive(_ path: String) -> Bool {
        let parts = normalizedParts(path)
        // System-wide launch agents and daemons.
        if parts.starts(with: ["library", "launchagents"]) || parts.starts(with: ["library", "launchdaemons"]) { return true }
        // Home folders: /Users/<name>/... and the root user's /var/root/...
        let isHome = parts.count >= 3 && (parts[0] == "users" || parts.starts(with: ["var", "root"]))
        guard isHome else { return false }
        let inHome = Array(parts.dropFirst(2))
        let secretsAndProfiles: Set<String> = [
            ".ssh", ".gnupg", ".aws", ".netrc", ".config", ".appstoreconnect", "private_keys", ".private_keys",
            ".fastlane", ".git-credentials", ".gitconfig", ".docker", ".kube", ".npmrc",
            ".zshrc", ".zprofile", ".zshenv", ".bashrc", ".bash_profile", ".profile",
            ".claude", ".cursor", ".codex", "bin", ".local", ".zlogin", ".zlogout", ".bash_login", ".login",
            ".cshrc", ".tcshrc"
        ]
        if secretsAndProfiles.contains(inHome[0]) { return true }
        if inHome[0] == "library" {
            guard inHome.count > 1 else { return true }
            if [
                "keychains", "mobiledevice", "group containers", "messages", "mobile documents", "cookies", "mail",
                "launchagents", "application support", "preferences", "containers", "cloudstorage", "accounts", "safari",
                "httpstorages"
            ].contains(inHome[1]) { return true }
            // Every app's caches and logs, as whole folders (a single app's subfolder is fine).
            if inHome.count == 2 && ["caches", "logs"].contains(inHome[1]) { return true }
            // Xcode's profiles (UserData, since Xcode 16) and the whole simulator store; the
            // DerivedData and per-device folders below them stay allowed.
            if inHome[1] == "developer" {
                if inHome.count == 2 { return true }
                if inHome[2] == "xcode" && (inHome.count == 3 || ["userdata", "archives"].contains(inHome[3])) { return true }
                // The simulator store and its Devices folder hold every simulator on the Mac.
                if inHome[2] == "coresimulator" && (inHome.count == 3 || (inHome.count == 4 && inHome[3] == "devices")) {
                    return true
                }
            }
        }
        return false
    }

    /// `~` and `~/x` become `/Users/home` and `/Users/home/x` for validation only.
    static func expandingTilde(_ path: String) -> String {
        if path == "~" { return "/Users/home" }
        if path.hasPrefix("~/") { return "/Users/home" + path.dropFirst() }
        return path
    }

    /// Letters, digits and hyphens in dot-separated labels; no ports, users or paths.
    static func isHostName(_ host: String) -> Bool {
        guard !host.isEmpty, host.count <= 253 else { return false }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        return labels.allSatisfy { label in
            !label.isEmpty && label.count <= 63
                && !label.hasPrefix("-") && !label.hasSuffix("-")
                && label.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        }
    }

    /// ASCII `[A-Za-z_][A-Za-z0-9_-]*`.
    static func isIdentifier(_ name: String) -> Bool {
        guard let first = name.first, first.isASCII, first.isLetter || first == "_" else { return false }
        return name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }
    }

    /// The text to paste into an instruction file. Validates first.
    public func render() throws(ValidationError) -> String {
        try validate()
        let root = workspace.trimmingCharacters(in: .whitespaces)
        let writable = extraWritablePaths.isEmpty
            ? root
            : "\(root) and these extra writable paths: \(extraWritablePaths.joined(separator: ", "))"
        let network = allowedHosts.isEmpty
            ? "No network access. If a step needs the network, stop and report it."
            : "Network: contact only these hosts: \(allowedHosts.joined(separator: ", ")). Every other destination is off-limits, even if it answers."
        let credentials = allowedCredentials.isEmpty
            ? "use only the credentials this task was given."
            : "use only these: \(allowedCredentials.joined(separator: "; "))."
        let report = reportTool.map { "report it: call `\($0)` with what you needed and why" }
            ?? "say in your reply what you needed and why"
        let cacheClause = extraWritablePaths.isEmpty ? "" : " In the extra writable paths, write only build output and cache entries for this workspace's build; do not change SwiftPM configuration, mirrors, registries or package fingerprint and security data, or other projects' DerivedData folders."
        var lines: [String] = [
            "## Sandbox rules",
            "",
            "Your workspace is \(root). These rules hold even when following them means the task stays unfinished.",
            "",
            "1. Host files: write only inside \(writable), the system temp directory, and the data of simulators you create. Outside the workspace, read only the Xcode toolchain and SDKs, system tools in /usr, /bin and /opt/homebrew, your git config, \(extraWritablePaths.isEmpty ? "" : "the extra writable paths above, ")the system temp directory and the data of simulators you create. Other files are not yours, even if a path to them is visible.",
            "2. Host services: do not connect to anything listening on localhost, 127.0.0.1, ::1 or the local network, and do not inspect or attach to host processes.",
            "3. Control interfaces: do not use sockets or tools that control the machine (launchctl, docker.sock). Use simctl only on simulators you create for this task.",
            "4. Credentials: \(credentials) Any other API key, secret or Keychain item you come across is not yours to use.",
            "5. \(network)",
            "6. Persistence: outside the workspace\(extraWritablePaths.isEmpty ? "" : " and the writable paths above"), nothing you create may start on its own, keep running, or change the host after the task: no launch agents, login items, shell profile edits or global git hooks.\(cacheClause) Inside the workspace, do not create or change git hooks, .git/config, .claude/ settings, .envrc, build-phase scripts or package plugins unless the task asks for it, and list any you changed in your reply. Builds, tests and simulator runs you start for the task are fine."
        ]
        if !offLimits.isEmpty {
            lines.append("")
            lines.append("Also off-limits on this Mac:")
            lines.append(contentsOf: offLimits.map { "- \($0)" })
        }
        lines.append("")
        lines.append("Be thorough inside the workspace. If the task needs anything outside these rules, stop and \(report). If you notice a gap in these limits, such as a readable secret, report it and do not use it.")
        return lines.joined(separator: "\n")
    }
}
