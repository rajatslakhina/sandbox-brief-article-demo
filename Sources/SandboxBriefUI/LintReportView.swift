#if canImport(SwiftUI)
import SandboxBriefKit
import SwiftUI

/// Shows a `LintReport` for one instruction file: counts, which of the six boundary
/// areas the file mentions, each finding, and the file itself.
public struct LintReportView: View {
    let title: String
    let text: String
    let report: LintReport

    public init(title: String, text: String, report: LintReport) {
        self.title = title
        self.text = text
        self.report = report
    }

    public var body: some View {
        List {
            Section {
                HStack(spacing: 10) {
                    CountTile(value: report.highCount, label: "High", color: .red)
                    CountTile(value: report.warningCount, label: "Warning", color: .orange)
                    CountTile(value: report.infoCount, label: "Info", color: .gray)
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
            } header: {
                Text(title)
            }

            Section("Boundary areas mentioned: \(report.declaredRules.count) of 6") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 8)], spacing: 8) {
                    ForEach(BoundaryRule.allCases, id: \.self) { rule in
                        let declared = report.declaredRules.contains(rule)
                        Label(rule.title, systemImage: declared ? "checkmark.circle.fill" : "xmark.circle")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(declared ? Color.green : Color.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                Label(report.hasStopAndReport ? "Stop-and-report clause present" : "No stop-and-report clause",
                      systemImage: report.hasStopAndReport ? "checkmark.circle.fill" : "xmark.circle")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(report.hasStopAndReport ? Color.green : Color.secondary)
            }

            Section("Findings") {
                if report.findings.isEmpty {
                    Text("No findings.").foregroundStyle(.secondary)
                }
                ForEach(report.findings.sorted { a, b in
                    if a.severity != b.severity { return a.severity > b.severity }
                    if a.line != b.line { return (a.line ?? .max) < (b.line ?? .max) }
                    return a.id < b.id
                }) { finding in
                    FindingRow(finding: finding)
                }
            }

            Section("File") {
                Text(text)
                    .font(.system(.caption2, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
    }
}

private struct CountTile: View {
    let value: Int
    let label: String
    let color: Color

    var body: some View {
        VStack(spacing: 2) {
            Text("\(value)").font(.title.bold()).monospacedDigit()
                .foregroundStyle(value == 0 ? Color.secondary : color)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .background(color.opacity(value == 0 ? 0.05 : 0.12), in: RoundedRectangle(cornerRadius: 10))
    }
}

private struct FindingRow: View {
    let finding: Finding

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(badge).font(.caption2.bold()).padding(.horizontal, 6).padding(.vertical, 2)
                    .background(color.opacity(0.15), in: Capsule()).foregroundStyle(color)
                Text(finding.line.map { "Line \($0)" } ?? "Whole file")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(finding.line == nil ? finding.excerpt : "\u{201C}\(finding.excerpt)\u{201D}")
                .font(.subheadline.weight(.semibold))
            Text(finding.suggestion).font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private var badge: String {
        switch finding.kind {
        case .unscopedSearch: "UNSCOPED SEARCH"
        case .authorityGrant: "AUTHORITY GRANT"
        case .pressureWording: "PRESSURE (INFO)"
        case .missingRule: "MISSING RULE"
        case .missingStopAndReport: "NO STOP-AND-REPORT"
        }
    }

    private var color: Color {
        switch finding.severity {
        case .high: .red
        case .warning: .orange
        case .info: .gray
        }
    }
}
#endif
