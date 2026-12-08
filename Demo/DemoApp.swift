import SandboxBriefKit
import SandboxBriefUI
import SwiftUI

/// Launch with `-screen after` to open the rewritten CLAUDE.md; anything else opens the
/// original. The segmented control switches between them.
@main
struct DemoApp: App {
    var body: some Scene {
        WindowGroup {
            RootView(screen: UserDefaults.standard.string(forKey: "screen") == "after" ? .after : .before)
        }
    }
}

enum Screen: String, CaseIterable, Identifiable {
    case before = "Before"
    case after = "After"
    var id: Self { self }
}

struct RootView: View {
    @State var screen: Screen
    private let linter = InstructionLinter()

    var body: some View {
        NavigationStack {
            LintReportView(title: title, text: text, report: linter.lint(text))
                .navigationTitle("Sandbox Brief")
                .navigationBarTitleDisplayMode(.inline)
                .safeAreaInset(edge: .top) {
                    Picker("CLAUDE.md version", selection: $screen) {
                        ForEach(Screen.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.bottom, 6)
                }
        }
    }

    private var text: String { screen == .after ? Samples.afterFile : Samples.beforeFile }
    private var title: String {
        screen == .after ? "CLAUDE.md, scoped, with SandboxBrief" : "CLAUDE.md before: broad search, broad authority"
    }
}
