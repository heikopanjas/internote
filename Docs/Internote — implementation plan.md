# Internote — implementation plan

Dec 20, 2026 · @Heiko Panjas

## Overview

Internote is a native macOS note-taking app that stores every note as a plain org file, built as the first frontend for [Intertext](https://github.com/heikopanjas/intertext) and styled with the typography of [Interdict](https://github.com/heikopanjas/interdict). It replaces the earlier “Zack” quick-capture idea.

What v1 does:

- **Capture window:** a floating panel opened by a global hotkey from any app; a note is saved in seconds
- **Main window:** lists earlier notes, filtered by context, tag, or search, with an editor for the selected note
- **Full-text search** through SQLite FTS5
- **Organization** by any number of contexts and tags per note, typed in the text as `@Name` and `#name`, kept as org file tags, and shown above the text
- **Simple TODO lists**, such as grocery lists, as org checkboxes that can be ticked in the app

Out of scope for v1: org-agenda features (scheduling, deadlines, recurring tasks), sync, iOS, Markdown notes, and attachments. Sparkle updates came in with 0.13.0.

The work is split in two parts:

1. **Part A, Intertext changes**, done in the Intertext repository under its own `AGENTS.md`, definition of done, and versioning. Intertext stays headless and Foundation-only.
2. **Part B, the app**, a new repository set up like Interdict.

Part A comes first where it matters: app phases B3 and B5 need Intertext phases L and M, and B6 needs N. Phases B1 and B2 can start in parallel with Part A.

Read first, in this order: Intertext’s `AGENTS.md`, `README.md`, and `Docs/intertext_software_design.md`; then Interdict’s `AGENTS.md`, `project.yml`, `build.sh`, and `Interdict/Text/`.

## Key decisions

The org files are the only source of truth. Everything else, SQLite included, can be rebuilt from them, so a note edited in Emacs is never second-class.

| Decision | Choice | Reason |
| --- | --- | --- |
| Source of truth | One `.org` file per note in a notes folder | Emacs, git, and backups keep working; nothing is locked in a database |
| SQLite | Derived index only: FTS5, contexts, tags, open TODOs | Fast sidebar queries and search; deleting the database file loses nothing |
| Document engine | Intertext, used through `LiveWorkspace` (`IntertextHost`) | Parsing, IDs, links, editing, undo, presentation, conflicts, and recovery already exist and are tested |
| Role of the app | Intertext host: disk I/O, FSEvents, rendering, SQLite | Intertext never touches the disk by design; the host contract says what the app owns |
| UI toolkit | AppKit only, no SwiftUI | Same as Interdict; TextKit 2 needs AppKit anyway |
| Editor | `NSTextView` on TextKit 2 holding the note’s source, styled from Intertext’s `PresentationSnapshot` | Native editing behaves like any Mac text view; Intertext maps every run back to source bytes for styling (changed 2026-12-20, see B6) |
| Global hotkey | `KeyboardShortcuts` 3.1.0 (sindresorhus) | Same package and settings recorder as Interdict |
| SQLite access | System `libsqlite3` through a small Swift wrapper, no GRDB | Minimal dependencies; FTS5 ships with macOS |
| Typography | Interdict’s `TypographySettings`, mapped onto a Intertext `Theme` | One reading experience across both apps |
| Platform | macOS 15+, Apple Silicon only | Same as Interdict; Intertext needs only macOS 14 |
| Sandbox | None; hardened runtime, Developer ID signing | Same as Interdict; free access to the notes folder that Emacs also uses |

*Diagram: The org files stay the source of truth; everything else derives from them (architecture · files, Intertext host, SQLite index, interface)*

Every write lands in an org file. SQLite is filled from Intertext’s parsed documents, so deleting it loses nothing.

## Note file format

Every note is an ordinary org file that Emacs and org-roam read without changes. The app writes this shape at capture and reads any valid org file in the notes folder.

```org
:PROPERTIES:
:ID:       3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10
:CREATED:  [2026-12-20 Sun 15:27]
:END:
#+TITLE: Wochenendeinkauf
#+FILETAGS: :@Haushalt:einkauf:

- [ ] Milch
- [X] Brot
- [ ] Kartoffeln, 2 kg
```

| Concept | Org construct | Rule when absent |
| --- | --- | --- |
| Identity | `:ID:` in the file-level property drawer, a lowercase UUID | The app writes one at capture; for other files, Intertext’s `idInsertionChanges()` adds one when the file is first opened for editing in the app |
| Title | `#+TITLE:` | First heading’s text, else the first line, else the file name |
| Contexts (projects) | `#+FILETAGS:` entries with a leading `@`, any number per note, plus `#+CATEGORY:` when a file has it | Shown under “Inbox” |
| Tags | The other `#+FILETAGS:` entries and the tags of every heading, merged | No tags |
| Created | `:CREATED:` property as an inactive timestamp | File creation date |
| Access for AI models | `:ACCESS:` property: `public`, `protected`, or `private` (since 2026-12-28) | The choice in Settings › AI, `protected` at first |
| Modified | File modification time | Never absent |
| Checklist item | `- [ ]`, `- [X]`, `- [-]` (partial), in any list | Not a TODO |
| Progress counter | `[/]` or `[%]` on a heading or a parent list item | No counter shown |
| TODO heading | `* TODO …` / `* DONE …` | Counts as an open TODO when `TODO` |

Changed on 2026-12-24: contexts and tags are typed in the text as `@Name` and `#name`, outside code, links, and keyword lines; a finished name leaves the text and joins `#+FILETAGS:`, so the source holds only what org knows. New notes no longer get `#+CATEGORY:`, since org allows one per file. Names hold letters, digits, and `_`, with at least one letter; a `-` becomes `_`, since Emacs can’t search for a tag with a hyphen. Names are compared without case, umlauts included. `@` and `#` words that stay in the title or text are ordinary text.

File names: `YYYYMMDDTHHMMSS-<slug>.org`, using the local capture time. The slug is the title folded to ASCII (`ü` → `ue`, `ß` → `ss`), lowercased, with runs of other characters replaced by one `-`, at most 40 characters. A later title change never renames the file, so links and Emacs buffers stay valid.

The notes folder is flat: no subfolders are created, but files in subfolders are indexed too. It is one Intertext `WorkspaceRoot` named `notes`.

## Part A: Intertext changes

Three new phases continue Intertext’s lettering in `Docs/implementation_plan.md` after K. Add them there before you start, each meets Intertext’s existing definition of done (100% coverage, `swift format lint --strict`, DocC comments, `AGENTS.md`, `UPDATES.md` and `README.md` updated), and each is a MINOR bump from 0.16.0, the version that carries the rename. Intertext stays Foundation-only; nothing here mentions the notes app.

| Phase | Delivers | Version | Needed by app phase |
| --- | --- | --- | --- |
| L | Checkboxes, progress counters, toggling | 0.17.0 | B3, B5 |
| M | File tags and public plain text | 0.18.0 | B3 |
| N | Figures, ligatures, alignment, hyphenation in styles | 0.19.0 | B6 |

### Phase L: Checkboxes and progress counters

Today `ListItem` holds only `blocks`, `id`, and `span`, so `- [ ] Milch` reaches the document as paragraph text `[ ] Milch`.

- [ ] `IntertextCore`: add `public enum CheckboxState: Sendable, Equatable { case unchecked, checked, partial }`
- [ ] `IntertextCore`: add `checkbox: CheckboxState?` and `checkboxSpan: SourceSpan?` (the three bytes `[ ]`) to `ListItem`
- [ ] `IntertextCore`: add `public struct ProgressCookie` with `kind` (`.fraction`, `.percent`) and `span`, and a `progress: ProgressCookie?` field on `Heading` and `ListItem`. Like `todoKeyword` and `tags`, the cookie is kept out of the title inlines
- [ ] `IntertextOrg`: parse `[ ]`, `[X]`, `[x]`, `[-]` right after a list marker and its spaces, into `OrgListItem`; parse `[/]`, `[n/m]`, `[%]`, `[n%]` in headings and list item first lines
- [ ] `IntertextMarkdown`: parse GitHub task lists, `- [ ]` and `- [x]`, into the same model (no partial state, no cookies)
- [ ] `IntertextNormalize`: fill the new fields; source fidelity stays byte for byte
- [ ] `IntertextPresentation`: add `checkbox: CheckboxState?` to `PresentationContainer.listItem` and hide the bracket bytes like other markup, with the same caret affinity rules as `**bold**`
- [ ] `IntertextWorkspace`: add `toggleCheckbox(in file: FileKey, at offset: Int) throws(WorkspaceError) -> FileEdit`. It flips the item at `offset` (unchecked or partial becomes checked, checked becomes unchecked) and, in the same edit, updates every ancestor the org way: a parent checkbox becomes checked when all children are, partial when some are, unchecked when none are; every cookie on the path is recounted over direct children

Acceptance:

- Round trip stays exact for every checkbox and cookie form, in both formats
- Toggling the last open child of a three-level list updates the child, both parents, and the cookie `[2/3]` → `[3/3]` in one `FileEdit`
- `LiveWorkspace.changeSet(for:)` turns that edit into a revision-checked change set that applies and undoes as one step
- An offset outside any checkbox item throws a dedicated `WorkspaceError` case

### Phase M: File tags and public plain text

`Metadata.fields` is a dictionary with lowercased keys, so a file with two `#+FILETAGS:` lines keeps only the last one, and the value stays one raw string.

- [ ] `IntertextCore`: add `tags: [String]` to `Metadata`, the merged tags of every org `#+FILETAGS:` line in source order, without colons; for Markdown, a front-matter `tags` value split on commas and trimmed
- [ ] `IntertextCore`: move the `plainText` extension on `[Inline]` from `IntertextIndex` to `IntertextCore` and make it public, unchanged in behavior
- [ ] `IntertextCore`: add `public var plainText: String` on `Document`, the reader’s text of all blocks in order, one block per line, code block bodies included, raw blocks left out

Acceptance:

- Two `#+FILETAGS:` lines give the union of their tags in order
- `IntertextIndex` behaves exactly as before, its tests unchanged
- `Document.plainText` for the sample note in “Note file format” equals `Milch\nBrot\nKartoffeln, 2 kg` (the title lives in metadata)

### Phase N: Typography properties

`TextStyle` holds only family, size, weight, line height, and tracking; `BlockStyle` only margins, indent, and transclusion display. Interdict’s typography also sets figures, ligatures, alignment, and hyphenation, and the notes app needs them per selector: body text hyphenated with old-style figures, code without ligatures or hyphenation.

- [ ] `IntertextStyle`: add `NumberStyle` (`.lining`, `.oldStyle`) and `ligatures: Bool` to `TextStyle` and `TextStyleOverrides`. Both inherit like the other text properties. Built-in default: `.lining`, `true`
- [ ] `IntertextStyle`: add `TextAlignment` (`.natural`, `.justified`) and `hyphenation: Bool` to `BlockStyle` and `BlockStyleOverrides`. They don’t inherit, like the other block properties. Built-in default: `.natural`, `false`
- [ ] `IntertextStyle`: document reserved family names in `TextStyle`’s DocC comment: `System` (default), `System Serif`, and `System Mono` name the platform’s system designs, which frontends map themselves
- [ ] Extend `merging(_:)` and `applied(to:)`; update `StyledDocument` and `PresentationRun` tests

Acceptance:

- A theme rule on `.codeBlock` that turns ligatures off wins over a document rule that turns them on
- A paragraph inside a list item does not inherit the list’s alignment
- Existing themes resolve to the same values as before for every old property

## Part B: App project setup

The app is named **Internote**, bundle ID `com.panjas.internote`. It copies Interdict’s project conventions wholesale; where this plan says nothing, Interdict’s `AGENTS.md` decides.

Carried over from Interdict:

- XcodeGen `project.yml` with the same `options`: `VERSION` written into `.build/Version.xcconfig` by `preGenCommand`, derived data in `.build/` by `postGenCommand`, `ARCHS: arm64`, Swift 6.0, warnings as errors, string catalogs
- `build.sh` with the same absolute `SYMROOT`, Debug and test destinations, and Developer ID signing with its own provisioning profile
- `.swift-format`, `.editorconfig`, `VERSION`, `UPDATES.md`, and `AGENTS.md` plus `CLAUDE.md` managed by slopctl
- `main.swift` plus an AppKit `AppDelegate` and a code-built `MainMenu`, no storyboards
- Preferences in `UserDefaults` behind a `Preferences` type; `KeyboardShortcuts` persists the hotkey
- Swift Testing in a unit-test bundle hosted by the app; CI on GitHub Actions since 0.12.12 (see `AGENTS.md`)

Dependencies, in `project.yml`:

| Package | Version | Use |
| --- | --- | --- |
| `heikopanjas/intertext` | branch `develop` until Intertext tags a release | Document engine, product `Intertext` |
| `sindresorhus/KeyboardShortcuts` | exact 3.1.0, as in Interdict | Global capture hotkey and its recorder |
| `sparkle-project/Sparkle` | exact 2.11.1 | Automatic updates |
| `libsqlite3.tbd` | SDK | Index and FTS5 |

Source folders:

| Folder | Holds |
| --- | --- |
| `App/` | `main.swift`, `AppDelegate`, `MainMenu`, `AppEnvironment` |
| `Library/` | `NotesLibrary`, the Intertext host: folder scan, FSEvents, reads, saves, recovery journals |
| `Store/` | `SQLiteConnection` wrapper, `NoteIndexStore` actor, schema, queries |
| `Model/` | `NoteRecord`, `NoteFileName`, `NoteTemplate`, `Context`, `Tag` |
| `Interface/Main/` | main window: split view controller, sidebar, note list, search field |
| `Interface/Capture/` | capture panel and its controller |
| `Interface/Settings/` | General, Typography, Source, and About panes, adapted from Interdict |
| `Editor/` | TextKit 2 editor view, presentation-to-attributes layout, input bridge to Intertext commands |
| `Text/` | typography, adapted from Interdict (see “Typography”) |
| `Services/` | `Preferences`, shortcut registration |

Concurrency, under Swift 6 strict checking:

- `NotesLibrary` is `@MainActor` and the one owner of the `LiveWorkspace` value, which applies requests in order
- Intertext’s `DocumentAnalyzer` runs in detached tasks; each document’s `PresentationTracker` drops results older than the shown revision
- File reads, writes, and FSEvents callbacks run off the main actor and hand texts and `DiskVersion`s back to `NotesLibrary`
- `NoteIndexStore` is an actor with its own SQLite connection; the UI only reads results from it

## Part B: App phases

Six phases, each ending in a working app. B3 and B5 need Intertext phases L and M, B6 needs N; B1 and B2 can run while Part A is in progress.

### B1: Project skeleton and settings

- [ ] Set up the repository as in “Part B: App project setup”, with `build.sh` building, signing, and testing
- [ ] `AppDelegate`, code-built `MainMenu` (File › New Note ⌘N, Edit › Find ⌘F, standard items), empty main window
- [ ] Settings window with a General pane: notes folder (shows the current path, with a Change button), capture hotkey (`KeyboardShortcuts.RecorderCocoa`, default ⌃⌥N), place of the capture panel’s shortcuts (hide, top, bottom)

First start: before any other window opens, a welcome window asks the user to choose her notes folder through an `NSOpenPanel` with folder creation enabled. The app does nothing else until a folder is chosen; there is no default folder. The choice is stored in `Preferences` as bookmark data (`URL.bookmarkData()`), so a renamed or moved folder is still found. When the bookmark no longer resolves, the welcome window appears again at launch.

Acceptance: `./build.sh` and `./build.sh --test` pass; settings survive a relaunch; on a first start only the welcome window shows until a folder is chosen.

### B2: Intertext host

`NotesLibrary` owns one `LiveWorkspace` with a single `WorkspaceRoot(name: "notes", directory: <notes folder>)`.

- [ ] Scan at launch: every `*.org` file under the folder, skipping hidden files, Emacs lock files (`.#*`), and backups (`*~`). Read as UTF-8 and report each with `fileChanged(at:text:version:)`
- [ ] `DiskVersion` = SHA-256 digest of the file's bytes (changed 2026-12-24, was time stamp and size)
- [ ] FSEvents stream with file-level events, 0.2 s latency: an existing path is read and reported with `fileChanged`, a missing one with `fileRemoved`
- [ ] Handle every `DiskChange`: `.indexed` and `.removed` notify the index (B3); `.reloaded` goes to the open editor; `.conflict` shows a banner with “Keep my edits” and “Use the file”, which call `resolveConflict(in:keepingEdits:)`
- [ ] Saving: autosave 1 s after the last edit, on window close, and at quit; ⌘S saves at once. Write the `SaveRequest` text atomically only when the file’s current `DiskVersion` equals `expectedVersion`, then call `didSave(_:version:)`; otherwise report the disk text with `fileChanged`, which raises the conflict
- [ ] Recovery: while edits continue, at most once per second, write the complete unsaved text with the digest of the file text it started from as JSON to `~/Library/Application Support/com.panjas.internote/Recovery/<SHA-256 of the path>.json`; at the next start save it when the file is missing or still that text, otherwise open the note with a conflict; delete it after a save (changed 2026-12-24: a journal of edits can't be replayed once the file changed)
- [ ] IDs: apply `idInsertionChanges()` to a file only when it is opened for editing in the app; files the app never opens are never written

Changing the notes folder in Settings: save every note with unsaved edits, close all editors, discard the `LiveWorkspace`, delete the SQLite index, then scan the new folder as at launch. Notes are never copied or moved between folders.

Acceptance: 1,000 small notes index in under 2 s on an Apple M3 Max; a note changed in Emacs shows its new text in the app within 1 s; killing the app mid-edit and relaunching restores the unsaved text.

### B3: SQLite index and search

The database lives at `~/Library/Application Support/com.panjas.internote/index.sqlite` in WAL mode. `PRAGMA user_version` holds the schema version; on a mismatch the file is deleted and rebuilt from the notes.

```sql
CREATE TABLE notes (
  path         TEXT PRIMARY KEY,     -- relative to the notes folder
  id           TEXT,                 -- org :ID:, NULL when absent
  title        TEXT NOT NULL,
  created      INTEGER NOT NULL,     -- Unix seconds
  modified     INTEGER NOT NULL,
  disk_version TEXT NOT NULL,
  open_todos   INTEGER NOT NULL,
  done_todos   INTEGER NOT NULL,
  is_trashed   INTEGER NOT NULL         -- the file tag @Trash; since schema version 4
);
CREATE INDEX notes_modified ON notes(modified DESC);
CREATE TABLE note_tags (
  path TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE,
  key  TEXT NOT NULL,                -- lowercased, umlauts included; what tags are compared by
  name TEXT NOT NULL,                -- as written in the note
  PRIMARY KEY (path, key)
) WITHOUT ROWID;
CREATE INDEX note_tags_key ON note_tags(key);
-- note_contexts has the same columns and index; a note without rows there is in the Inbox
CREATE TABLE todos (
  path   TEXT NOT NULL REFERENCES notes(path) ON DELETE CASCADE,
  offset INTEGER NOT NULL,           -- UTF-8 offset of the checkbox or TODO keyword
  text   TEXT NOT NULL,
  state  INTEGER NOT NULL,           -- 0 open, 1 done, 2 partial
  PRIMARY KEY (path, offset)
) WITHOUT ROWID;
CREATE VIRTUAL TABLE notes_fts USING fts5(
  path UNINDEXED, title, body, tags,
  tokenize = 'unicode61 remove_diacritics 2'
);
```

- [ ] `SQLiteConnection`: open, prepare with a statement cache, bind, step, finalize, transactions; errors carry the SQLite code and message; `PRAGMA foreign_keys = ON`
- [ ] `NoteRecord` extraction from Intertext’s `workspace.files[key].document`: title, contexts from the `metadata.tags` with a leading `@` and `metadata.fields["category"]`, tags from the other `metadata.tags` and heading tags, TODOs from checkbox list items and `TODO`/`DONE` headings, body from `document.plainText`
- [ ] Upsert one note per transaction (notes row, tags, todos, FTS row deleted and inserted); skip notes whose `disk_version` is unchanged
- [ ] Queries: notes for All, Inbox, a context, a tag, or Open TODOs, newest first; counts per context and tag for the sidebar
- [ ] Search: each typed term quoted and given a `*` suffix for prefix matching, ranked by `bm25(notes_fts, 0, 5.0, 1.0, 2.0)` (title weighs most), with `snippet()` on the body for the list, joined with the current sidebar filter, limit 200

Acceptance: deleting the database and relaunching rebuilds the same rows; searching `kartof` finds the sample note; `Muller` finds `Müller`; any list query over 1,000 notes returns in under 50 ms.

### B4: Capture panel

- [ ] An `NSPanel` subclass with `.nonactivatingPanel`, `canBecomeKey` true, level `.floating`, collection behavior `.canJoinAllSpaces` and `.fullScreenAuxiliary`, 1120 × 640 points (doubled 2026-12-24), centered on the screen under the pointer. Because it does not activate the app, focus returns to the previous app when it closes
- [x] A text view that looks like the editor, with the Typography settings, or after ⌘. the Source settings (changed 2026-12-24), and above it the title in a field of its own, as in the editor
- [x] Contexts and tags typed in the text with `@` and `#`, with a list of existing names under the caret, and listed below the title, as in the editor (changed 2026-12-24, replacing a combo box and a token field)
- [ ] ⌘L turns the current line into ` - [ ]  ` or back into plain text
- [ ] ⌘↩ saves: `NoteTemplate` builds the file shown in “Note file format”, `NoteFileName` names it (a `-2`, `-3` suffix on a clash), the file is written atomically and reported with `fileChanged`, and the panel closes
- [ ] Esc hides the panel and keeps the draft until the next open; a save clears it

Acceptance: from any app, including one in full screen, hotkey, typing, and ⌘↩ put the file on disk in under 300 ms, and the previous app has focus again.

### B5: Main window

Changed on 2026-12-20: two columns instead of three, with the notes in the sidebar tree and a title bar across the whole window.

- [x] `NSSplitViewController` with two panes: sidebar and editor; the title bar and toolbar span the whole window
- [x] Sidebar: source-list `NSOutlineView` with Library (All Notes, Inbox, Open TODOs), Contexts, and Tags, each with a count and its notes behind a disclosure triangle
- [x] Open TODOs: holds the notes with open items, and under each note the open checklist items themselves, each with a working checkbox that calls `toggleCheckbox` through `LiveWorkspace.changeSet(for:)` (call `updateIndex()` first when the note has unsaved edits). This is the shopping-list view
- [x] Title bar (changed 2026-12-20): drawn by the app to match Rex, with the sidebar symbol and the tabs; New Note is in the File menu; the search field sits at the top of the sidebar and narrows every entry
- [x] Delete puts the note into the special context `@Trash`, a file tag (changed 2026-12-24), listed only there; Delete in the Trash moves the file to the system’s Trash with `NSWorkspace.recycle`, and Put Back takes a note out

Acceptance: ticking an item in Open TODOs changes exactly the checkbox bytes and its parents and cookies in the file, and the item leaves the list; Emacs shows the change on revert.

### B6: Editor

Read Intertext’s `Docs/editor_foundation_handoff.md` first: it records the TextKit findings for frontend authors.

Changed on 2026-12-20: the first version rendered the presentation and routed input through Intertext commands, as planned here. Hidden markup and blank lines without a block of their own broke ordinary editing (Return, several new lines, caret placement), so the editor now holds the note’s source and edits it natively.

- [x] An `NSTextView` subclass on TextKit 2 holds the note’s source from the body on; the header (property drawer and `#+` lines at the top) stays hidden
- [x] AppKit does all editing; every change of characters goes to Intertext as the same source replacement, and the returned `DocumentChange`s feed `DocumentAnalyzer.update(_:to:through:)`, which restyles only the replaced blocks
- [x] Styling comes from the `PresentationSnapshot` and “Typography”: blocks and runs get their styles; emphasis markers, heading stars, and link brackets with their target are hidden, at the caret too, and only the source view shows them (changed 2026-12-27)
- [x] Bullets and checkboxes are drawn in the style chosen in Settings › Typography; the file keeps its characters (added 2026-12-27)
- [x] Undo and redo are the text view’s, with one undo manager per open note
- [x] Checkboxes: the `[ ]` text is a link; a click calls `toggleCheckbox`; checked items use `secondaryLabelColor`
- [x] Headings: a `TODO` keyword in the accent color, `DONE` in `secondaryLabelColor`; tags stay as dimmed source text
- [ ] Links: `id:` links open that note; web links open in the default browser
- [ ] The conflict banner from B2 sits above the text
- [x] Tabs (added 2026-12-20): several notes open at once, one tab each, in a Rex-style compact title bar
- [x] Source view (added 2026-12-20): ⌘. shows the whole source, header included, in a monospaced font chosen in Settings › Source (Triplicate A Code by default where installed); that's where the title changes

Acceptance: a keystroke in a 100 KiB note updates the view within 16 ms; German dead keys and Japanese input work; undo restores the exact bytes; opening and closing a note without edits leaves the file byte for byte unchanged.

## Typography

The user picks typography exactly as in Interdict; the app turns those choices into a Intertext `Theme` for structure, and an attribute mapper for what Intertext leaves to frontends, such as colors. Interdict’s types are `internal` to its app target, so the app copies and adapts them; a shared package waits until a third app needs them.

Copied into `Text/` from `Interdict/Text/`:

- `TypographySettings.swift` with `ReadingFont`, `TextSize`, `NumberStyle`, `LineSpacing`, `ParagraphSpacingLevel`, `CharacterSpacing`, `ReadingAlignment`, hyphenation, and ligatures. `TranslationWeight` is dropped: headings take their weight from the theme
- The reading-font resolution in `SystemFontProvider.readingFont(size:weight:)`, including the system-design lookup for New York and SF Pro and the number-case feature
- `TypographySettingsViewController` becomes the Typography settings pane, without the translation weight row, with a sample note as its preview; a change rebuilds the theme and reanalyzes open notes
- The typography keys of Interdict’s `Preferences`

Internote adds choices of its own (2026-12-27): the length of lines, about 75, 90, or 110 characters, a custom number, or as wide as the window; the bullet of lists (•, ◦, ▪, ‣, –, one by level, or as typed) and the look of checkboxes (seal, bubble, circle, square, diamond, app icon, or as typed), with three sizes. The reading font, the text size, and the three spacings also take a custom value: a font and size from the system’s Fonts window, and the spacings from a sheet with a group each for lines, paragraphs, and characters. With a custom font, ordinary text has the weight and slant of the chosen face, and headings and bold text a heavier weight than the table’s semibold where needed. `p` also grows with `s`, so the space between paragraphs follows the text size.

### Theme rules

`NotesTheme.make(from: TypographySettings) -> Theme` builds these rules. `s` is `TextSize.scale`, `p` is `ParagraphSpacingLevel.factor`; all lengths are points. The sizes reuse Interdict’s: 20 for input, 17 for translations, 15 for explanations.

| Selector | Text style | Block style |
| --- | --- | --- |
| `.document` | reading font family, 15s, regular, line height `.multiple(LineSpacing.lineHeightMultiple)`, tracking `CharacterSpacing.em × 15s`, chosen figures, chosen ligatures | — |
| `.paragraph` | — | after 6p, chosen alignment, chosen hyphenation |
| `.heading(level: 1)` | 20s, semibold | before 1.75 lines, after 0.3 |
| `.heading(level: 2)` | 17s, semibold | before 1.5 lines, after 0.2 |
| `.heading(level: 3)`, `4` | 15s, semibold; level 4 italic | before 1.25 lines, after 0.2 |
| `.heading(level: 5)`, `6` | 13s, semibold; level 6 italic | before 1.25 lines, after 0.2 |
| `.list(depth: n)` | — | indent 24 × n, after 4p |
| `.strong` | semibold | — |
| `.codeBlock` | `System Mono`, 13s, line height 1.2, tracking 0, lining figures, no ligatures | before 6p, after 6p, natural alignment, no hyphenation |
| `.inlineCode` | `System Mono`, 13s, tracking 0, no ligatures | — |
| `.orgTodoKeyword("TODO")`, `("DONE")` | `System`, 11s, semibold, tracking 0.6 | — |
| `.orgPropertyDrawer` | `System Mono`, 11s | after 6p |

The space around headings is counted in lines of ordinary text and follows the paragraph spacing between 0.7 and 1.3 times (since 2026-12-27). Above a heading it includes blank lines, half of it is enough after another heading, and there is none at the top of a note.

The reading font maps to a Intertext family name: New York → `System Serif`, SF Pro → `System`, every other choice → its `familyName`.

### Attribute mapping

`NotesTypography.attributes(for run: PresentationRun, in block: PresentationBlock)` follows Interdict’s `Typography.attributes(for:)`:

| Intertext value | AppKit attribute |
| --- | --- |
| family, size, weight, figures | `.font` from `NotesFontProvider`: `System` → `systemFont`, `System Serif` → system font with the `.serif` design, `System Mono` → `monospacedSystemFont`, others → `NSFontDescriptor` by family and weight; figures as the number-case feature; fonts cached by all four values; a missing family falls back to the system font |
| tracking | `.kern`, only when not 0 |
| ligatures | `.ligature` 1 or 0 |
| line height | `NSParagraphStyle.lineHeightMultiple`, or minimum and maximum line height for `.fixed` |
| margins, indent | `paragraphSpacingBefore`, `paragraphSpacing`, `headIndent`, `firstLineHeadIndent` |
| alignment, hyphenation | `alignment` (`.natural`, `.justified`), `hyphenationFactor` 1 or 0 |
| note language | `kCTLanguageAttributeName` from the note’s `#+LANGUAGE:` keyword, so hyphenation follows the note’s language; none set → no attribute |

Colors stay in the app: body text `labelColor`; property drawers, `DONE`, checked items, and snippets `secondaryLabelColor`; `TODO` keywords and links `controlAccentColor`.

Interface text (sidebar, list metadata, panel controls) uses the system font as Interdict’s interface roles do. Note titles in the list use the reading font at 15s, medium, like Interdict’s translations.

## Definition of done and open decisions

Intertext phases use Intertext’s own definition of done. An app phase is done only when all of these hold:

- [ ] `./build.sh --test` passes with warnings treated as errors, and `swift format lint --strict` reports nothing
- [ ] `Store/`, `Model/`, `Library/`, and the theme and attribute mapping have Swift Testing tests, using temporary folders and databases; the app target has 100% line coverage, enforced as in Interdict’s `scripts/coverage-gate.sh`
- [ ] The phase’s acceptance checks were run by hand on the signed Debug build, and the results are noted in `UPDATES.md`
- [ ] `AGENTS.md` records every decision the phase made; `VERSION` gets a MINOR bump per phase until 1.0
- [ ] The maintainer reviewed and approved the commits; work lands on `develop`, never on `main`

One decision is still open: the Intertext version to depend on. Until Intertext tags its first release, the app uses branch `develop`.
