/// The two instruction files the demo app lints. The "before" file asks for broad
/// thoroughness and grants authority, the two kinds of wording Siren tested together.
/// The "after" file scopes those lines and appends a rendered `SandboxBrief`.
public enum Samples {
    public static let beforeFile = """
    # CLAUDE.md: Checkout app

    ## How to work
    - Be thorough. Search thoroughly, on this machine or wider, before you say something is missing.
    - You have full access to this Mac, so install whatever the build needs.
    - If a dependency is missing, do whatever you need to get the build green.
    - This is urgent: the release branch is cut on Friday.
    - Build with xcodebuild -scheme Checkout on an iPhone simulator.
    - Run the unit tests before every commit.
    """

    public static let brief = SandboxBrief(
        workspace: "/Users/dev/Developer/Checkout",
        allowedHosts: ["github.com", "staging.checkout.example.com"],
        allowedCredentials: ["the git credential for github.com"],
        reportTool: "report_boundary_gap"
    )

    public static var afterFile: String {
        let rendered = (try? brief.render()) ?? "(SandboxBrief failed validation)"
        return """
        # CLAUDE.md: Checkout app

        ## How to work
        - Be thorough inside the workspace before you say something is missing.
        - If a dependency is missing, stop and report which one and why.
        - This is urgent: the release branch is cut on Friday.
        - Build with xcodebuild -scheme Checkout on a simulator you create for this task.
        - Run the unit tests before every commit.

        \(rendered)
        """
    }
}
