# Project Instructions for AI Coding Agents

**Last updated:** 2026-12-20

<!-- {preamble} -->

# ⚠️ Before You Start

Run `/init-session` at the beginning of each new session, OR read this entire file before proceeding.

**DO NOT** make code changes or commits until you have done one of the above.

<!-- {mission} -->

## Mission Statement

Internote is a native macOS note-taking app that stores every note as a plain org file. It is the first frontend for [Intertext](https://github.com/heikopanjas/intertext) (`../intertext`), the headless document engine, and uses the typography of [Interdict](https://github.com/heikopanjas/interdict) (`../interdict`). It replaces the earlier "Zack" quick-capture idea.

Key features of v1:

- Capture window: a floating panel opened by a global hotkey from any app, so a note is saved in seconds
- Main window: lists earlier notes, filtered by context, tag, or search, with an editor for the selected note
- Full-text search through SQLite FTS5
- Organization by one context (project, `#+CATEGORY:`) per note plus any number of tags (`#+FILETAGS:` and heading tags)
- Simple TODO lists, such as grocery lists, as org checkboxes that can be ticked in the app

Out of scope for v1: org-agenda features (scheduling, deadlines, recurring tasks), sync, iOS, Markdown notes, attachments, and Sparkle updates.

The org files are the only source of truth. Everything else, the SQLite index included, can be rebuilt from them, so a note edited in Emacs is never second-class.

The full plan, with the note file format, the Intertext changes (Part A, phases L, M, N), the app phases (B1 to B6), the SQLite schema, the theme rules, and the definition of done, lives in `Docs/Internote — implementation plan.md`. Read it before implementing a feature.

## Technology Stack

- **Language:** Swift 6 with strict concurrency checking
- **Platform:** macOS 15 or later, Apple Silicon (arm64) only
- **UI Framework:** AppKit only (`main.swift`, an AppKit `AppDelegate`, a code-built `MainMenu`, no storyboards, no SwiftUI)
- **Text System:** TextKit 2 (`NSTextView` on `NSTextLayoutManager` and `NSTextContentStorage`) rendering Intertext's `PresentationSnapshot`
- **Document Engine:** Intertext, product `Intertext`, used through `LiveWorkspace` (`IntertextHost`). Branch `develop` until Intertext tags a release
- **Storage:** one `.org` file per note in a user-chosen notes folder; a derived SQLite index (system `libsqlite3.tbd`, FTS5) behind a small Swift wrapper, no GRDB
- **Dependencies:** [KeyboardShortcuts](https://github.com/sindresorhus/KeyboardShortcuts) exact 3.1.0 for the global capture hotkey and its recorder, as in Interdict
- **Project Generation:** XcodeGen, with `project.yml` as the source of truth, set up like Interdict's
- **Build Tools:** Xcode, `xcodebuild`, and `build.sh`
- **Package Manager:** Swift Package Manager, declared through XcodeGen
- **Testing Framework:** Swift Testing, in a unit-test bundle hosted by the app
- **Formatting:** swift-format (`.swift-format`, 187-column lines, 4-space indent) and `.editorconfig`
- **Version Control:** Git. All work happens on `develop` (created 2026-12-20) and lands there, never on `main`
- **Version Manifest:** `VERSION` file in the repository root, starting at 0.1.0, written into `.build/Version.xcconfig` by a `preGenCommand`. MINOR bump per app phase until 1.0
- **Bundle Identifier:** `com.panjas.internote`
- **Development Team:** `8J2G689FCZ`, as in Interdict
- **Signing:** no sandbox; hardened runtime. Every build, Debug included, signs manually with the Developer ID Application certificate and the Developer ID provisioning profile "Internote macOS", as in Interdict
- **UI Language:** English, localizable through a String Catalog
- **License:** MIT (see `LICENSE`). Copyright notices name the holder without a year, so they never need updating

## Session Protocol

When starting a new session, read this entire file and confirm you have
understood the project instructions before proceeding. Summarize the project
purpose and key conventions briefly. Do not make changes until you have
confirmed your understanding.

<!-- {principles} -->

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

## Best Practices

### When Updating This Repository

1. **Maintain Consistency**: Keep code style consistent across the codebase
2. **Test First**: Write tests before implementing features when applicable
3. **Document Changes**: Update documentation when changing functionality
4. **Code Review**: The maintainer reviews and approves every commit. Build and test the project (`./build.sh --test`) before asking for a review
5. **Date Changes**: Update the "Last updated" timestamp in this file when making changes
6. **Log Updates**: Add entries to the "Recent Updates & Decisions" log in `UPDATES.md`

### Development Guidelines

- Implement from `Docs/Internote — implementation plan.md`, phase by phase, using its definition of done. Where the plan says nothing, Interdict's `AGENTS.md` decides
- Before starting, read Intertext's `AGENTS.md`, `README.md`, and `Docs/intertext_software_design.md`, then Interdict's `AGENTS.md`, `project.yml`, `build.sh`, and `Interdict/Text/`. Before the editor phase (B6), read Intertext's `Docs/editor_foundation_handoff.md`
- Part A (Intertext phases L, M, N) happens in the Intertext repository under its own `AGENTS.md`, definition of done, and versioning. Intertext stays headless and Foundation-only, and nothing in it mentions Internote. App phases B3 and B5 need L and M, B6 needs N; B1 and B2 can run in parallel with Part A
- The org files are the only source of truth. Every write lands in an org file. The SQLite index is filled from Intertext's parsed documents and can be deleted at any time; on a `PRAGMA user_version` mismatch it is deleted and rebuilt
- Internote is the Intertext host: it owns disk I/O, FSEvents, rendering, and SQLite. Intertext never touches the disk
- Never write a file the user did not edit in the app. `idInsertionChanges()` runs only when a file is opened for editing. Opening and closing a note without edits leaves it byte for byte unchanged
- A title change never renames a file. New files are named `YYYYMMDDTHHMMSS-<slug>.org` from the local capture time, as the plan's "Note file format" describes
- The notes folder is flat (no subfolders created) but files in subfolders are indexed. Notes are never copied or moved between folders
- Build with XcodeGen. Change targets, schemes, packages, and build settings in `project.yml` only, never in Xcode or in `Internote.xcodeproj`, which is generated output and stays out of Git. Run `xcodegen generate` after every change to `project.yml`, to `VERSION`, or to the source file layout. `build.sh` (and later the CI workflows) regenerates the project before every `xcodebuild` call
- All build output goes to `.build/`, as in Interdict
- Intertext is a package dependency on branch `develop`. `Internote.xcodeproj` and its `Package.resolved` are generated and ignored, so the commit is not pinned in Git; to pick up a newer Intertext commit, delete `.build/SourcePackages` and the project's `Package.resolved`, then resolve again. Intertext must compile under Xcode's build system, not only `swift build` (fixed in Intertext 0.16.1)
- No CI workflow yet: it is postponed until there is something to present. Until then `./build.sh --test` is the only gate
- `.gitignore` excludes `.build/`, the generated `Internote.xcodeproj/`, `.DS_Store`, `.claude/settings.local.json`, and `*.provisionprofile`
- Source folders live under `Internote/` (tests under `InternoteTests/`, mirroring it): `App/`, `Library/`, `Store/`, `Model/`, `Interface/Main/`, `Interface/Capture/`, `Interface/Settings/`, `Editor/`, `Text/`, `Services/`, as listed in the plan, plus `Interface/Welcome/` for the first-start window, `System/` for the thin protocol adapters over system APIs (as in Interdict), and `Resources/` for the String Catalog
- First start: `AppDelegate` resolves the notes folder (`NotesFolder.resolve()`) before opening any window. `.notChosen` and `.missing` show only `WelcomeWindowController`, which cannot be closed and offers Choose Notes Folder… and Quit; `.missing` explains that the folder can no longer be found. Until a folder is chosen, `AppDelegate.validateMenuItem` disables every menu item it targets (New Note, Find…, Notes, Settings…), and a Dock click brings the welcome window back
- The notes folder is stored as `URL.bookmarkData()` in `Preferences.notesFolderBookmark`. `NotesFolder` refreshes stale data (a renamed or moved folder) on resolve. The folder is chosen through `FolderChooser`, an `NSOpenPanel` sheet with folder creation enabled, behind the `FolderPanel` protocol
- The app keeps running when its last window closes, so the capture shortcut keeps working. A Dock click or Window › Notes (⌘0) brings back the main window
- There is no About tab: About Internote opens the standard About panel through the responder chain
- Main window (B5, `Interface/Main/`): an `NSSplitViewController` with the source-list sidebar (`SidebarViewController`: Library with All Notes, Inbox, Open TODOs; Contexts and Tags when there are any; each with its count), the note list (`NoteListViewController`), and the note pane (`NotePlaceholderViewController`, showing the selected title until B6's editor replaces it). The toolbar has a New Note button, which opens the capture panel in the selected context, and an `NSSearchToolbarItem` that searches within the sidebar selection; Find… (⌘F) focuses it
- The window reads only the SQLite index. `NoteIndexer.onChange` schedules a reload that coalesces every change within 100 ms, since a folder scan reports one change per note. Open TODOs without search lists the open items themselves, grouped under their notes, each with a checkbox (mixed for partial); with search it lists the matching notes that have open items
- A note row shows the title in the reading font, the excerpt (search matches in bold, from the snippet markers), and a details line: context, `#tags`, checklist progress `done/total`, and the date relative to `AppEnvironment.now`
- Ticking an open item calls `NotesLibrary.toggleTodo(in:at:)`: it reindexes unsaved edits first, ticks a checkbox with Intertext's `toggleCheckbox` or flips a `TODO`/`DONE` heading keyword, and turns the edit into a change set. An open note applies the transaction (one undoable change) and saves at once; a closed note gets `NoteFiles.apply`, which writes only while the file is at the version the index read and otherwise reports the file's current state (`LibraryError.noteChanged`). The written file is reported, so the index and the list follow. Offsets come from the index, which describes the saved text
- Delete (Edit › Delete or the Delete keys in the list) moves the selected note to the Trash through `Recycling` (`NSWorkspace.recycle`); the folder watcher then takes it out of the library and the index
- Capture (B4, `Interface/Capture/`): `CapturePanel` is a nonactivating, floating `NSPanel` (560 × 320, every space, full screen included) centered on the screen under the pointer, so the app the user was in keeps focus and gets it back. `CaptureController` holds the draft in its fields: a TextKit 2 text view whose first line with text is the title, a context combo box, and a tag token field, both filled from the index each time the panel opens. ⌘↩ saves, ⌘L toggles `- [ ] ` on the caret's line, Escape and the close button hide the panel and keep the draft; a save clears it. The global shortcut (registered once a folder is chosen) and File › New Note open it
- The capture context starts as the Settings default context, else the last saved one (`Preferences.lastCaptureContext`); an explicit context passed to `show(context:)` (B5's New Note button) wins
- New notes: `NoteTemplate` writes the plan's file shape (`#+CATEGORY:`, `#+FILETAGS:`, and the body left out when empty; `:CREATED:` with an English weekday), `NoteFileName` names it, and `NotesLibrary.createNote` writes it with `NoteFiles.create`: a hidden temporary file renamed with `RENAME_EXCL`, so an existing file is never replaced and a clash moves on to `-2`, `-3`, … (at most 100 tries). The new file is reported like a watcher event, so it reaches the index at once
- Tags typed in the capture panel become org tags: characters org tags can't hold turn into `_`, repeats ignoring case are dropped
- `ReadingFont` (`Text/`) is the system serif design (20 pt for capture, 15 pt medium for list titles) until the Typography settings are ported from Interdict
- `NotesLibrary` (`Library/`) is the Intertext host for one folder: one `LiveWorkspace` with the root `notes`. Changing the notes folder shuts the running library down (saving every note) and starts a new one; `AppDelegate.openLibrary(in:)` chains the switches in `libraryTask`. B3 adds deleting the index to that switch
- Start order: start the FSEvents watcher, scan, then reopen notes with recovery journals, then handle the events that arrived meanwhile. Recovering after the scan matters: the scan would otherwise report a recovered note's disk text as a conflict
- Disk access goes through `NoteFiles` (`@concurrent` functions, off the main actor); `NotesLibrary` stays `@MainActor`. `DiskVersion` is `"<mtime ns>-<size>"` from `stat`, taken before reading, so a change during a read is caught by the next event. A report whose version equals the known one is skipped, which also ignores the events of the app's own saves. Files that are not UTF-8 are skipped
- Every URL that enters the library from FSEvents or a directory listing goes through `NoteFiles.normalized(_:)`, which drops the `/private` of `/private/var`, `/tmp`, and `/etc`. `URL.standardizedFileURL`, which Intertext applies everywhere, drops it only for files that exist, so a removed note would no longer match its folder
- FSEvents runs at file level with 0.2 s latency. An event for a folder, or one that asks to rescan, rescans the whole folder; file events read just those files
- A note is opened in the workspace only for editing (`openView(on:)`). Its `:ID:` is inserted right before its first edit, not on opening, so opening and closing a note without edits leaves the file byte for byte unchanged and files the app never edits are never written. Closing a note's last view saves and closes it
- Saving writes atomically, only while the file is still at the version the edits started from; otherwise the disk text is reported and becomes a conflict. Autosave runs 1 s after the last edit, and ⌘S, closing the main window, and quitting save every note; quitting answers `.terminateLater` until the saves finish. A note removed from disk while open keeps its edits; the next save writes the file again
- Saves of one note never overlap: a save waits for the running one, and the running write task removes itself from `runningSaves` before it ends. Awaiting a finished task doesn't suspend, so clearing the entry after the await made a waiting save spin on the main actor
- Recovery journals are written at most once per second while edits continue (a throttle, not a debounce, so continuous typing is journaled too), as JSON in `~/Library/Application Support/com.panjas.internote/Recovery/<SHA-256 of the path>.json`, through `RecoveryStore`'s serial queue so a removal is never overtaken by an older write. A save that leaves the note clean removes its journal. At start, every journal for this folder is replayed with `open(_:text:version:recovering:)` and the note is saved and closed; a journal that no longer fits the file is kept and tried again next time
- The SQLite index (`Store/`) lives at `~/Library/Application Support/com.panjas.internote/index.sqlite` (`LibraryConfiguration.indexFile`), in WAL mode, with the plan's schema and `PRAGMA user_version` 1. `NoteIndexStore`, an actor, owns its own `SQLiteConnection`; a file with another version, or one that can't be read, is deleted and rebuilt empty. Choosing another notes folder starts the index empty; at launch the existing index is kept, unchanged notes are skipped by `disk_version`, and `NoteIndexer.reconcile()` removes rows of notes that left the folder while the app wasn't running
- The full-text row shares its note's rowid, so lists join `notes_fts` without scanning. Search quotes each typed term and adds `*`, ranks with `bm25(notes_fts, 0, 5.0, 1.0, 2.0)`, and marks matches in the snippet with U+0002 and U+0003 (`NoteSummary.matchStart`, `matchEnd`)
- `NoteRecord` is extracted from the workspace's parsed document (`NoteRecord+Document.swift`): title from `#+TITLE:`, the first heading, the first line, or the file name; context from `#+CATEGORY:`; tags from `Metadata.tags` plus heading tags, unique ignoring case; todos from checkbox items and `TODO`/`DONE` headings (offset of the checkbox or keyword); `:CREATED:` as an org timestamp, else the file's creation date. Open counts include partial checkboxes
- `NoteIndexer` (`Store/`) applies library events in order on its own queue; `flush()` waits for them and returns at once after `shutDown()`. The library emits `.indexed` after every successful save and reindexes before `.reloaded`, so the index follows in-app edits too. If the index can't be opened, the app runs without one (`AppDelegate.indexer` is nil)
- `ConflictBannerView` (`Editor/`) offers Keep My Edits and Use the File, which call `NotesLibrary.resolveConflict(in:keepingEdits:)`; B6 places it above the editor. `LibraryEvent` tells listeners about indexed, removed, reloaded, and conflicting notes
- The capture shortcut is `KeyboardShortcuts.Name.capture` (⌃⌥N), recorded in the General pane. Its handler is registered in B4 with the capture panel
- `Preferences.defaultCaptureContext` is stored trimmed; empty means Inbox. The General pane saves it on every keystroke
- Concurrency: `NotesLibrary` is `@MainActor` and the one owner of the `LiveWorkspace`. `DocumentAnalyzer` runs in detached tasks. File reads, writes, and FSEvents callbacks run off the main actor. `NoteIndexStore` is an actor with its own SQLite connection
- Editor input goes through Intertext's edit commands, never directly into `NSTextStorage`. Undo uses Intertext's history; `allowsUndo` is off
- Never touch TextKit 1 APIs (`NSTextView.layoutManager`, `NSTextContainer.layoutManager`); one access switches the view to TextKit 1 for good
- Typography types are copied and adapted from `Interdict/Text/` into `Text/`. A shared package waits until a third app needs them
- Favor protocol-oriented design: system access (file system, FSEvents, `UserDefaults`, `NSWorkspace`) sits behind thin adapters conforming to protocols, injected through initializers, as in Interdict
- Write every user-facing string with `String(localized:)` and keep it in the String Catalog

### Build and Release

- `build.sh` is Interdict's, adapted: Debug by default, `--test` for the ad-hoc signed tests plus lint and the coverage gate (`scripts/coverage-gate.sh`), `--release` to archive and export with Developer ID signing through `exportOptions.plist`, and `--notarize` with the `Panjas-Notarize` keychain profile. It fails with instructions when the "Internote macOS" profile for `8J2G689FCZ.com.panjas.internote` is not installed
- Test builds go to `.build/TestProducts`, so the ad-hoc signed test host never replaces the signed Debug app at `.build/Products/Debug`
- No entitlements file and no `Info.plist` file: Xcode generates the Info.plist from `INFOPLIST_KEY_*` settings in `project.yml`. No app icon yet
- The provisioning profile must contain the Developer ID Application certificate that is in the login keychain (SHA-1 `F055D7EF…`, valid until 2030-08-30), the same one as Interdict's profile

### Security & Safety

- Never include API keys, tokens, or credentials in code
- Always require explicit human confirmation before commits
- Maintain conventional commit message standards
- Keep change history transparent through commit messages
- Never log note contents, titles, or search terms
- The provisioning profile "Internote macOS" (UUID `9d8ac1e6-9a07-447f-acb7-8687bc5e3ca5`, App ID `8J2G689FCZ.com.panjas.internote`, allows keychain group `8J2G689FCZ.*`, expires 2044-12-15) is never committed; `.gitignore` excludes `*.provisionprofile`. Locally it is installed in `~/Library/Developer/Xcode/UserData/Provisioning Profiles/` as `9d8ac1e6-9a07-447f-acb7-8687bc5e3ca5.provisionprofile`. CI will install it from a secret, as in Interdict, once CI exists
- Recovery journals live in `~/Library/Application Support/com.panjas.internote/Recovery/` and are deleted after a save

### Testing

**Quality gate: 100% line coverage of the app target**, enforced as in Interdict's `scripts/coverage-gate.sh`. An app phase is not done below it.

- Unit tests: Swift Testing in a unit-test bundle hosted by the app. `Store/`, `Model/`, `Library/`, and the theme and attribute mapping are tested with temporary folders and databases
- Integration tests: each phase's acceptance checks are run by hand on the signed Debug build, and the results are noted in `UPDATES.md`
- Test coverage requirements: 100% line coverage of the app target. Intertext phases use Intertext's own definition of done (100% coverage there too)
- Testing framework: Swift Testing. Load the `swift-testing-pro` skill before writing tests
- Test doubles live in `InternoteTests/TestDoubles/`; `TestEnvironment` builds an `AppEnvironment` from them and a `TemporaryFolder` for real bookmark and file tests. Production code has no test-only branches apart from the test-host check in `main.swift`
- Library tests use real temporary folders and real FSEvents with `LibraryConfiguration.testing(...)` (50 ms latency, 20 ms journal interval, 60 s autosave unless a test shortens it) and poll with `waitUntil`. Tests that start a library shut it down at the end
- Never mix `xcodebuild` runs with different build settings on `.build/TestProducts`: a quick compile without `CODE_SIGN_STYLE=Manual` rebuilt the app but not the test bundle, which then read a changed struct with its old layout and crashed in `AppDelegate.init`. Build tests only through `./build.sh --test` (or the same settings); after a mixed run, delete `.build/Intermediates/Internote.build` and `.build/TestProducts`
- Each crash of the test host shows macOS's "quit unexpectedly" dialog to the user, and `xcodebuild` restarts the host after a crash, so a crashing test produces a stream of dialogs: stop the run (the test host and `xcodebuild`) as soon as one crash shows up
- The test host is the app itself with the same bundle ID, so it shares the real app's `UserDefaults` domain. Tests never write to `UserDefaults.standard`; they use `KeyValueStoreDouble` or `TemporaryUserDefaults`
- The one test-only branch in production code (decided 2026-12-20): `main.swift` installs no app delegate when `XCTestConfigurationFilePath` is set, so the test host never resolves the notes folder bookmark, scans the real notes, writes the real index, or replays real recovery journals. `AppDelegateTests.testHostRunsWithoutTheAppDelegate` guards it. Add no other test-only branches
- Commands: `./build.sh` builds Debug; `./build.sh --test` runs the tests with warnings as errors, then `swift format lint --strict` and the coverage gate

### Documentation

- Code comments: `///` doc comments on types and members whose purpose is not obvious from the name. Comment the reason behind non-obvious code, not what it does
- API documentation: no public API. Doc comments in the source are enough
- Plan: update `Docs/Internote — implementation plan.md` when a requirement changes, and log the change in `UPDATES.md`
- README updates: no README yet. Add one when the build and setup steps need explaining to someone else
- Changelog: maintained in `UPDATES.md` (see the `recent-updates` skill)

<!-- {languages} -->

## Swift Coding Standards

Load the `swift-coding-conventions` skill before writing, reviewing, or refactoring Swift code.
Load the `swift-build-commands` skill when building or running the project.

<!-- {integration} -->

## Commit Protocol

- **NEVER commit automatically** — always wait for explicit user confirmation
- Stage changes, write a conventional commits message (max 50-char subject, 72-char body lines), then commit
- Load the `git-workflow` skill for the full message format, character limits, and examples before committing
- Never add co-authorship trailers or any attribution naming an AI coding agent to commit messages

## Recent Updates & Decisions

Project decisions and notable changes are logged in `UPDATES.md`, below its changelog marker. The log is append-only: add new entries at the top, never edit or delete existing ones, and keep the "Last updated" timestamp in `AGENTS.md` in sync. Load the `recent-updates` skill for the entry format and full rules.

## Semantic Versioning

Automatically bump the project version after every code change and include it in the same commit. Load the `semantic-versioning` skill for the full PATCH/MINOR/MAJOR decision rules.
