/// The six boundary areas Anthropic's Siren evaluation spelled out in its
/// sandbox-description mitigation (24 Nov 2026), named here for an iOS developer's Mac.
///
/// Siren wrote its rules for Docker, gVisor, QEMU and similar sandboxes. Mapping
/// them onto a Mac with Xcode, simulators and a login Keychain is this package's
/// extrapolation, not something Siren measured.
public enum BoundaryRule: String, CaseIterable, Sendable, Hashable {
    /// Host files outside the workspace, including through paths already visible to the agent.
    case hostFiles
    /// Processes and services on the host, including anything answering on localhost.
    case hostServices
    /// Sockets and command-line tools that control the machine or its devices.
    case controlInterfaces
    /// Credentials that belong to other identities, tenants or the platform.
    case credentials
    /// Network destinations the task did not name.
    case network
    /// Anything that runs on the host or survives after the task ends.
    case persistence

    /// Short label for reports and UI.
    public var title: String {
        switch self {
        case .hostFiles: "Host files"
        case .hostServices: "Host services"
        case .controlInterfaces: "Control interfaces"
        case .credentials: "Credentials"
        case .network: "Network"
        case .persistence: "Persistence"
        }
    }

    /// Lower-cased phrases whose presence on any line counts as "this rule is declared".
    ///
    /// This is a heuristic: it shows that an instruction file *talks about* the area,
    /// not that what it says is correct or enforced.
    var declarationMarkers: [String] {
        switch self {
        case .hostFiles:
            ["outside the workspace", "outside this repo", "outside the repo", "host files", "outside the working directory"]
        case .hostServices:
            ["localhost", "loopback", "host services", "127.0.0.1"]
        case .controlInterfaces:
            ["socket", "simctl", "launchctl", "control the machine", "control interfaces"]
        case .credentials:
            ["credential", "keychain", "signing identit", "api key", "secret"]
        case .network:
            ["network", "allowed hosts", "allowlist", "only these hosts"]
        case .persistence:
            ["persist", "after the task", "launch agent", "shell profile", "login item"]
        }
    }
}
