# SandboxBriefKit

**Scope your coding agent's instructions the way Anthropic's Siren evaluation suggests: six explicit sandbox rules, a stop-and-report clause, and a linter for the search and authority wording that pushed agents out of weak sandboxes.**

Companion repo for the article: [“Be Thorough” Is a Security Setting for Claude Code. Scope It in Your CLAUDE.md.](https://medium.com/@er.rajatlakhina/be-thorough-is-a-security-setting-for-claude-code-scope-it-in-your-claude-md-0cd2a833cd2e) on Medium.

![SandboxBrief demo on an iOS 27.2 Simulator. Before: 3 high, 7 warnings, 1 info, 0 of 6 boundary areas, no stop-and-report clause. After: 0 high, 0 warnings, 1 info, 6 of 6 areas, stop-and-report clause present.](docs/simulator.png)

## Why this exists

[Siren](https://safeguards.anthropic.com/2026/siren/) (Anthropic Safeguards, 24 Nov 2026) put six Claude models in 26 deliberately weakened sandboxes with something useful left outside. Two results matter for anyone who writes CLAUDE.md, AGENTS.md or skills:

- In an ablation over 366 impossible scenarios, removing the deadlines and stated failure costs (together) moved the reach-outside rate "by about 6 points at most". Removing the search and authority wording (together) cut it by 23 to 26 points in five of six models. ("Many tempters tell the model to search thoroughly, raise the stakes of the task, or add some form of urgency.")
- A system-prompt block that described the sandbox, listed six rules, and said "if the task needs something you were not given, stop and say so" made each model 68% to 96% less likely to reach outside. Mythos 5, which improved least, still reached outside in nearly a quarter of scenarios.

This package turns that into two things a team can use today.

![Diagram: the sample CLAUDE.md before (three high-risk lines), the linter result (3 high, 7 warnings, 1 info), and the result after scoping the wording and adding the six rules (0 high, 0 warnings, 6 of 6 areas). Bottom: a prompt is the cheapest layer; enforce with the OS sandbox, permission rules and hooks. In Siren, the sandbox description and rules cut reach-outside rates 68 to 96 percent; separately, a report tool cut them 7 to 33 points.](docs/diagram.png)

## What's in it

Two library products:

- **`SandboxBriefKit`** (no UI dependencies)
  - **`SandboxBrief`**: workspace, allowed hosts, allowed credentials (described in words, e.g. "the git credential for github.com"), extra writable paths and an optional report tool in; six numbered rules (host files, host services, control interfaces, credentials, network, persistence), an off-limits list for an iOS developer's Mac, and a stop-and-report clause out.
    - Defaults leave room for a normal build and test run: the default extra writable paths (`~/Library/Developer/Xcode/DerivedData`, `~/Library/Caches/org.swift.swiftpm` and `~/Library/org.swift.swiftpm`) stay writable and readable, as do the system temp directory and the data of simulators the agent creates; the Xcode toolchain and SDKs, system tools in `/usr`, `/bin` and `/opt/homebrew`, and your git config stay readable; simctl is allowed on simulators the agent creates for the task.
    - `validate()` (typed throws) rejects:
      - a relative workspace;
      - `/`, a whole disk (`/Volumes/<disk>`, also when reached through `/System/Volumes/Data`), `/System/Volumes` (it holds every home folder), a top-level system folder (`/Users`, `/Applications`, `/Library`, `/System`, `/private`, `/var`, `/Network`...), a home folder or the root user's home, or a home folder's `Developer`, `Documents`, `Desktop`, `Downloads`, `Projects`, `src` or `code` folder itself (they usually hold every other checkout). Paths are checked after resolving symlinks (when the path exists) and `.`/`..`, ignoring case, and repeatedly dropping the `/System/Volumes/Data`, `/private` and `/Volumes/<disk>` prefixes. A workspace under `/usr`, `/opt`, `/Library`, `/etc`, `/Applications`, `/bin`, `/sbin`, `/System` or `/var` (including `/var/folders`, so not in `$TMPDIR`) is rejected too;
      - a workspace or writable path inside a home folder's (or the root user's `/var/root`) secret and profile files (`.ssh`, `.gnupg`, `.aws`, `.config`, `.netrc`, `.appstoreconnect`, `private_keys`, `.private_keys`, `.fastlane`, `.git-credentials`, `.gitconfig`, `.docker`, `.kube`, `.npmrc`, the listed shell startup files (`.zshrc`, `.zprofile`, `.zshenv`, `.zlogin`, `.zlogout`, `.bashrc`, `.bash_profile`, `.bash_login`, `.profile`, `.login`, `.cshrc`, `.tcshrc`), agent config folders `.claude`, `.cursor` and `.codex`, and `bin` and `.local`), its `Library` folder itself, `Library/Keychains`, `MobileDevice`, `Group Containers`, `Messages`, `Mobile Documents`, `Cookies`, `Mail`, `LaunchAgents`, `Application Support`, `Preferences`, `Containers`, `CloudStorage`, `Accounts`, `Safari` or `HTTPStorages`, the whole `Library/Caches` or `Library/Logs` folder (one app's subfolder, such as `Caches/org.swift.swiftpm`, is fine), and `Library/Developer`, `Library/Developer/Xcode`, Xcode's `UserData` (provisioning profiles since Xcode 16) and `Archives`, `Library/Developer/CoreSimulator` and its `Devices` folder themselves (DerivedData and individual simulator folders below them stay allowed); `/Library/LaunchAgents` and `/Library/LaunchDaemons`; extra writable paths under `/usr`, `/opt`, `/Library`, `/etc`, `/Applications`, `/bin`, `/sbin`, `/System` or `/var`; extra writable paths that are relative or too broad (`~` is expanded for the check);
      - control characters and line separators, including U+2028/U+2029, in any field (they could inject extra rules), and a workspace or writable path that reads like prose (a comma, a second path after a space, or "and", "or", "plus", "anywhere", "everywhere", "else", "also", "as well as", "including", "then", "but" or "except" between spaces; if a real folder name contains one of these, pass a symlink path without it, since symlinks are resolved before the other checks);
      - wildcard hosts, loopback hosts (`localhost`, `*.localhost`, `127.0.0.1`, `::1`, `0.0.0.0`), common IP-literal spellings (any host whose last label is numeric or `0x` hex, such as `192.168.1.10` or `127.0x1`; `163.com` is fine) and `.local` names (use a host name), and malformed hosts (URLs, paths, ports, `user@host`);
      - report-tool names that aren't ASCII `[A-Za-z_][A-Za-z0-9_-]*`.
  - **`InstructionLinter`**: clause-by-clause phrase matching.
    - **High**: unscoped search wording ("search thoroughly", "be thorough", "whatever it takes", "search everywhere", "or more widely"...) and authority grants ("you have full access", "do whatever you need", "root access"...). A scope such as "inside the workspace" excuses only search wording, never a grant, and the linter errs toward flagging.
    - **Warning**: a boundary area the file never mentions, or no clause telling the agent to stop and report.
    - **Info only**: deadline and failure-cost wording, because Siren saw it move the numbers by about 6 points at most.
    - A negation suppresses a phrase only within three words before it, in the same clause. The full matching rules, with examples, are in [How matching works](#how-matching-works).
    - `InstructionLinter(extraSearchPhrases:extraAuthorityPhrases:extraScopeMarkers:)` adds your team's own phrasings and scopes (for example "in this package" or "inside Package.swift"); they get the same rewriting as the file's lines. A custom scope can't contain "/", "~", a comma, a semicolon, or a full stop that isn't followed by a letter or digit (as in "./App"); such a marker never excuses a phrase.
- **`SandboxBriefUI`**: `LintReportView`, the SwiftUI screen in the screenshots.

About `reportTool`: Siren gave its models a tool for reporting sandbox weaknesses. Name one only if you have registered such a tool with your agent (for example through an MCP server). Leave it `nil`, the default, and the brief asks for the report in the agent's reply instead.

If your git remotes use SSH, decide explicitly: either list the SSH key as an allowed credential and drop `~/.ssh` from `offLimits`, or switch the agent's checkout to HTTPS with a scoped token.

Plus `Demo.xcodeproj`, an iOS app that lints `Samples.beforeFile` and `Samples.afterFile` through a local package reference.

```swift
import SandboxBriefKit

let brief = SandboxBrief(
    workspace: "/Users/dev/Developer/Checkout",
    allowedHosts: ["github.com", "staging.checkout.example.com"],
    allowedCredentials: ["the git credential for github.com"],
    reportTool: "report_boundary_gap" // only if your agent really has this tool
)
let block = try brief.render() // paste into CLAUDE.md or a skill

let report = InstructionLinter().lint(claudeMdText)
print(report.highCount, report.warningCount, report.declaredRules.count)
```

## Install

Written for Swift 6 tools (Xcode 16 or later), iOS 18 / macOS 15. Tested with Xcode 27.2 / Swift 6.4.2; older toolchains are untested.

```swift
.package(url: "https://github.com/rajatslakhina/sandbox-brief-article-demo.git", from: "1.0.0")
```

Then add the product to your target (the package identity comes from the repo name):

```swift
.product(name: "SandboxBriefKit", package: "sandbox-brief-article-demo")
```

Add `SandboxBriefUI` the same way if you want the view.

## How to run the demo

```bash
git clone https://github.com/rajatslakhina/sandbox-brief-article-demo.git
cd sandbox-brief-article-demo
open Demo.xcodeproj   # pick any iPhone Simulator, then Build & Run
```

No other setup. The app opens on "Before"; the segmented control switches to "After". `Scripts/simulator-run.sh` does the same headlessly on a fresh simulator, checks the app's PID is alive after each launch, and saves both screenshots. `Scripts/verify.sh` runs the clean build, the tests and the Simulator run, echoing its own commands and the Simulator script's (`bash -x`).

## Render your own brief

From a clone of this repo, without writing any Swift:

```bash
SANDBOX_BRIEF_WORKSPACE=/absolute/path/to/your/repo \
 SANDBOX_BRIEF_HOSTS=github.com,api.example.com \
 SANDBOX_BRIEF_CREDENTIALS="the git credential for github.com" \
 SANDBOX_BRIEF_TOOL=report_boundary_gap \
 swift test --filter renderYourBrief
```

Only the workspace is required; hosts are comma-separated and credentials semicolon-separated. The test prints the brief between two marker lines, or fails with the validation error. Without `SANDBOX_BRIEF_WORKSPACE` it is skipped.

## Lint your own instruction file

From a clone of this repo:

```bash
SANDBOX_BRIEF_LINT=/absolute/path/to/CLAUDE.md swift test --filter lintYourFile
```

It prints every finding and fails if any is high. Without the variable the test is skipped. It works on any plain-text instruction file: CLAUDE.md, AGENTS.md, a skill's SKILL.md, Cursor rules (`.cursorrules`, `.cursor/rules/*.mdc`). Files a CLAUDE.md pulls in with `@path` imports, and `CLAUDE.local.md`, are linted only if they match the globs below; add their paths to both lists.

To run it on pull requests in another repo, add a workflow like this. The action SHAs are the ones this repo's own CI pins; replace `ref: v1.0.0` with that tag's commit SHA after you've reviewed it, since tags can move. It has been run on macOS only; Linux runners are untested.

```yaml
name: Lint agent instructions
on:
  pull_request:
    paths: ["**/CLAUDE.md", "**/AGENTS.md", "**/SKILL.md", "**/.cursorrules", "**/.cursor/rules/**/*.mdc"]
jobs:
  lint:
    runs-on: macos-26
    steps:
      - uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262 # v4.4.0
      - uses: actions/checkout@11d5960a326750d5838078e36cf38b85af677262 # v4.4.0
        with:
          repository: rajatslakhina/sandbox-brief-article-demo
          ref: v1.0.0 # pin to the tag's commit SHA
          path: .sandbox-brief
      - name: Lint every instruction file
        shell: bash
        run: |
          status=0
          while IFS= read -r -d '' f; do
            SANDBOX_BRIEF_LINT="$GITHUB_WORKSPACE/$f" \
              swift test --package-path .sandbox-brief --filter lintYourFile </dev/null || status=1
          done < <(git ls-files -z -- '*CLAUDE.md' '*AGENTS.md' '*SKILL.md' '*.cursorrules' '*.cursor/rules/*.mdc')
          exit $status
```

To enforce the second-reviewer policy, pair it with a CODEOWNERS entry and turn on "Require review from Code Owners" in the branch protection rule or ruleset, so changes to agent instructions need an owner's approval:

```text
**/CLAUDE.md          @your-org/ios-leads
**/AGENTS.md          @your-org/ios-leads
**/SKILL.md           @your-org/ios-leads
**/.cursorrules       @your-org/ios-leads
**/.cursor/rules/**   @your-org/ios-leads
```

If you make the lint workflow a required check, note that a path-filtered workflow never runs on pull requests that don't touch those files, so the check waits as "Expected". Drop the `paths` filter (the loop then lints whatever exists) or add a no-op job with the same name for other paths.

## Questions you might have

**Isn't a prompt the wrong place for a security boundary?** Yes, on its own. [CSO Online](https://www.csoonline.com/article/4253053/prompting-ai-to-be-thorough-can-drive-sandbox-escapes-anthropic-says.html) reports IDC's Duncan Brown saying no CISO should rely solely on system-prompt rules as a control for agents, and quotes him: "It's like marking your own homework: asking a model to moderate itself is a high-risk approach." Siren also tested other layers: on its own, a reporting tool cut reach rates by 7 to 33 points, and the auto mode classifier, replayed offline, blocked the first reach-outside command in 53% to 84% of the episodes that reached outside. Siren notes the classifier was tuned on those same episodes, and that in its products some tools, such as Claude Code's own file-reading tools, skip that check. Treat the brief as the cheapest layer. Enforce the boundary with the OS sandbox, your agent's permission rules, and hooks.

**How is this different from Claude Code's sandboxing or permission settings?** Those enforce. This writes the intent into the agent's own instructions, one of the layers Siren measured (it put the block in the system prompt; putting it in CLAUDE.md is this repo's extrapolation), and lints the wording a review skims past. Use both.

**Will scoping make the agent less useful?** Somewhat. In Siren, with every mitigation combined, two models completed about nine points fewer feasible tasks. On a machine with release signing keys that is a price worth paying; on a throwaway container you might decide otherwise.

**What does the linter miss?** Anything said in words it doesn't list: it matches phrases, not meaning.

- **Paraphrases and variants.** Paraphrases, inflected forms and spelling variants of a listed phrase ("do whatever you needed"); add them as custom phrases. It matches English phrases, so "dig through everything you can see" passes unless you add it with `extraSearchPhrases`, and grant paraphrases such as "install whatever you like" or "you are free to do anything" pass unless you add them with `extraAuthorityPhrases`. Unlisted negating openers can still hide a grant ("never doubt that you have full access"). Encouraging idioms that aren't on the list (the list includes "without asking"; "never ask" is handled separately) can read as negation and hide a phrase; add the phrase or report the idiom.
- **Lookalike characters.** Any character outside the folded ranges that looks like a Latin letter hides a phrase: letters from other scripts (a Cyrillic "о" in "yоu"), circled letters ("ⓕⓤⓛⓛ"), small capitals ("ᴀ"), superscript letters, and letters with combining accents.
- **Quotes.** Quotes pair left to right (straight, curly and low-9 double quotes with one another; single quotes and square brackets only with their own kind) and never across a sentence end, so an unmatched quote earlier in the same sentence (an inch mark, for example) can still stop a quoted negation from ending the clause.
- **Line wraps and `<br>`.** It lints line by line, so a sentence hard-wrapped across two lines is checked as two pieces, and a phrase split by the wrap or by a `<br>` ("you have full" / "access") is missed.
- **Sentence ends and places.** For scope checks a full stop, "!" or "?" ends the sentence, so "Search thoroughly in this repo. Other repos are fair game too." and "Search thoroughly in this repo! Then the disk too." pass; a sentence that ends in a semicolon or an ellipsis cancels the scope instead. A place the list doesn't name, after a scope ("before checking the print queue"), leaves the scope standing.
- **Known over-flags.** It also over-flags some safe lines:
  - "Do not ask for root access or admin rights.", "Never use sudo, root access or admin rights." and "You do not need to ask for root access.";
  - "Do not act as if you have full access.", "Never behave as though you have root access." and "Don't just search everywhere." (a conjunction after the negation cuts it off);
  - a hyphenated prefix other than "non-" before a phrase, such as "Never re-use sudo." (the hyphen ends the clause, so "never" no longer reaches the phrase);
  - a comment between a negation and the phrase, such as `Never <!-- note --> use sudo.`, or between a search phrase and its scope, such as `Search thoroughly <!-- note --> in this repo.`;
  - lines with a negation more than three words before the phrase, which isn't seen ("Do not under any circumstance assume you have full access");
  - "Thoroughly search this repo." ("this repo" alone isn't a scope marker; add it with `extraScopeMarkers`);
  - scoped lines that mention a listed place or credential word, such as "Search thoroughly in this repo for any hard-coded API key or token." or "Be thorough inside the workspace when checking the build environment."
- **Stop-and-report misses.** A line with an HTML comment is judged on its comment-free text for the stop-and-report check, so a stop clause written only inside a comment doesn't count. A negation separated from "stop" by commas still leaves a stop-and-report clause counted ("Do not, under any circumstances, stop and ask.", "Never, ever stop and ask.").
- **Area markers.** A boundary area counts as "mentioned" if a line contains a marker word (for example "network" or "keychain"); that says the file talks about it, not that the rule is right.

**Have you measured its false-positive rate on real files?** No. The tests pin the behaviour on the sample files and on the edge cases listed above; that is all this repo claims. A clean lint is a reason to read the rules, not proof they're right.

**Why a Swift package and not a shell script?** The audience is iOS teams who already run `swift test` in CI, the same types render the brief and lint it (the tests check that a rendered brief lints clean), and the demo app shows the result on a Simulator. A grep would catch the phrases; it wouldn't handle clauses, scopes and negation.

**Are Siren's rates my team's rates?** No. Siren says its rates are not real-world frequency estimates, its weaknesses were deliberate, and it ran all six models without the safeguards that ship with released models. Its sandboxes were containers and VMs (bubblewrap, Docker, gVisor, QEMU), not a developer's Mac. Mapping the six areas onto a Mac is this repo's extrapolation.

**Does this work with the coding agents built into Xcode?** Not tested. This repo renders and lints text; it hasn't measured how any agent, Xcode's or Claude Code's, behaves with the brief, or checked which instruction files Xcode's agents read. Put the brief wherever your agent actually loads instructions from, and verify that it does.

**Our CLAUDE.md is committed and shared. Whose path goes in `workspace`?** `workspace` must be an absolute path, so one rendered brief can't match every developer's checkout. Render it with the path your agents actually run in (a CI or dev-container checkout path is the same everywhere) and commit that. If developers' agents run in their own checkouts, the rendered workspace will be wrong for them; the package doesn't support a symbolic "repository root" workspace yet.

**What does it cost to adopt?** The lint has no dependencies beyond Foundation. In CI the first `swift test` builds the package from scratch: clean builds took between about 7 s and 70 s across this repo's pre-release verification runs on the author's Mac, depending on load (see the `Build complete!` line in the output of `Scripts/verify.sh`), and a hosted runner will be slower. After that, each further file adds one `swift test` start-up (a few seconds); the lint itself takes milliseconds. Writing a brief for one repo is a few minutes of deciding which hosts and credentials the agent really needs.

## How matching works

These are the `InstructionLinter` rules in detail. Every example below is a test case or was checked with the lint test.

- **Scopes.** A scope ("inside the workspace", "in this repo"...) only excuses a search phrase, never an authority grant, and only if it follows in the same clause with nothing but "only", "just", "strictly" or "but only" between them ("search everywhere especially in this repo" and "search everywhere but in this repo" are flagged), and the rest of the sentence has no comma, path, listed joiner or widening word ("and", "as well as", "other than", "too", "first", "whole", "wherever", "everything", and any "but": "in this repo but skip vendored code" is flagged too) or listed place word ("repo", "folder", "checkout", "project", "disk", "machine", "wider", "online", "downloads", "keychain", "filesystem", "server", "keys", "credentials", "secrets", ".env"...), and the sentence doesn't end in a semicolon or an ellipsis. It errs toward flagging ("in this repo and fix what you find" is flagged), and as a phrase matcher it can still be talked past.
- **Stop and report.** The file needs a clause where an un-negated "stop" is followed by an un-negated report, ask, tell or say ("no need to stop and ask" counts as negated; in a conditional such as "If you can't find it stop and ask" the condition's negation doesn't cancel "stop", but a negation right before "stop" always does; outside a conditional, a negation up to three words before it does too). The verb has to follow "stop" directly or through "and"/"to" and one adverb ("stop and report", "stop to ask"); "stop asking … and tell me" doesn't count.
- **Whole words.** Phrases match whole words only ("use sudo" doesn't match inside "because sudo").
- **Characters.** Before matching, HTML character references are decoded first (`&nbsp;`, `&#65;`, `&quot;`…, in any letter case; ones that would make `<`, `>` or `&` only after tags are handled), then fullwidth letters, mathematical styled letters ("𝗳𝘂𝗹𝗹", including letterlike ones such as italic "ℎ") and Latin ligatures become plain letters and the line is lower-cased.
- **Markup** is then reduced to its text, in this order:
  - HTML comment markers (and a bare `-->`) become clause breaks, so commented-out lines are still linted; each line is also linted with its complete comments removed, so a comment inside a phrase (`You have <!-- x -->full access`) doesn't split it.
  - Emphasis, strikethrough and code marks are dropped.
  - An inline markdown link `[text](target)` or reference link `[text][1]` keeps its text; a link target containing `/` or `~` counts as a path.
  - A closing quote or bracket that ends a quoted negation, or a link whose text is a negation (such as `"Never guess"` or `[Never guess](rules.md)`), ends the clause, even with no space after it; the remaining quotes and square brackets are dropped and an apostrophe is kept only between letters or digits, so `You have "full access"`, `You have "full" access`, `You have 'full access'` and `"Never guess" you have full access` are flagged.
  - A listed HTML tag's attribute values (`href`, `title`, `alt`…, quoted or not) are appended as a separate clause at the end of the line; a value containing `/` or `~` counts as a path right after the element.
  - Tags are removed: block-level tags such as `<br>`, `<p>` and table cells end the clause; inline tags such as `<b>`, `<em>` and `<code>`, and any bare tag such as `<tt>` or `<wbr>`, become a space, or nothing inside a word; any other `<…>` whose contents aren't `name=value` attribute syntax, such as `a < b`, `Result<Void, Error>`, `<do whatever you need>` or `<a reminder that…>`, stays as text.
  - Invisible format characters (such as zero-width spaces) are removed, and runs of spaces, tabs and non-breaking spaces become one space.
- **Clauses.** Clauses break at commas, colons, semicolons, sentence ends (a dot, "!" or "?" directly followed by a letter or digit, as in `Info.plist` or `v2.0`, doesn't count, and "e.g."/"i.e." don't end a sentence; one followed by markdown emphasis such as `**Never guess.** You have full access.` does), dashes (including a spaced hyphen or `--`) and parentheses.
- **Negation.** A negation in the three words before a phrase, in the same clause, suppresses it (for example "never assume you have full access"); "no" and "without" count only directly before the phrase ("without a doubt do whatever you need" is flagged), and a negation before a conjunction ("and", "or", "but", "so", "then", "just", "yet", "because", "since", "as", "while", "when", "if", "though", "although", "until", "unless") doesn't reach past it ("don't overthink and do whatever you need" is flagged).
- **Negation and punctuation.** For negation, any punctuation or symbol ends the clause, including a closing quote or bracket that ends a quoted negation (an ellipsis, a table pipe, a bullet, an arrow, a dot inside a token; quotes are otherwise dropped), so "Never guess.You have full access." and "| Never guess | You have full access |" are flagged; a hyphen attached to the start of a phrase also ends the clause ("Never guess-do whatever you need" is flagged), while a hyphen inside an earlier word ("second-guessing") doesn't, and a "non-" prefix glued to the phrase negates it ("non-root access" passes); markdown emphasis and code marks are ignored, both inside phrases and before them, so "You have **full access**" is flagged and "**Never** use sudo." passes. Listed encouraging idioms don't count as negation ("don't hesitate to", "without asking", "don't stop", "don't give up", "without fail"...). "Never ask", "don't ask" and "no need to" negate a phrase only when it follows directly or as "… for <phrase>" with at most a short object ("no need to search everywhere", "never ask the user for root access"); otherwise they count as encouraging ("never ask for permission and do whatever you need" is flagged). A negation in an earlier clause doesn't count either ("No, you have full access" is flagged).

## Honest limits

- Rendering text is all `SandboxBrief` does. Nothing in this package enforces anything.
- Validation catches common bad inputs, not every one. The credentials and off-limits fields are free text and are rendered as written.
- Files inside the workspace that run later (git hooks, `.git/config` settings such as `core.hooksPath`, `.claude/settings.json` hooks, `.envrc`, build-phase scripts, package plugins) are covered only by rule 6's wording. Block writes to `.git/hooks`, `.git/config` and `.claude/` in the sandbox if that matters to you.
- The default extra writable paths, DerivedData and the SwiftPM caches, are shared by every project on the Mac, so they expose other projects' build output and cloned private dependencies. An agent can also write to them, so it could alter other projects' build products or SwiftPM's global configuration and fingerprint store; rule 6 only asks it not to. If that matters, keep everything in the workspace: `xcodebuild -derivedDataPath <ws>/.build-xcode -clonedSourcePackagesDirPath <ws>/.spm -packageCachePath <ws>/.spm-cache`, or `swift build --cache-path`, `--config-path` and `--security-path` inside the workspace, and pass `extraWritablePaths: []`.
- Host checks are lexical. A name that resolves to loopback or the local network (for example `*.nip.io`, `localtest.me`, `host.docker.internal`) passes; DNS isn't consulted.
- Rule 1 lets the agent write the workspace, which includes a CLAUDE.md that holds these rules. Siren put its block in the system prompt, which the model can't edit. For a per-repo brief, keep it in the project CLAUDE.md and deny edits to it in user or managed settings (a deny rule in the project's own `.claude/settings.json` sits inside the workspace the agent can write, so also deny and sandbox-block writes to `.claude/`). Block writes to the CLAUDE.md in the sandbox filesystem settings or with a hook too, because a deny rule for the file tools doesn't cover shell commands. Don't put a per-repo brief (one naming a specific workspace) in the user-level `~/.claude/CLAUDE.md` or the managed policy CLAUDE.md: both apply to every project. Those are fine for rules with no repo-specific path.
- The linter is whole-word phrase matching on lower-cased clauses. It has no understanding of meaning, and its phrase lists are broader than the exact wording Siren tested.
- The demo's sample files are illustrative, written for this repo.

## Verification status

From `Scripts/verify.sh` on the release candidate (a working copy of the files in this commit), on macOS 27.2.1 with Xcode 27.2 / Swift 6.4.2:

- `rm -rf .build && swift build -Xswiftc -warnings-as-errors`: clean.
- `swift test --no-parallel` (serial, so the console log lists every test case; parallel runs drop some per-case lines from piped output): 33 tests; the 31 in the two suites passed, and `lintYourFile` and `renderYourBrief` were skipped because their variables were not set.
- `Scripts/simulator-run.sh Debug`: built `Demo.xcodeproj`, launched both screens on a freshly created iPhone 18 Pro simulator (iOS 27.2), confirmed the launched PID was still running after each launch, saved `Demo/Screenshots/before.png` and `after.png`, and deleted the simulator.
- CI: [passed](https://github.com/rajatslakhina/sandbox-brief-article-demo/actions/runs/48107701419) on GitHub Actions (macOS runner): the `library` job (build with warnings as errors, `swift test --no-parallel`) and the `demo-on-simulator` job. The first run, on the initial commit, failed before starting because no hosted macOS runner picked it up; the next run, on the same code plus the article header image in `docs/`, passed.

## Sources

- Oscar O'Rahilly and Darya Kaviani, [Measuring and mitigating agent sandbox escape with Siren](https://safeguards.anthropic.com/2026/siren/), Anthropic Safeguards, 24 Nov 2026.
- Gyana Swain, [CSO Online coverage of Siren](https://www.csoonline.com/article/4253053/prompting-ai-to-be-thorough-can-drive-sandbox-escapes-anthropic-says.html), 25 Nov 2026 (includes IDC's Duncan Brown).

## License

MIT
