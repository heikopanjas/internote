# Project Instructions for AI Coding Agents

**Last updated:** 2026-12-25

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

The full plan, with the note file format, the Intertext changes (Part A, phases L, M, N), the app phases (B1 to B6), the SQLite schema, the theme rules, and the definition of done, lives in `Docs/Internote — implementation plan.md`. Read it before implementing a feature.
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

- Implement from `Docs/Internote — implementation plan.md`, phase by phase, using its definition of done. Where the plan says nothing, Interdict's `AGENTS.md` decides
- The fixes for the code review of 2026-12-24 follow `Docs/Code review implementation plan.md`, which are all done since 0.12.10. The findings are explained in `Docs/Code review fix plan.md`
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
- Updates (`System/UpdaterControlling`, decided 2026-12-25): `AppEnvironment.live()` makes one `SPUStandardUpdaterController` and keeps its `SPUUpdater`, which the rest of the app sees as `UpdaterControlling`. It starts only when `AppEnvironment.startsUpdater` is true, which `#if DEBUG` makes false, so Debug builds and the test host never check. Check for Updates… is in the app menu, enabled by `canCheckForUpdates` also before a notes folder is chosen; the two checkboxes for automatic checks and downloads are in the General pane and read and write Sparkle's own settings, never copies in `Preferences`. There is no reminder by notification as in Interdict, since Internote always has a Dock icon. Sparkle quits the app like the user does, so unsaved notes are saved or asked about first
- `.gitignore` excludes `.build/`, the generated `Internote.xcodeproj/`, `.DS_Store`, `.claude/settings.local.json`, and `*.provisionprofile`
- Source folders live under `Internote/` (tests under `InternoteTests/`, mirroring it): `App/`, `Library/`, `Store/`, `Model/`, `Interface/Main/`, `Interface/Capture/`, `Interface/Settings/`, `Editor/`, `Text/`, `Services/`, as listed in the plan, plus `Interface/Welcome/` for the first-start window, `Interface/Header/` for the title above a note's text, `Interface/Mentions/` for the context and tag picker, `System/` for the thin protocol adapters over system APIs (as in Interdict), and `Resources/` for the String Catalog and the asset catalog
- First start: `AppDelegate` resolves the notes folder (`NotesFolder.resolve()`) before opening any window. `.notChosen` and `.missing` show only `WelcomeWindowController`, which cannot be closed and offers Choose Notes Folder… and Quit; `.missing` explains that the folder can no longer be found. Until a folder is chosen, `AppDelegate.validateMenuItem` disables every menu item it targets (New Note, Find…, Notes, Settings…), and a Dock click brings the welcome window back
- The notes folder is stored as `URL.bookmarkData()` in `Preferences.notesFolderBookmark`. `NotesFolder` refreshes stale data (a renamed or moved folder) on resolve. The folder is chosen through `FolderChooser`, an `NSOpenPanel` sheet with folder creation enabled, behind the `FolderPanel` protocol
- The app keeps running when its last window closes, so the capture shortcut keeps working. A Dock click or Window › Notes (⌘0) brings back the main window
- There is no About tab: About Internote opens the standard About panel through the responder chain
- Main window (B5, `Interface/Main/`, two columns since 2026-12-20): the app's own title bar (`TitleBarView`) above an `NSSplitViewController` with the source-list sidebar and the open notes in tabs (`NoteTabsController`). There is no toolbar: a toolbar is fixed at 38 points and dims its content in inactive windows, so it can't match Rex. The window has `.fullSizeContentView`, a transparent title bar, and a hidden title; only the window buttons are the system's, moved to Rex's places by `MainWindowController.placeWindowButtons()` after every resize, key change, and full-screen exit. The sidebar has a search field above its tree (on the sidebar material) that narrows every entry's notes as the user types, with prefix matching; Find… (⌘F) shows the sidebar and focuses it. View › Show Sidebar (⌘B, titled Hide Sidebar while it shows, `MainWindowController.showOrHideSidebar(_:)`) opens and closes the sidebar like the title bar button; ⌃B stays the text system's Emacs-style back one character. The title bar's buttons refuse the focus (`refusesFirstResponder`), or keyboard navigation would put its ring on them; a sidebar that closes with the focus in it gives it to the note, and without tabs the focus starts in the sidebar's list. New Note is in the File menu (⌘N)
- The title bar matches Rex to the pixel, measured from a Rex screenshot at 2x (all values in points, colors sRGB, light mode): bar 38.5 high in #F8F8F8 with a 0.5 hairline #E7E7E7; window buttons centered 19.75 from the top and left, 20 apart; Rex's `rectangle.stack` symbol (14, regular, #575757) centered 101 from the left, showing and hiding the sidebar; the tab track a 32-high capsule in #EEEEEE starting 126 from the left and 4 from the top, padded 1.5; tabs 240.75 wide without gaps and 29 high; the active one a white capsule with a 0.5 edge #E2E2E2 and a shadow (radius 1.5, 0.5 down, 7 %); inactive tabs flat, filled with the track color under the pointer; a 19 by 17 badge 9 from the tab's left edge drawn like Rex's program icons (rim #DADADA to #D0D0D0, highlight #F7F7F7, 1-point inner edge #D9D9D9 to #C9C9C9, body #E8E8E8 to #DBDBDB, raised base); the title 8 after the badge, 13-point regular, black when active and #575757 (black at 63.5 %) otherwise, a point above the tab's center, fading out over 28 points where it doesn't fit; close buttons only under the pointer. Dragging the bar moves the window; a double-click follows `AppleActionOnDoubleClick`. Off-screen renders write sRGB values into PNGs tagged with the display profile, so compare their raw pixels with a screenshot converted to sRGB
- The sidebar (`SidebarViewController`, `SidebarNode`) is a tree: Library (All Notes, Inbox, Open TODOs), then Contexts and Tags when there are any, each entry with its count and its notes behind a disclosure triangle. Open TODOs holds the notes with open items, each with its open items as checkboxes (mixed for partial); while searching it holds the matching notes that have open items. Rows look like Mail's mailboxes: an outline symbol in the accent color, the title, and the count in a gray pill at the trailing edge, hidden at zero (`SidebarEntryView`, `SidebarBadgeView`); section headings are small, bold, and gray (`SidebarSectionView`). Every row title uses `SidebarViewController.rowFont`, 11, 13, or 15 points from the sidebar size in System Settings (`effectiveRowSizeStyle`): the outline view adjusts some cells' fonts itself but not reliably all. Open items (`SidebarTodoView`) are a checkbox without a title followed by a label like any other row, so they get the same font and the sidebar's text color. Selecting a note or an item opens the note. Reloads build new nodes, so open entries (`expandedKeys`) and the selection are kept by key; a selected note that is gone everywhere, outside a search, closes the editor. The Delete keys and Edit › Delete move the selected note to the Trash. The window reads only the SQLite index: `MainWindowController.reload()` asks for the counts and every entry's notes in one call (`NoteIndexStore.sidebar(matching:)`, a `SidebarContent`), and shows them only when no newer reload started and the index and the search text are still the same, and `NoteIndexer.onChange` schedules a reload that coalesces every change within 100 ms, since a folder scan reports one change per note
- Ticking an open item calls `NotesLibrary.toggleTodo(in:at:)`: it reindexes unsaved edits first, ticks a checkbox with Intertext's `toggleCheckbox` or flips a `TODO`/`DONE` heading keyword, and turns the edit into a change set. The first tick or Trash edit of a note without an ID brings its `:ID:`, like any first edit. An open note applies the transaction (one undoable change) and saves at once; a closed note is read, edited, and written like a save, only while the file is at the version the index read; otherwise the file's current state is reported (`LibraryError.noteChanged`). The written file is reported, so the index and the sidebar follow. Offsets come from the index, which describes the saved text, so a row's `OpenTodo` carries the version of the file its offset belongs to. The library follows the offset through its own latest changes of the file (`NoteVersionStep`, 16 per note) and the unsaved edits, and refuses the tick (`noteChanged`, and the sidebar reloads) when another app changed the file or the item itself was edited. A click in the editor passes no version: its offset is in the current text
- Delete (Edit › Delete or the Delete keys in the list, decided 2026-12-24) puts the selected note into the special context `@Trash` (`Model/NoteTrash`): `NotesLibrary.setTrashed(_:in:)` adds the file tag `@Trash`. `NoteFilter.condition` keeps these notes out of every entry, count, and search but the Trash's, which comes last in Contexts; the picker doesn't offer it. Put Back in the context menu removes the file tag. Only the file tag deletes a note (`NoteRecord.isTrashed`, the column `is_trashed`): a `#+CATEGORY: Trash` or a heading tag `@Trash` doesn't, and that name is not listed as a context (decided 2026-12-24). Delete in the Trash moves the file to the system's Trash through `NotesLibrary.recycle(_:with:)` and `Recycling` (`NSWorkspace.recycle`), only when the file itself still has the tag and no unsaved edits, whatever the row says. When a sidebar action fails, the sidebar reloads, and `LibraryError.reason` says whether the user is told
- Close an open note before its file goes away on purpose, then report it with `NotesLibrary.handle(_:)`: Intertext answers `.removedWhileOpen` for an open document, which sends no event, so the sidebar stays as it was, and counts it as unsaved, so closing it writes the file again. A file removed by another app while its note is open still behaves that way, which keeps the text safe. A tab that becomes active takes the focus for its text, where the next Delete key would delete text, so `MainWindowController.keepingSidebarFocus` keeps the focus in a focused sidebar when a note is selected there or deleted; ⌘-click, a double-click, and Open in New Tab give it to the text
- Capture (B4, `Interface/Capture/`): `CapturePanel` is a nonactivating, floating `NSPanel` (1120 × 640, less on a smaller screen, every space, full screen included) centered on the screen under the pointer, so the app the user was in keeps focus and gets it back. `CaptureController` holds the draft: the title and a TextKit 2 text view, with contexts and tags typed in them as in the editor; a new draft starts in its title; the controller keeps them beside the text until the save writes them as file tags. The draft is styled by the editor's `NoteStyler` with the Typography settings, or, after ⌘., by `SourceSettings`; only the look changes, since a draft has no header until it is saved, and a save goes back to the normal view. `CapturePanel` handles ⌘. itself and implements `toggleSource(_:)`, or the menu item would reach the main window's note. ⌘↩ saves, ⌘L toggles `- [ ] ` on the caret's line, Escape and the close button hide the panel and keep the draft; a save clears it. While a save runs the draft can't be edited, so the save clears exactly what it wrote; a draft that changed anyway stays, and a panel opened again meanwhile stays open for the next note. The global shortcut (registered once a folder is chosen) and File › New Note open it
- Contexts and tags (decided 2026-12-24): the source holds them only in ways org knows. Both are file tags, a context with a leading `@`: `#+FILETAGS: :@Recipes:@Home:german:`. Not `#+CATEGORY:`: org allows one per file, and a note can have several contexts. `@name` and `#name` are only the way to type them: a finished name leaves the text and joins the file tags. The same words anywhere else, in the title too, are ordinary text and never count. An existing `#+CATEGORY:` (as a context) and heading tags still count, but the app doesn't write them. `NoteFileTags` (`Model/`) is the only code that reads and changes the lines; it reads the source, since the presentation's metadata has no file tags. `NoteKeywordLines` gives a new line the note's own line ending and never touches the one of a changed line
- Names hold letters, digits, and `_`, the characters org allows in tags, with at least one letter; `Mention` turns a `-` into `_`, since Emacs can't search for a tag with a hyphen. Names are compared by `Mention.key(_:)` (`-` as `_`, precomposed and lowercased, umlauts included), never by their spelling; the sidebar and the picker show the capitalized spelling when notes differ. The sidebar, the chips, and the picker's list show `_` as a space (`Mention.displayName(_:)`), only for display
- The picker (`Interface/Mentions/MentionPicker`) works with any text view whose delegate forwards changes, selection changes, and commands to it: the editor outside the source view, and the capture panel. Escape also closes it while the names are still being read, and names that arrive for a closed list are dropped (`loadCount`). It opens only when the sign itself is typed, at the start of the text or after white space or an opening bracket or quote, and not in blocks, keyword, comment, table, and fixed-width lines, inline code, or links, the description included (`Mention.canStart(in:at:)`). It takes its names from `NoteIndexStore.counts()`. A chosen name, or a typed one the caret left (another character, a moved caret, another focus, the source view, a save), is taken out of the text as one edit to undo and handed to `onTake`; Escape leaves the word in the text as ordinary text. `leave()` takes it out after the current AppKit callback, since text can't change in the middle of one; `finish()` does it at once. `textAfter` tells typing at the name from a caret that moved within it. Its panel is a child window that never becomes key. `rows` reloads the table on every change: AppKit may lay out a table once more after its list closed, and a table that still counted the old rows crashed the app
- The title has a place of its own above the text (decided 2026-12-24), the same in the editor and the capture panel: `NoteHeaderView` (`Interface/Header/`) holds `NoteTitleView` and, below it, `MentionBarView`; the source view hides it. The title is a TextKit 2 text view with a `MentionPicker` of its own. Return, Tab, and Down at its end go to the text; Shift-Tab, and Up at the text's start, come back. Pasting several lines puts the first into the title and the rest into the text. In the editor every change goes through `NotesLibrary.setTitle(_:in:)` into the last `#+TITLE:` line (`NoteTitle`), or a new one after the drawer; an emptied title keeps its line. Title and text share one undo manager. A text view posts no change for an undone or redone edit, so the title syncs on `NSUndoManagerDidUndoChange` and `DidRedoChange`, and `show(_:)` does nothing while an undo runs
- A note without a title gets no `#+TITLE:` line at capture, its text stays whole, and its file is named after the first line. Lists and tabs show `NoteRecord.title(of:fileName:)`: the title, else the first heading, the first line, or the file name
- `MentionBarView` below the title lists the note's contexts and tags as chips (`MentionChipView`), in the editor outside the source view and in the capture panel, and is hidden without any. The × takes a name out of the file tags; those from `#+CATEGORY:` and headings have none (`ShownMention.isRemovable`), since they are changed in the source. `NotesLibrary.setMention(_:isOn:in:)` makes the edit in the header, which the editor's text doesn't show, so `NoteEditorController.set(_:isOn:)` registers its own undo. The bar is updated with the styling, not in `textDidChange`: AppKit reports an undone change before the text is styled
- New notes: `NoteTemplate` writes the plan's file shape (the body left out when empty; `:CREATED:` with an English weekday), `NoteFileName` names it, and `NotesLibrary.createNote` writes it with `NoteFiles.create`: a hidden temporary file renamed with `RENAME_EXCL`, so an existing file is never replaced and a clash moves on to `-2`, `-3`, … (at most 100 tries). The new file is reported like a watcher event, so it reaches the index at once
- Typography (`Text/`) is ported from Interdict: `TypographySettings` without the translation weight, with `FigureStyle` instead of `NumberStyle` (Intertext has its own `NumberStyle`). `ReadingFont.themeFamily` names the reserved `System Serif` and `System` for New York and SF Pro. `NotesFontProvider` turns family, size, weight, and figures into fonts, cached by all four, with a missing family falling back to the system font. `NotesTheme.make(from:)` builds the plan's rules; `NotesTypography` maps resolved styles to AppKit attributes; the Typography settings pane previews a sample note's source through the editor's styler. A change restyles the editor and the capture panel, which look the same
- The editor (`Editor/`) shows and edits the note's source itself (decided 2026-12-20, replacing the plan's rendered presentation, whose hidden markup and missing blank lines broke ordinary editing): `NoteTextView` is a plain TextKit 2 text view holding the source from the body on, and AppKit does all editing, so Return, selection, undo, dead keys, input methods, drag and drop, and spelling behave as in any Mac text view. `NoteHeader` finds the header the editor hides: a property drawer on the first line, the `#+KEY: value` lines, and the blank lines after them. A block, a transclusion, and an affiliated keyword such as `#+CAPTION:` (`OrgKeyword.isAffiliated`) are text
- Every change of characters reaches `NoteEditorController` as the text storage's delegate (`textStorage(_:didProcessEditing:range:changeInLength:)`) and goes to `NotesLibrary.replace(_:with:in:)` as the same replacement of the source, so Intertext saves, records, and indexes it. Offsets are converted by UTF-8 length: the text before the edit gives its start, the text after it its end (`SourceMap.utf8Length`). Changes the editor makes to follow the source set `isFollowingSource`, so they aren't sent back. TextKit 2 uses the text storage's observer, not its delegate, so the delegate is free
- Styling (`NoteStyler`) maps Intertext's `PresentationSnapshot` back onto the source through block sources and run origins (`SourceMap` maps one range of UTF-16 locations to UTF-8 offsets at once): each block's lines get its font and paragraph style, runs their own style, and markup around them stays visible in the block's font, dimmed. Text outside any block is dimmed body text. `TODO` is in the accent color, `DONE` dimmed, checked items dimmed. The styler only sets the attributes it owns, so marked text keeps its underline. After an edit, only the edited lines and the blocks the `PresentationUpdate` replaced are restyled. Analysis runs synchronously on the main actor (deviation from the plan's detached tasks): an incremental update takes about a millisecond, so the styling never lags behind the text
- Changes from elsewhere (a reload from Emacs, a resolved conflict, a tick, an `.indexed` event with a newer revision) go through `followSource()`: the part of the text that differs from the new source is replaced as one undoable edit, and the whole note is restyled. An edit that arrives while the source is ahead of the text is taken back by following the source (characters can't change while the text storage processes an edit, so that runs in a task)
- Each open note has its own `UndoManager` (`undoManager(for:)`), so undo never reaches into another note. ⌘Z and ⇧⌘Z go to `NoteTextView.undo(_:)` and `redo(_:)`. Intertext's history still records the replacements but isn't used for undo
- Return in a list item continues the list with the same marker (numbers count up, checkboxes start unticked); in an item with nothing but its marker it ends the list. A `*` at the start of a line is a heading, not a bullet. Shift-Return inserts a plain newline instead of AppKit's U+2028
- Checkboxes `[ ]`, `[X]`, and `[-]` are links to `internote-checkbox:`; the click's location gives the source offset for `NotesLibrary.toggleTodo`. There is no mouse handler of the app's own. Other links open through `AppDelegate.openLink(_:from:)`: `id:` through the index, `file:` relative to the note the link is in, or to the notes folder for the capture panel, with the search part after `::` left out, and anything with a scheme in its default app. A `file:` link to anything but a note of the folder does nothing
- Tabs (`Editor/NoteTabsController`, decided 2026-12-20): each tab has its own `NoteEditorController`, so text, caret, scroll position, undo history, and conflict banner stay per tab. A note is open in at most one tab; opening it again activates that tab. Clicking a note in the sidebar opens it in the active tab; ⌘-click (checked on the mouse-up that sends the outline view's action, as well as the mouse-down), a double-click, and Open in New Tab (context menu) open a new tab. A double-click's first click has already shown the note in the active tab, so a new-tab request for the note the active tab got less than a second ago gives that tab its previous note back (an empty tab keeps the note); a double-click on an entry opens or closes it. A tab is selected in its own `mouseDown`, not with a gesture recognizer: the recognizer saw clicks on the close button first. `NoteTabBarView.show` keeps its tab views, and only events about a tab's own note refresh the tabs, so a click is never lost under a changing title; ⌘T adds an empty tab; ⌘W (Close Tab, sent up the responder chain to `MainWindowController.closeTab(_:)`, with `AppDelegate.closeTab(_:)` closing other windows) closes the active tab and, without tabs, the window; ⇧⌘W closes the window; ⌃⇥ and ⌃⇧⇥ switch tabs. Without tabs the pane shows a placeholder, and the app starts that way unless the last session had tabs: the open notes and the active one, by path in the folder, are kept in `Preferences.openNotes` and `activeNote` (an index up to 0.12, which is still read), written only when they changed, and reopened at launch, skipping notes that are gone; a new notes folder starts without tabs. A note removed from disk closes its tab. For assistive apps the bar is a tab group and each tab a radio button with the tab subrole, its title, its state, a press action, and Close Tab as a custom action; a sidebar checkbox is labeled with its item's text. The active tab's note is revealed in the sidebar where it is listed in an open entry, without opening it again. `MainWindowController.editor` is the active tab's editor
- The main window's frame is saved in `Preferences.mainWindowFrame` (`NSWindow.frameDescriptor`, which leaves the toolbar out) whenever it moves or resizes, and restored at launch. Not with `setFrameAutosaveName`, which would write to `UserDefaults.standard` from tests
- Source view (decided 2026-12-20, instead of showing the title line in the editor): View › Show Source (⌘., `MainWindowController.toggleSource(_:)`, titled Hide Source while it shows) switches the active tab between the note and its whole source, header included, so the title, properties, and keywords are edited there. The source is the same text model with the body starting at 0 (`bodyStart`), plain in the source font; the caret keeps its place in the source, and the undo history starts over. A note opens in the normal view. A note's first edit inserts its `:ID:`, which the source shows right after (`followSource(force:)`). The tab and the sidebar take a changed title when the autosave reindexes the note
- Emphasis (decided 2026-12-20, needs Intertext 0.20.0): the notes theme sets `italic`, `underline`, and `strikethrough` for `.emphasis`, `.underline`, and `.strikethrough`; `NotesTypography` turns them into the family's italic face (`NotesFontProvider` with `italic:`; a family without one leans by `fallbackObliqueness` instead), `.underlineStyle`, and `.strikethroughStyle`. Inline emphasis markers (`/ * _ + = ~` right around a run's text, outward, uncovered by any run) are hidden like Emacs's `org-hide-emphasis-markers`: a 0.01-point font, clear, marked with `NoteStyler.hiddenMarkerAttribute`, whose value is the font to show them in. The editor shows them, dimmed, on the paragraph the selection touches (`NoteStyler.revealMarkers`, shared with the capture panel, on every selection change and after every restyle; it clamps the selection itself, since `NSIntersectionRange` turns a caret at the end of the text into `{0, 0}`), so the caret never steps over invisible characters on the line being edited. Heading stars and list bullets are followed by a space, so they never count as emphasis markers. In Org a marker opens only after whitespace or some punctuation, so `/*b*/` is italic `*b*`, not nested emphasis
- No-break spaces in list markup (`Text/ListMarkup`): on German keyboards `[` and `]` are Option-5 and Option-6, so Option-Space types U+00A0 right after a checkbox, and Org (Emacs too) then sees no checkbox. `NoteTextView.insertText` turns a no-break space typed in list markup (after the bullet, inside or right after the brackets, or after heading stars) into a space, and `CaptureDraft` normalizes the markup of every line; elsewhere no-break spaces stay. Intertext's parser stays as strict as Org
- Source settings (`Text/SourceSettings`, Settings › Source): a monospaced family, a text size (13 points at medium, scaled as for notes), line spacing, paragraph spacing, and character spacing (tracking in ems, as for notes), stored in `Preferences.sourceSettings`. Every line of source is a paragraph of the text view, so the paragraph spacing goes to blank lines (6 points at the medium size times the spacing's factor), and edits in the source restyle their lines. Every Settings pane is 640 points wide (`SettingsLayout.paneWidth`): labels, menus, and preview must fit it, or Auto Layout squeezes the labels. The font menu offers SF Mono (`System Mono`) and every installed family whose regular face is fixed-pitch; the standard family is Triplicate A Code where installed, else SF Mono, also when nothing is stored
- `NoteEditorController.show(_:)` does nothing when asked for the note it shows or is opening, and the sidebar reports no selection while it reloads. Before this, every reload after an autosave or index update reopened the note: the caret jumped to the start, undo history was lost, and dead keys broke. A note that can't be opened leaves the pane empty with the reason, and `requestedURL` is nil, so choosing it again tries again
- The capture panel's text view types U+2028 for Shift-Return; `CaptureDraft` turns U+2028 and U+2029 into newlines, so the separators never reach a note file
- A note's `:ID:` is inserted with its first change. `NotesLibrary.replace` applies the change first, since its range is in the text without the ID, and inserts the ID after it (decided 2026-12-24); `perform` inserts it before, and the session moves the selection. The ID goes into the header, so the body moves down; the editor reads that from the changes. A header without a final newline gets one before the body's first text
- `NotesLibrary` (`Library/`) is the Intertext host for one folder: one `LiveWorkspace` with the root `notes`. Changing the notes folder shuts the running library down (saving every note) and starts a new one; `AppDelegate.openLibrary(in:)` chains the switches in `libraryTask`. The library and its indexer are one value, `OpenLibrary`, and `AppDelegate.show(_:)` changes it (`current`) together with the window's index, folder, and tabs. While the folder changes there is none: the sidebar is empty, sidebar actions and links do nothing, a capture waits for the new library, and quitting waits for the end of the switch. So a row's path never meets another folder's library
- Start order: start the FSEvents watcher, scan, then recover the notes with recovery records, then handle the events that arrived meanwhile. Recovering after the scan matters: the scan would otherwise report a recovered note's disk text as a conflict
- Disk access goes through `NoteFiles` (`@concurrent` functions, off the main actor); `NotesLibrary` stays `@MainActor`. `DiskVersion` is the SHA-256 digest of the file's bytes (decided 2026-12-24, instead of time stamp and size, which another text can share), so the version of a written text is known without looking at the file again. A report whose version equals the known one is skipped, which also ignores the events of the app's own saves. `NoteFiles.read` tells missing files from unreadable ones (`NoteFileState`): only a missing file is reported as removed; a file that isn't UTF-8 or can't be read leaves an open note, its index row, and its recovery record as they are. A scan names the files and folders it couldn't read (`NoteFolderScan`), and the notes in them stay, also when `NoteIndexer.reconcile()` removes rows
- Every URL that enters the library from FSEvents or a directory listing goes through `NoteFiles.normalized(_:)`, which drops the `/private` of `/private/var`, `/tmp`, and `/etc`. `URL.standardizedFileURL`, which Intertext applies everywhere, drops it only for files that exist, so a removed note would no longer match its folder
- FSEvents runs at file level with 0.2 s latency. When the stream can't be created or started (`FileWatcher.isRunning`), `NotesLibrary.catchUp()` tries again and scans the folder whenever the app becomes active. An event for a folder, or one that asks to rescan, rescans the whole folder; file events read just those files
- A note is opened in the workspace only for editing (`openView(on:)`). Its `:ID:` is inserted with its first edit, not on opening, so opening and closing a note without edits leaves the file byte for byte unchanged and files the app never edits are never written. Closing a note's last view saves and closes it
- Saving writes atomically, only while the file is still at the version the edits started from; otherwise the disk text is reported and becomes a conflict. `NoteFiles.replace` exchanges the new file and the old one with `RENAME_SWAP` and then checks what came out: if another app wrote in between, its file goes back. Only on volumes that can't exchange names a check right before the rename leaves a moment unprotected. The note keeps its permissions, creation date, and extended attributes. Autosave runs 1 s after the last edit, and ⌘S, closing the main window, and quitting save every note, after finishing a context or tag that is still being typed (`finishMentions`), which autosave leaves alone; quitting answers `.terminateLater` until the saves finish. A note removed from disk while open keeps its edits, and a save writes the file again, with its subfolder, but never makes the notes folder itself anew, since its volume may just be away. A note that is a symbolic link is written to its target, and what is found there is reported for the note
- Every read and change of a note's file runs in its turn (`NotesLibrary.inTurn(for:_:)`, one queue per note): saves, ticks and Trash edits of closed notes, opening, watcher events, and recovery. So a second tick starts from the first one's result. Work in a turn never waits for another turn of the same note; `saveInTurn` saves in a turn already taken. A scan reads the folder at once and reads the notes again that had a turn meanwhile, also one that began before the scan
- Recovery (decided 2026-12-24): a `RecoveryRecord` holds a note's complete unsaved text and the digest of the file text its edits started from, not Intertext's journal, whose edits fit only that text. It is written at most once per second while edits continue (a throttle, not a debounce), as JSON in `~/Library/Application Support/com.panjas.internote/Recovery/<SHA-256 of the path>.json`, through `RecoveryStore`'s serial queue, so a removal is never overtaken by an older write. A save that leaves the note clean removes it. At start every record for this folder is settled against the file: without a file, or when the file is still the one the edits started from, the text is saved; over any other file it becomes an ordinary conflict, nothing is written, and the note opens in a tab with the conflict banner (`NotesLibrary.conflicts`). Records without a readable text go to `Recovery/Unreadable/`
- The SQLite index (`Store/`) lives at `~/Library/Application Support/com.panjas.internote/index.sqlite` (`LibraryConfiguration.indexFile`), in WAL mode, with the plan's schema and `PRAGMA user_version` 4 (contexts and tags in tables of their own, each with the key it is compared by and the name as written). `NoteIndexStore`, an actor, owns its own `SQLiteConnection`; a file with another version, or one that can't be read, is deleted and rebuilt empty. Choosing another notes folder starts the index empty; at launch the existing index is kept, unchanged notes are skipped by `disk_version`, and `NoteIndexer.reconcile()` removes rows of notes that left the folder while the app wasn't running
- The full-text row shares its note's rowid, so lists join `notes_fts` without scanning. Search quotes each typed term and adds `*`, ranks with `bm25(notes_fts, 0, 5.0, 1.0, 2.0)`, and marks matches in the snippet with U+0002 and U+0003 (`NoteSummary.matchStart`, `matchEnd`)
- `NoteRecord` is extracted from the workspace's parsed document (`NoteRecord+Document.swift`): title from `#+TITLE:`, the first heading, the first line, or the file name; contexts from the file tags with a leading `@` (`Metadata.tags`) and `#+CATEGORY:`; tags from the other file tags and the headings' tags, each unique ignoring case; todos from checkbox items and `TODO`/`DONE` headings (offset of the checkbox or keyword); `:CREATED:` as an org timestamp, else the file's creation date. Open counts include partial checkboxes
- `NoteIndexer` (`Store/`) stores library events in order on its own queue; `flush()` waits for them and returns at once after `shutDown()`. The library emits `.indexed` after every successful save, when another app wrote just the unsaved text, and reindexes before `.reloaded`, also for Use the File, so the index follows in-app edits too. The parsed note and its file's version are taken together when the event arrives, and never from a note with unsaved edits, so a row holds what the file of that version says; `NoteIndexerTests.isUpToDate` compares the running index with a fresh one. A note whose file has no `:ID:` has none in the index: the workspace's provisional one is not stored. A database with a missing or damaged table is rebuilt when it opens, and once while the app runs; a note that couldn't be stored for another reason is tried again with the next event. If the index can't be opened, the app runs without one (`AppDelegate.indexer` is nil)
- `NoteBannerView` (`Editor/`) sits above the editor's text. For a conflict it offers Keep My Edits and Use the File, which call `NotesLibrary.resolveConflict(in:keepingEdits:)`; for a failed save it shows the system's reason and Try Again. The editor sets it from the library's state (`live.conflict(in:)`, `saveFailures`), and the `LibraryEvent`s `.conflict` and `.saveFailed` only say that this state may have changed
- Failed saves (decided 2026-12-24): every save returns a `NoteSaveOutcome`: saved, conflict, or failed with the reason, and whether the unsaved text is on disk as a recovery record (`.kept`) or only in memory (`.atRisk`). Ticks and Trash edits of an open note throw when its save fails, and a note whose save fails keeps its tab or gets one again. Quit and a change of the notes folder first call `saveAll()`; when a note can't be saved, they ask through `AlertPresenting` (`System/`), with Cancel as the default, and Cancel leaves the library and the folder as they were. A conflict that is kept doesn't ask, since it comes back at the next launch. `shutDown()` waits until the recovery folder is up to date. Quitting also waits for a note that is being captured, and a failed capture keeps the app running; once it goes on, nothing can be typed anymore (`NoteTabsController.freeze()`)
- The capture shortcut is `KeyboardShortcuts.Name.capture` (⌃⌥N), recorded in the General pane. Its handler is registered in B4 with the capture panel
- `Preferences.captureHints` (`CaptureHints`: hide, top, bottom; bottom by default), chosen in the General pane, says where the capture panel shows its keyboard shortcuts (`CaptureController.show(hints:)`). A failed save's message has a row of its own under the text, so it shows in every case
- Concurrency: `NotesLibrary` is `@MainActor` and the one owner of the `LiveWorkspace`. `DocumentAnalyzer` runs in detached tasks. File reads, writes, and FSEvents callbacks run off the main actor. `NoteIndexStore` is an actor with its own SQLite connection
- Editor input goes through AppKit into the text view, and each change is passed on to Intertext; undo is AppKit's, with one `UndoManager` per note
- Never touch TextKit 1 APIs (`NSTextView.layoutManager`, `NSTextContainer.layoutManager`); one access switches the view to TextKit 1 for good
- Typography types are copied and adapted from `Interdict/Text/` into `Text/`. A shared package waits until a third app needs them
- Favor protocol-oriented design: system access (file system, FSEvents, `UserDefaults`, `NSWorkspace`) sits behind thin adapters conforming to protocols, injected through initializers, as in Interdict
- Write every user-facing string with `String(localized:)` and keep it in the String Catalog: after adding or changing one, build and run `Scripts/sync-strings.sh`, which fills the catalog from the strings the compiler found. `./build.sh --test` fails while the catalog is out of date

### Build and Release

- `build.sh` is Interdict's, adapted: Debug by default, `--test` for the ad-hoc signed tests plus lint and the coverage gate (`Scripts/coverage-gate.sh`), `--release` to archive and export with Developer ID signing through `exportOptions.plist`, and `--notarize` with the `Panjas-Notarize` keychain profile. `--test` first runs `Scripts/test-scripts.sh`, which checks the exit status of both scripts: an unknown option and a coverage report without usable counts exit with 2. It fails with instructions when the "Internote macOS" profile for `8J2G689FCZ.com.panjas.internote` is not installed
- Test builds go to `.build/TestProducts`, so the ad-hoc signed test host never replaces the signed Debug app at `.build/Products/Debug`
- CI (decided 2026-12-25): `build.yml` runs on pushes and pull requests to `main`, `develop`, and `feature/**`. It calls `quality.yml`, which runs `./build.sh --test`; then, on pushes only, builds the signed app with `./build.sh --release`, and calls `release.yml`, which publishes that zip without building again. Signing secrets are only in the `app` job, so pull requests never see them. Put build logic into `build.sh`, not into the workflows, so it runs the same way on a Mac
- `quality.yml` hands its `Package.resolved` to the `app` job, because Intertext is followed on a branch: the released app has the Intertext commit that was tested, and the release notes name it
- The build number (`CFBundleVersion`, `BUILD_NUMBER` for `build.sh`) is the run number of `build.yml`, which grows across branches. Sparkle compares it, so never rename `build.yml`, which would start it again at 1. Local builds have 1
- Releases (`.github/scripts/release.py`, adapted from the-pool, tested offline by `test_release.py` in `./build.sh --test`): `main` publishes `vX.Y.Z`, notarized; `develop` publishes the prerelease `vX.Y.Z-develop-N` and keeps five; `feature/**` publishes `vX.Y.Z-feature-<slug>-N` and keeps one. On GitHub a release is named `internote-` and its tag. The tags have hyphens where the `github-workflow` skill has dots (the user's choice), so tools that sort versions by SemVer order prereleases as text, 10 before 9; the publisher compares the numbers. Prereleases are signed but not notarized. A version is published once, so every merge into `main` needs a new `VERSION`
- Sparkle feed: on `main`, `Scripts/make-appcast.sh` writes and checks the signed feed with the one current update, whose archive is the release's own zip. The `feed` job deploys it to `https://heikopanjas.github.io/internote/appcast.xml` after the release exists, and only when that release is the latest
- Secrets of the repository: `APPLE_CERTIFICATE_P12_BASE64`, `APPLE_CERTIFICATE_PASSWORD`, `APPLE_SIGNING_IDENTITY`, `APPSTORE_CONNECT_KEY_ID`, `APPSTORE_CONNECT_ISSUER_ID`, and `APPSTORE_CONNECT_KEY_P8_BASE64` (all from `gh-notary-secrets.sh`), `MACOS_PROVISIONING_PROFILE_BASE64` (from `gh-profile-secret.sh`), and `SPARKLE_ED_PRIVATE_KEY`
- No entitlements file. `Internote/Info.plist` holds only the Sparkle keys, which have no build setting; Xcode merges the ones from the `INFOPLIST_KEY_*` settings in `project.yml` into it
- Sparkle's EdDSA key pair is in the login keychain under the account `com.panjas.internote`. Never replace `SUPublicEDKey` without a plan for changing the key: every installed copy trusts only that one. `AppEnvironmentTests` guards the keys
- `build.sh` passes `OBJROOT` and `SYMROOT` for Debug and test builds, since without them the user's Xcode preferences decide where the build goes. An archive must not get `OBJROOT`, or linking the packages fails
- The app icon is Interdict's on another background (decided 2026-12-24): a light blue (#BEDCF2) instead of an eggshell white rounded square with the same black calligraphic capital I in Apple Chancery, placed by the letter's outline. `Scripts/make-icon.swift`, adapted from Interdict's, renders every `AppIcon` size into `Internote/Resources/Assets.xcassets`; change the artwork there and rerun it (usage in its header), never edit the PNGs by hand
- The provisioning profile must contain the Developer ID Application certificate that is in the login keychain (SHA-1 `F055D7EF…`, valid until 2030-08-30), the same one as Interdict's profile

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
- Tests also run on CI runners with a small screen that isn't Retina, a slower processor, and a newer macOS: put windows inside `NSScreen.testFrame`, draw into bitmaps of a scale of their own, and measure the fastest of several runs. System settings differ too, such as the sidebar size; to try one, set it with `defaults write com.panjas.internote.testhost …`, which only the test host sees, and delete it afterwards
- Tests never send mouse events to text views: `NSTextView.mouseDown` runs a tracking loop that waits for a mouse-up and spins forever in the test host. Key events are fine: `EditorKeyEventTests` sends real `keyDown` events to the editor in a window
- A window created in code releases itself when closed (`isReleasedWhenClosed` defaults to `true`), and closing it in a test over-releases it and crashes the test host. Tests set `isReleasedWhenClosed = false` and only order windows out
- Never mix `xcodebuild` runs with different build settings on `.build/TestProducts`: a quick compile without `CODE_SIGN_STYLE=Manual` rebuilt the app but not the test bundle, which then read a changed struct with its old layout and crashed in `AppDelegate.init`. Build tests only through `./build.sh --test` (or the same settings); after a mixed run, delete `.build/Intermediates/Internote.build` and `.build/TestProducts`
- Each crash of the test host shows macOS's "quit unexpectedly" dialog to the user, and `xcodebuild` restarts the host after a crash, so a crashing test produces a stream of dialogs: stop the run (the test host and `xcodebuild`) as soon as one crash shows up. Agents run the gate with a loop beside it that watches `~/Library/Logs/DiagnosticReports` for a new `Internote-*.ips` and stops the run, never unwatched
- The test host is the app itself with a bundle ID of its own, `com.panjas.internote.testhost` (decided 2026-12-24; `INTERNOTE_BUNDLE_ID` in `project.yml`, set by `./build.sh --test`), so what the shortcut recorder and AppKit store never reaches the app's `UserDefaults`. Running the tests from Xcode uses the app's own ID, so don't. Tests still never write to `UserDefaults.standard`; they use `KeyValueStoreDouble` or `TemporaryUserDefaults`
- The one test-only branch in production code (decided 2026-12-20): `main.swift` makes no app delegate when `XCTestConfigurationFilePath` is set, so the test host never resolves the notes folder bookmark, scans the real notes, writes the real index, or settles real recovery records. `AppDelegateTests.testHostRunsWithoutTheAppDelegate` guards it. Add no other test-only branches
- Commands: `./build.sh` builds Debug; `./build.sh --test` runs `swift format lint --strict`, then the tests with warnings as errors, the String Catalog check, and the coverage gate

### Documentation

- Code comments: `///` doc comments on types and members whose purpose is not obvious from the name. Comment the reason behind non-obvious code, not what it does
- API documentation: no public API. Doc comments in the source are enough
- Plan: update `Docs/Internote — implementation plan.md` when a requirement changes, and log the change in `UPDATES.md`
- README updates: no README yet. Add one when the build and setup steps need explaining to someone else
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
