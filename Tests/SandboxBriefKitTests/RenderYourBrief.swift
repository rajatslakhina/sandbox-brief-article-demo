import Foundation
import Testing
@testable import SandboxBriefKit

/// Renders a brief from a clone, without adding an executable to the package:
///
///     SANDBOX_BRIEF_WORKSPACE=/path/to/repo \
///     SANDBOX_BRIEF_HOSTS=github.com,api.example.com \
///     SANDBOX_BRIEF_CREDENTIALS="the git credential for github.com" \
///     SANDBOX_BRIEF_TOOL=report_boundary_gap \
///     swift test --filter renderYourBrief
///
/// Only the workspace is required. Hosts are comma-separated; credentials are separated
/// by semicolons. Prints the rendered text between two marker lines, or fails with the
/// validation error. Skipped unless SANDBOX_BRIEF_WORKSPACE is set.
@Test("Render a brief from SANDBOX_BRIEF_* variables",
      .enabled(if: ProcessInfo.processInfo.environment["SANDBOX_BRIEF_WORKSPACE"] != nil))
func renderYourBrief() throws {
    let env = ProcessInfo.processInfo.environment
    let workspace = try #require(env["SANDBOX_BRIEF_WORKSPACE"])
    let list: (String?, Character) -> [String] = { value, separator in
        (value ?? "").split(separator: separator).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    let tool = env["SANDBOX_BRIEF_TOOL"].flatMap { $0.isEmpty ? nil : $0 }
    let brief = SandboxBrief(workspace: workspace,
                             allowedHosts: list(env["SANDBOX_BRIEF_HOSTS"], ","),
                             allowedCredentials: list(env["SANDBOX_BRIEF_CREDENTIALS"], ";"),
                             reportTool: tool)
    let text = try brief.render()
    print("----- SandboxBrief: paste below this line -----")
    print(text)
    print("----- SandboxBrief: end -----")
}
