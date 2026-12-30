# Project Instructions for AI Coding Agents

**Last updated:** 2026-12-30

<!-- {preamble} -->

<!-- {fragment preamble.md} -->
# ⚠️ Before You Start

Run `/init-session` at the beginning of each new session, OR read this entire file before proceeding.

**DO NOT** make code changes or commits until you have done one of the above.
<!-- {/fragment} -->

<!-- {mission} -->

<!-- {fragment mission-statement.md} -->
## Mission Statement

Internote is a native macOS note-taking app that stores every note as a plain org file. It is the first frontend for [Intertext](https://github.com/heikopanjas/intertext) (`../intertext`), the headless document engine, and uses the typography of [Interdict](https://github.com/heikopanjas/interdict) (`../interdict`). It replaces the earlier "Zack" quick-capture idea.

Key features of v1:

- Capture window: a floating panel opened by a global hotkey from any app, so a note is saved in seconds
- Main window: lists earlier notes, filtered by context, tag, or search, with an editor for the selected note
- Full-text search through SQLite FTS5
- Organization by any number of contexts and tags per note, kept only as org file tags (`#+FILETAGS: :@Name:name:`) and typed in the text as `@Name` and `#name`
- Simple TODO lists, such as grocery lists, as org checkboxes that can be ticked in the app
- Automatic updates through Sparkle

Out of scope for v1: org-agenda features (scheduling, deadlines, recurring tasks), sync, iOS, Markdown notes, and attachments.

The org files are the only source of truth. Everything else, the SQLite index included, can be rebuilt from them, so a note edited in Emacs is never second-class.

How the app is built is in `Docs/Internote software specification.md`. The full plan, with the note file format, the Intertext changes (Part A, phases L, M, N), the app phases (B1 to B6), the SQLite schema, the theme rules, and the definition of done, lives in `Docs/Internote — implementation plan.md`. Read it before implementing a feature.
<!-- {/fragment} -->

<!-- {fragment technology-stack.md} -->
## Technology Stack

- **Language:** Swift 6 with strict concurrency checking
- **Platform:** macOS 15 or later, Apple Silicon (arm64) only
- **UI Framework:** AppKit only (`main.swift`, an AppKit `AppDelegate`, a code-built `MainMenu`, no storyboards, no SwiftUI)
- **Text System:** TextKit 2 (`NSTextView` on `NSTextLayoutManager` and `NSTextContentStorage`) rendering Intertext's `PresentationSnapshot`
- **Document Engine:** Intertext, product `Intertext`, used through `LiveWorkspace` (`IntertextHost`). Branch `develop` until Intertext tags a release
- **Storage:** one `.org` file per note in a user-chosen notes folder; a derived SQLite index (system `libsqlite3.tbd`, FTS5) behind a small Swift wrapper, no GRDB
- **Dependencies:** [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) exact 3.1.0 for the global capture hotkey and its recorder, as in Interdict, and [Sparkle](https://github.com/sparkle-project/Sparkle) exact 2.11.1 for updates
- **CI:** GitHub Actions on `macos-26` runners, with the feed for Sparkle on GitHub Pages
- **Project Generation:** XcodeGen, with `project.yml` as the source of truth, set up like Interdict's
- **Build Tools:** Xcode, `xcodebuild`, and `build.sh`
- **Package Manager:** Swift Package Manager, declared through XcodeGen
- **Testing Framework:** Swift Testing, in a unit-test bundle hosted by the app
- **Formatting:** swift-format (`.swift-format`, 187-column lines, 4-space indent) and `.editorconfig`
- **Version Control:** Git. All work happens on `develop` (created 2026-12-20) and lands there. `main` (created 2026-12-25) holds only releases: a pull request from `develop` publishes one when it is merged. The ruleset "Protect main" refuses direct pushes, force pushes, and deletion, also for admins
- **Version Manifest:** `VERSION` file in the repository root, starting at 0.1.0, written into `.build/Version.xcconfig` by a `preGenCommand`. MINOR bump per app phase until 1.0
- **Bundle Identifier:** `com.panjas.internote`
- **Development Team:** `8J2G689FCZ`, as in Interdict
- **Signing:** no sandbox; hardened runtime. Every build, Debug included, signs manually with the Developer ID Application certificate and the Developer ID provisioning profile "Internote macOS", as in Interdict
- **UI Language:** English, localizable through a String Catalog
- **License:** MIT (see `LICENSE`). Copyright notices name the holder without a year, so they never need updating
<!-- {/fragment} -->

## Session Protocol

When starting a new session, read this entire file and confirm you have
understood the project instructions before proceeding. Summarize the project
purpose and key conventions briefly. Do not make changes until you have
confirmed your understanding.

<!-- {principles} -->

<!-- {fragment core-principles.md} -->
## Primary Instructions

- Avoid making assumptions. If you need additional context to accurately answer the user, ask the user for the missing information. Be specific about which context you need.
- Always provide the name of the file in your response so the user knows where the code goes.
- Always break code up into modules and components so that it can be easily reused across the project.
- All code you write MUST be fully optimized. ‘Fully optimized’ includes maximizing algorithmic big-O efficiency for memory and runtime, following proper style conventions for the code, language (e.g. maximizing code reuse (DRY)), and no extra code beyond what is absolutely necessary to solve the problem the user provides (i.e. no technical debt). If the code is not fully optimized, you will be fined $100.

### Working Together

This file (`AGENTS.md`) is the primary instructions file for AI coding assistants working on this project. Agent-specific instruction files (such as `CLAUDE.md`, `.github/copilot-instructions.md`, `.cursorrules`) reference this document, maintaining a single source of truth.

When initializing a session or analyzing the workspace, refer to instruction files in this order:

1. `AGENTS.md` (this file - primary instructions and single source of truth)
2. Agent-specific reference file (if present - points back to AGENTS.md)

### Update Protocol (CRITICAL)

**PROACTIVELY update this file (`AGENTS.md`) as we work together.** Whenever you make a decision, choose a technology, establish a convention, or define a standard, you MUST update AGENTS.md immediately in the same response.

**Update ONLY this file (`AGENTS.md`)** when coding standards, conventions, or project decisions evolve. Do not modify agent-specific reference files unless the reference mechanism itself needs changes.

**When to update** (do this automatically, without being asked):

- Technology choices (build tools, languages, frameworks)
- Directory structure decisions
- Coding conventions and style guidelines
- Architecture decisions
- Naming conventions
- Build/test/deployment procedures

**How to update AGENTS.md:**

- Maintain the "Last updated" timestamp at the top
- Add content to the relevant section (Project Overview, Coding Standards, etc.)
- Log every change in the "Recent Updates & Decisions" log in `UPDATES.md` with:
  - Date (with time if multiple updates per day)
  - Brief description
  - Reasoning for the change
- New log entries go directly below the changelog marker in `UPDATES.md`, newest first; load the `recent-updates` skill for the full rules
- Preserve the AGENTS.md structure: title header → timestamp → main instructions
<!-- {/fragment} -->

<!-- {fragment best-practices.md} -->
## Best Practices

### When Updating This Repository

1. **Maintain Consistency**: Keep code style consistent across the codebase
2. **Test First**: Write tests before implementing features when applicable
3. **Document Changes**: Update documentation when changing functionality
4. **Code Review**: The maintainer reviews and approves every commit. Build and test the project (`./build.sh --test`) before asking for a review
5. **Date Changes**: Update the "Last updated" timestamp in this file when making changes
6. **Log Updates**: Add entries to the "Recent Updates & Decisions" log in `UPDATES.md`

### Development Guidelines

This file only says how to work on the project. How the app is built, and why, is in `Docs/Internote software specification.md`. It is long: **before you change an area, read its section there** (`grep -n '^## '` lists them), and not the whole file.

| You change | Read section |
|---|---|
| Anything, once | 1 Principles, 2 Structure and concurrency |
| Title, tags, sharing, IDs, or anything else in an org file | 3 Note format |
| Reading, writing, watching, or closing files | 4 Files, saving and recovery |
| Lists, search, queries, SQL | 5 Index and search |
| Windows, sidebar, title bar, tabs, history | 6 App, main window and tabs |
| The New Note panel or its draft | 7 New Note panel |
| The title, the chips, the popup for properties | 8 Note header and properties |
| The text view, styling, markup, tables, folding, keys | 9 Editor |
| Links and headings | 10 Links |
| Fonts, spacing, colors, line length, the icon | 11 Look |
| Popups, settings tabs, rows of labels and controls | 12 Popups and settings |
| Anything a model gets, reads, or answers | 13 AI queries |
| Paper, PDF, the manual's window | 14 Printing and manual |
| `build.sh`, `project.yml`, signing, workflows, Sparkle | 15 Build, signing, updates and releases |

**Where to write things down** (this narrows the Update Protocol above): how a part works and why it was decided goes into its section of the specification, in the same change as the code. Only a rule for every change goes here, in one or two sentences. This file has to stay below 32 KiB, the most that Codex reads; `./build.sh --test` checks that.

**Plans:** `Docs/Internote — implementation plan.md` and `Docs/Features implementation plan.md` have the phases and features, step by step: settle a step's decision first, and update its status when it is done. The features come from the maintainer's note "Features & Ideas". `Docs/Internote and Intertext review and fix plan.md` has what is left of the review. A plan only has what lies ahead (the maintainer, 2026-12-30): take finished items out, and never write into it what was released, which belongs in `UPDATES.md`. Where neither a plan nor the specification says anything, Interdict's `AGENTS.md` decides.

**Intertext** has its own repository (`../intertext`), `AGENTS.md`, definition of done, and versioning. Read its `AGENTS.md` and `Docs/intertext_software_design.md` before changing it. It stays headless and Foundation-only, and nothing in it mentions Internote.

Rules for every change:

- **slopctl:** never change a file that slopctl manages (listed in `.slopctl/tracker.yml`: `CLAUDE.md`, the skills, the commands, `.swift-format`, and others). It relies on them being unchanged. The only exceptions are `AGENTS.md` and `UPDATES.md`
- **Files:** the org files are the only source of truth. Never write a file the user didn't edit in the app: opening and closing a note leaves it byte for byte unchanged. A file is only deleted when its content is known to be the app's own or the version the edits started from. Nothing may need Git in the notes folder or assume it
- **Changing notes:** go through `NotesLibrary`, in the note's turn (`inTurn(for:_:)`). Every new way to change a note checks `isClosed`
- **Comparing sources:** by their bytes (`String.isIdentical(to:)`, digests), never with `==`, which takes two spellings of `é` for equal. Names and titles are compared with `==` or `Mention.key(_:)`
- **Reading org:** never match blocks, drawers, header lines, tags, or links with a pattern of your own. `OrgBlocks`, `FileDrawer`, `HeadingDrawers`, `SourceLines`, `NoteKeywordLines`, `NoteKeywords`, `NoteFileTags`, and `OrgLinks` are the only readers. Dates in files are Gregorian (`OrgTimestamp.calendar(in:)`)
- **Privacy:** whatever leaves Internote starts with `NotesLibrary.current(_:)` and respects the note's sharing, read from its source and never from the index. Never loosen what `LinkReader` lets a model read. No message, error, or log has a note, a question, an answer, a link, or a key in it
- **Queries:** a read of the index that fails is never an empty result, so no `try?` with an empty fallback. Never write values into SQL; bind them
- **Text views:** never touch TextKit 1 APIs (`NSTextView.layoutManager`, `NSTextContainer.layoutManager`); one access switches the view to TextKit 1 for good. With every keystroke, neither build `PresentationSnapshot.content` nor search all lines
- **Interface:** AppKit in code. Colors come from the `PaperTone`, and there is no dark mode. A grid never gets the vertical hugging priority `.required`; use `SettingsLayout.gridHugging`
- **Concurrency:** `NotesLibrary` is `@MainActor` and the one owner of the `LiveWorkspace`; disk access runs off the main actor through `NoteFiles`; `NoteIndexStore` is an actor
- **System access** (files, FSEvents, `UserDefaults`, `NSWorkspace`, keychain, HTTP) sits behind thin adapters that conform to protocols and are injected through initializers
- **Strings:** write every user-facing one with `String(localized:)`, then build and run `Scripts/sync-strings.sh`. `./build.sh --test` fails while the String Catalog is out of date
- **Manual:** a change that users notice also changes its page in `Docs/Manual/`, and its shortcut the page `shortcuts.org`, which a test compares with the menus. Write plain, short sentences in English, one source line for each paragraph, names of menus and buttons in bold as they are in the app, and check every statement against the code. Examples go into `#+BEGIN_SRC org`, since Intertext reads the text of other blocks as org
- **AI providers:** read their current documentation before changing models, efforts, or requests; never go by memory. Never test with the user's keys: a question costs money

### Build and Release

- `./build.sh` builds Debug, `./build.sh --test` is the gate before every commit, and `./build.sh --release` archives and signs. Put build logic into `build.sh`, not into the workflows, and call `xcodebuild` through `xcodebuild_common`
- Change targets, schemes, packages, and build settings in `project.yml` only, never in Xcode or in `Internote.xcodeproj`, which XcodeGen generates and which stays out of Git. Run `xcodegen generate` after every change to `project.yml`, to `VERSION`, or to the source file layout; `build.sh` does it before every `xcodebuild` call. All build output goes to `.build/`
- Intertext is a package dependency on branch `develop`, and the commit isn't pinned in Git. To pick up a newer one, delete `.build/SourcePackages` and the project's `Package.resolved`, then resolve again. Push Intertext before Internote. It must compile under Xcode's build system, not only with `swift build`
- Every push to `develop` publishes a prerelease and every merge into `main` a release, which installed copies are offered. Each merge into `main` needs a new `VERSION`. If a release run fails after publishing, rerun only the failed jobs, or bump `VERSION`
- Never rename `build.yml`: its run number is the build number that Sparkle compares. Never replace `SUPublicEDKey`: every installed copy trusts only that key
- Never edit the PNGs of the app icon by hand; change and rerun `Scripts/make-icon.swift`

### Security & Safety

- Never include API keys, tokens, or credentials in code
- Always require explicit human confirmation before commits
- Maintain conventional commit message standards
- Keep change history transparent through commit messages
- Never log note contents, titles, or search terms
- The provisioning profile "Internote macOS" (UUID `9d8ac1e6-9a07-447f-acb7-8687bc5e3ca5`, App ID `8J2G689FCZ.com.panjas.internote`, allows keychain group `8J2G689FCZ.*`, expires 2044-12-15) is never committed; `.gitignore` excludes `*.provisionprofile`. Locally it is installed in `~/Library/Developer/Xcode/UserData/Provisioning Profiles/` as `9d8ac1e6-9a07-447f-acb7-8687bc5e3ca5.provisionprofile`. CI installs it from a secret
- Recovery records live in `~/Library/Application Support/com.panjas.internote/Recovery/` and are deleted after a save

### Testing

**Quality gate: 100% line coverage of the app target**, enforced as in Interdict's `scripts/coverage-gate.sh`. An app phase is not done below it.

- Unit tests: Swift Testing in a unit-test bundle hosted by the app. `Store/`, `Model/`, `Library/`, and the theme and attribute mapping are tested with temporary folders and databases
- Integration tests: each phase's acceptance checks are run by hand on the signed Debug build, and the results are noted in `UPDATES.md`
- Test coverage requirements: 100% line coverage of the app target. Intertext phases use Intertext's own definition of done (100% coverage there too)
- Testing framework: Swift Testing. Load the `swift-testing-pro` skill before writing tests
- Test doubles live in `InternoteTests/TestDoubles/`; `TestEnvironment` builds an `AppEnvironment` from them and a `TemporaryFolder` for real bookmark and file tests. Production code has no test-only branches apart from the test-host check in `main.swift`
- Library tests use real temporary folders and real FSEvents with `LibraryConfiguration.testing(...)` (50 ms latency, 20 ms record interval, 60 s autosave unless a test shortens it) and poll with `waitUntil`. Tests that start a library shut it down at the end
- A test that waits while a list of names is open uses `MentionPicker.waitForNames()`: tests run at the same time in one app, and the window of another one can become key during the wait, which closes the list
- Tests also run on CI runners with a small screen that isn't Retina, a slower processor, and a newer macOS: put windows inside `NSScreen.testFrame`, draw into bitmaps of a scale of their own, and measure the fastest of several runs against a limit with room for a slow runner (one took 1.6 s for a table whose limit was 1.5 s, and stopped a release). System settings differ too, such as the sidebar size; to try one, set it with `defaults write com.panjas.internote.testhost …`, which only the test host sees, and delete it afterwards
- Tests open a popup as the app does, with `toggleQuery()` or `toggleAIQuery()`, which show the main window first: macOS 26 doesn't attach one to a window that was never shown, though macOS 15 does
- Tests never send mouse events to text views: `NSTextView.mouseDown` runs a tracking loop that waits for a mouse-up and spins forever in the test host. Key events are fine: `EditorKeyEventTests` sends real `keyDown` events to the editor in a window
- A window created in code releases itself when closed (`isReleasedWhenClosed` defaults to `true`), and closing it in a test over-releases it and crashes the test host. Tests set `isReleasedWhenClosed = false` and only order windows out
- Never mix `xcodebuild` runs with different build settings on `.build/TestProducts`: a quick compile without `CODE_SIGN_STYLE=Manual` rebuilt the app but not the test bundle, which then read a changed struct with its old layout and crashed in `AppDelegate.init`. Build tests only through `./build.sh --test` (or the same settings); after a mixed run, delete `.build/Intermediates/Internote.build` and `.build/TestProducts`
- `xcresulttool merge` mixes up functions with the same printed name, such as two `add(_:)`, so never measure coverage in a merged result bundle. After a build that failed half way, delete the same two folders as after a mixed run
- Each crash of the test host shows macOS's "quit unexpectedly" dialog to the user, and `xcodebuild` restarts the host after a crash, so a crashing test produces a stream of dialogs: stop the run (the test host and `xcodebuild`) as soon as one crash shows up. Agents run the gate with a loop beside it that watches `~/Library/Logs/DiagnosticReports` for a new `Internote-*.ips` and stops the run, never unwatched
- The test host is the app itself with a bundle ID of its own, `com.panjas.internote.testhost` (decided 2026-12-24; `INTERNOTE_BUNDLE_ID` in `project.yml`, set by `./build.sh --test`), so what the shortcut recorder and AppKit store never reaches the app's `UserDefaults`. Running the tests from Xcode uses the app's own ID, so don't. Tests still never write to `UserDefaults.standard`; they use `KeyValueStoreDouble` or `TemporaryUserDefaults`
- The one test-only branch in production code (decided 2026-12-20): `main.swift` makes no app delegate when `XCTestConfigurationFilePath` is set, so the test host never resolves the notes folder bookmark, scans the real notes, writes the real index, or settles real recovery records. `AppDelegateTests.testHostRunsWithoutTheAppDelegate` guards it. Add no other test-only branches
- Commands: `./build.sh` builds Debug; `./build.sh --test` runs `swift format lint --strict`, then the tests with warnings as errors, the String Catalog check, and the coverage gate

### Documentation

- Code comments: `///` doc comments on types and members whose purpose is not obvious from the name. Comment the reason behind non-obvious code, not what it does
- API documentation: no public API. Doc comments in the source are enough
- Plan: update `Docs/Internote — implementation plan.md` when a requirement changes, and log the change in `UPDATES.md`
- README updates: `README.md` is for people who use or build the app. Update it when a feature, a shortcut, a requirement, or an install or build step in it changes
- Changelog: maintained in `UPDATES.md` (see the `recent-updates` skill)
<!-- {/fragment} -->

<!-- {languages} -->

<!-- {fragment swift-skills-hint.md} -->
## Swift Coding Standards

Load the `swift-coding-conventions` skill before writing, reviewing, or refactoring Swift code.
Load the `swift-build-commands` skill when building or running the project.
<!-- {/fragment} -->

<!-- {integration} -->

<!-- {fragment github-workflow-summary.md} -->
## GitHub Workflow

Load the `github-workflow` skill before any GitHub interaction or when setting
up or reviewing GitHub Actions builds and releases. Use the GitHub CLI (`gh`)
exclusively for GitHub operations, including `gh api` when needed. Use Git
for local repository work. Derive checks, build steps and release files
from each project's own requirements.
<!-- {/fragment} -->

<!-- {fragment git-workflow-summary.md} -->
## Commit Protocol

- **NEVER commit automatically** — always wait for explicit user confirmation
- Stage changes, write a conventional commits message (max 50-char subject, 72-char body lines), then commit
- Load the `git-workflow` skill for the full message format, character limits, and examples before committing
- Never add co-authorship trailers or any attribution naming an AI coding agent to commit messages
<!-- {/fragment} -->

<!-- {fragment recent-updates-summary.md} -->
## Recent Updates & Decisions

Project decisions and notable changes are logged in `UPDATES.md`, below its changelog marker. The log is append-only: add new entries at the top, never edit or delete existing ones, and keep the "Last updated" timestamp in `AGENTS.md` in sync. Load the `recent-updates` skill for the entry format and full rules.
<!-- {/fragment} -->

<!-- {fragment semantic-versioning-summary.md} -->
## Semantic Versioning

Automatically bump the project version after every code change and include it in the same commit. Load the `semantic-versioning` skill for the full PATCH/MINOR/MAJOR decision rules.
<!-- {/fragment} -->
