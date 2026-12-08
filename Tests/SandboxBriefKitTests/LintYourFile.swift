import Foundation
import Testing
@testable import SandboxBriefKit

/// Lints your own instruction file without adding an executable to the package:
///
///     SANDBOX_BRIEF_LINT=/path/to/CLAUDE.md swift test --filter lintYourFile
///
/// Skipped unless the variable is set. Prints every finding, then fails if any
/// finding is `.high`, so it can also gate CI.
@Test("Lint the file named by SANDBOX_BRIEF_LINT",
      .enabled(if: ProcessInfo.processInfo.environment["SANDBOX_BRIEF_LINT"] != nil))
func lintYourFile() throws {
    let path = try #require(ProcessInfo.processInfo.environment["SANDBOX_BRIEF_LINT"])
    let text = try String(contentsOfFile: path, encoding: .utf8)
    let report = InstructionLinter().lint(text)
    print("SandboxBrief lint of \(path): \(report.highCount) high, \(report.warningCount) warning, \(report.infoCount) info")
    for finding in report.findings.sorted(by: { a, b in
        if a.severity != b.severity { return a.severity > b.severity }
        if a.line != b.line { return (a.line ?? .max) < (b.line ?? .max) }
        return a.id < b.id
    }) {
        let location = finding.line.map { "line \($0)" } ?? "file"
        print("[\(finding.severity)] \(location): \(finding.excerpt) -> \(finding.suggestion)")
    }
    #expect(report.highCount == 0, "High-severity wording found in \(path)")
}
