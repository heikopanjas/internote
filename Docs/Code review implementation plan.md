# Code review implementation plan

This plan turns the 34 findings of the [code review fix plan](Code%20review%20fix%20plan.md) into 15 steps, most important first. The review explains each finding in detail, and this file says what to change, in which order, and when a step is done. Finding numbers such as #4 are the review's.

## What the check found

All 34 findings hold at `7c69987` (version 0.11.1). The table below shows how far the fixes are.

- **32 findings confirmed by running or inspecting them.** A throwaway program built from the app's sources and the resolved Intertext commit ran the scenarios on temporary folders. The two scripts (#34) and the String Catalog (#33) were checked directly.
- **Two confirmed by reading the code only.** These are #23 (the folder watcher ignores a failed start) and #25 (Return after a list number of `Int.max` overflows). Forcing them would have meant breaking FSEvents or crashing the process.
- **Parts of #3 were also only read:** Trash and checkbox commands on an open note ignore a failed save.

Some results say more than the review did:

| Finding | Result |
| --- | --- |
| #4 | Two overlapping ticks in one closed note both reported success and lost one tick in 100 of 100 runs |
| #5 | Quitting during a folder switch was approved while 3 of 4 edited notes of the old folder were still unsaved |
| #12 | A note that was open but never edited was overwritten. Its file was not UTF-8 for a moment, closing the tab left a journal, and the next launch wrote the old text over the repaired file |
| #13 | Saving wrote over an external change of the same length and time stamp, without a conflict |
| #28 | Building the sidebar tree took 0.13 s for 1,000 notes with an open item each, 0.50 s for 2,000, and 1.97 s for 4,000 (debug build) |

### Changed priorities

| Finding | Review | Now | Reason |
| --- | --- | --- | --- |
| #11 | P2 | P1 | A note with `#+CATEGORY: Trash` is listed in the Trash, where Delete moves its file to the system's Trash |
| #12 | P2 | P1 | It overwrites a file, see above |
| #13 | P2 | P1 | It loses an external change, and #4 needs the same fix |
| #14 | P2 | P3 | Nothing visible depends on the provisional ID, and no link can point to it |
| #19 | P2 | P3 | The next save, about a second later, corrects the index. It stays wrong only after a crash without a journal |
| #26 | P2 | P3 | The test host writes only the default shortcut, and only when none is stored |
| #28 | P2 | P3 | It is slow only with many hundred notes that have open items |

## Order of the steps

| Step | Findings | Priority | Subject | Status |
| --- | --- | --- | --- | --- |
| 1 | #34 | P3, first on purpose | Build script and coverage gate | Done, 0.11.2 |
| 2 | #1, #2, #3 (conflicts) | P1 | Recovery | Done, 0.11.3 |
| 3 | #12 | P1 | Unreadable is not deleted | Done, 0.11.4 |
| 4 | #4, #13 | P1 | Writing note files | Done, 0.11.5 |
| 5 | #3 | P1 | Failed saves and quitting | Done, 0.12.0 |
| 6 | #5 | P1 | Switching the notes folder | Done, 0.12.1 |
| 7 | #9, #11 | P1 | Trash | Done, 0.12.2 |
| 8 | #7 | P1 | Typing while a capture is saved | Done, 0.12.3 |
| 9 | #6, #8 | P1 | Edits at the right place | Done, 0.12.4 |
| 10 | #10, #14, #19, #24, #27 | P2 | Index matches the files | Done, 0.12.5 |
| 11 | #15, #16, #17 | P2 | Line endings, blocks, and links | Done, 0.12.6 |
| 12 | #18, #20, #21, #25 | P2 | Editor commands | Done, 0.12.7 |
| 13 | #22, #23 | P2 | Sidebar reloads and folder watcher | Done, 0.12.8 |
| 14 | #29, #30, #32 | P2 and P3 | Tabs and accessibility | Done, 0.12.9 |
| 15 | #26, #28, #31, #33 | P3 | Picker, tests, and String Catalog | Done, 0.12.10 |

Step 1 is small and comes first because every later step relies on the gate. Today a mistyped `./build.sh --tset` reports success without testing anything.

Steps 2 to 5 build on each other and stay in this order. Step 9 needs the file versions of step 4, and step 7 needs its write queue. The other steps can move.

All steps are done since 0.12.10. The manual checks that need a person are listed at the end.

## Rules for every step

1. Write the failing test first. It must fail for the reason the finding gives.
2. Pause the specific read, write, or load in timing tests instead of sleeping.
3. Compare whole files byte by byte where a finding is about lost text.
4. Run `./build.sh --test` until it passes, with the 100% coverage gate.
5. Bump `VERSION` (PATCH unless the step says otherwise), update `AGENTS.md` where a rule changes, add an entry to `UPDATES.md`, and set the step's status above.
6. Try the step's manual check on the signed Debug build with a disposable notes folder, never with the real notes.
7. Stop for review. One step is one commit, made only when the maintainer asks.

No step needs a change in Intertext.

## Decisions to confirm

Each has a recommendation, which applies unless the maintainer decides otherwise before the step starts.

| Step | Question | Recommendation |
| --- | --- | --- |
| 2 | How does the user learn that a recovered note conflicts with its file? | Open it in a tab at launch, with the conflict banner |
| 5 | What happens on Quit when a note can't be saved? | Ask, with Cancel as the default button and Quit Anyway as the other. An unsettled conflict doesn't ask, because it is stored and comes back at the next launch |
| 7 | Where do notes with `#+CATEGORY: Trash` or a heading tag `@Trash` go? | They are ordinary notes. The name is not listed as a context, so it can't be confused with the Trash |

## Step 1: Build script and coverage gate (#34)

**Change**

- `build.sh`: `usage` only prints. `--help` exits with 0, an unknown option prints the error and the usage to standard error and exits with 2.
- `Scripts/coverage-gate.sh`: fail with 2 when a line count is missing or not a number, or when no line is executable.

**Tests:** a small script, `Scripts/test-scripts.sh`, that `--test` runs first. It checks the exit status for help, a mistyped option, and reports with missing, zero, partial, and full coverage.

**Done when** `./build.sh --tset` fails and `./build.sh --test` passes.

## Step 2: Recovery (#1, #2, conflicts of #3)

**Problem:** a journal lists edits to a base text. Once the file changed, the edits no longer fit, or they are replayed on an embedded old text and written over the new file. Opening and closing a note deletes a journal that was never recovered.

**Change**

- Store a `RecoveryRecord` instead of Intertext's journal: the note's URL, the digest of the file text the edits started from (none without a file), and the complete unsaved text. The unsaved text can then always be restored, also from a conflict.
- At launch, compare the record with the file:

| File on disk | Action |
| --- | --- |
| Missing | Write the recovered text, only if there is still no file |
| Same text as the record | Delete the record |
| Text the edits started from | Restore the edits and save |
| Any other text | Open the note with the recovered text as unsaved edits and report the file's text, so it becomes an ordinary conflict. Write nothing |

- The conflict needs no new engine call: `open(_:text:version:)` with the recovered text and no version, then `fileChanged(at:text:version:)` with the file's.
- `finishSave` deletes a record only when this session wrote it or settled it.
- Move a record that can't be read to `Recovery/Unreadable/` instead of trying it at every launch.
- Journals of 0.11.1 and earlier are still read when they restore a text. None are waiting on the maintainer's Mac.

**Files:** `Library/RecoveryStore.swift`, a new `Library/RecoveryRecord.swift`, `Library/NotesLibrary.swift`, `App/AppDelegate.swift` (tabs for conflicts).

**Tests:** each row of the table; open, close, edit, save, and relaunch with an unsettled record; quit with a conflict, relaunch, and settle it both ways.

**Done when** no launch changes a file whose text differs from the one the edits started from.

## Step 3: Unreadable is not deleted (#12)

**Change**

- `NoteFiles.read` returns content, missing, or unreadable instead of an optional. Missing means that the system reports no such file.
- `handle(_:)`, `write(_:)`, and `setTrashed` report a removal only for missing. An unreadable file leaves an open note as it is, and a save over it fails.
- `readNotes` also returns the folders it couldn't list. `scan()` and `NoteIndexer.reconcile()` keep the notes below them.

**Files:** `Library/NoteFiles.swift`, `Library/NoteFileContent.swift`, `Library/NoteWriteResult.swift`, `Library/NoteEditResult.swift`, `Library/NotesLibrary.swift`, `Store/NoteIndexer.swift`.

**Tests:** an open note whose file becomes invalid UTF-8 and is repaired, with a relaunch; an unreadable subfolder during a scan; a real deletion.

**Done when** an unedited note never counts as unsaved because its file can't be read.

## Step 4: Writing note files (#4, #13)

**Change**

- The disk version becomes the SHA-256 digest of the file's bytes instead of time stamp and size. Intertext allows this, and the scan reads every file anyway. The version of a written text is then known without looking at the file again. The index stores the new versions at the first launch.
- One write function for open and closed notes:
  1. Write the new text to a hidden temporary file in the same folder, and keep the note's permissions and creation date.
  2. Swap it with the note using `renamex_np` and `RENAME_SWAP`, or use `RENAME_EXCL` when no file is expected.
  3. Check the digest of the file that was swapped out. If another app changed it, swap back and report a conflict.
- On a volume without `RENAME_SWAP`, compare the digest right before an atomic write. A small window remains there, which a comment in the code states.
- All changes of one note, open or closed, go through one queue per URL in `NotesLibrary`, which replaces `runningSaves`. A closed-note edit is computed when its turn comes, so the second of two ticks sees the first.

**Files:** `Library/NoteFiles.swift`, `Library/NotesLibrary.swift`.

**Tests:** two overlapping ticks in a closed note; an external replacement between the check and the swap; the same length and time stamp with other text; permissions and creation date after a save; the scan of 1,000 notes still within 2 seconds.

**Done when** no change is lost while both writers report success.

## Step 5: Failed saves and quitting (#3)

**Change**

- `save`, `saveAll`, `closeView`, and `shutDown` return an outcome per note: saved, conflict, removed, or failed with the system's reason.
- `RecoveryStore.write` is asynchronous and says whether the record is on disk. `shutDown` waits for it.
- `toggleTodo` and `setTrashed` throw when saving an open note fails, and its tab stays open.
- A failed save shows in the editor above the text, in the place of the conflict banner, with the reason and Try Again.
- Quit follows the decision above. `reply(toApplicationShouldTerminate: false)` keeps the app running with its library still open, so `shutDown` must not stop the watcher before the answer.
- A folder switch asks the same question and stays in the old folder on Cancel.
- The alert sits behind a protocol in `System/`, like `FolderPanel`.

**Files:** `Library/NotesLibrary.swift`, `Library/RecoveryStore.swift`, `App/AppDelegate.swift`, `App/AppEnvironment.swift`, `Editor/ConflictBannerView.swift`, `Editor/NoteEditorController.swift`.

**Tests:** a read-only notes folder with a writable and an unwritable recovery folder; a delayed record; both answers of the alert, for Quit and for a folder switch.

**Version:** MINOR, since the app gets a new message.

**Done when** the app never quits without a word while an edit exists only in memory.

## Step 6: Switching the notes folder (#5)

**Change**

- Library, indexer, and store become one value, `OpenLibrary`. The app delegate publishes it only once the old one is shut down and the new one is ready.
- The sidebar is empty during the switch, so there are no old rows to act on. Delete, ticks, and links do nothing until then, and a capture waits for the new library.
- `applicationShouldTerminate` waits for `libraryTask` first, then shuts down the library that is open.

**Files:** `App/AppDelegate.swift`, a new `App/OpenLibrary.swift`, `Interface/Main/MainWindowController.swift`.

**Tests:** hold the switch between two folders that both have `a.org`, then delete, tick, capture, and quit. Check which files changed.

**Done when** an action never reaches a folder other than the one its row came from.

## Step 7: Trash (#9, #11)

**Change**

- `notes` gets the column `is_trashed`, set from the file tags only, and the schema version becomes 4. `NoteFilter+SQL` and `counts()` use it instead of the context's name.
- `NoteRecord` leaves `Trash` out of the contexts it takes from `#+CATEGORY:` and headings.
- Deleting from the Trash moves into `NotesLibrary` and runs in the note's queue: read the file, check that it still has the file tag `@Trash`, then recycle it. Otherwise nothing is recycled and the sidebar reloads.
- A failed recycle shows an alert, and the note stays listed.
- Correct the outdated comments on `contexts` and `tags` in `Model/NoteRecord.swift`, which still speak of names in the text.

**Files:** `Store/NoteIndexSchema.swift`, `Store/NoteIndexStore.swift`, `Store/NoteFilter+SQL.swift`, `Model/NoteRecord+Document.swift`, `Library/NotesLibrary.swift`, `App/AppDelegate.swift`.

**Tests:** `@Trash` as file tag, category, heading tag, and combined; Put Back in Emacs before the sidebar follows; another file at the same path; a recycler that throws.

**Done when** only a file that carries the tag at that moment can go to the system's Trash.

## Step 8: Typing while a capture is saved (#7)

**Change:** title and text can't be edited while the save runs, and the panel can't start a second one. A save takes milliseconds on a local disk. If it fails, the draft can be edited again and nothing is lost.

**Files:** `Interface/Capture/CaptureController.swift`, `Interface/Header/NoteTitleView.swift`, `Interface/Mentions/MentionBarView.swift`.

**Tests:** hold the save, type in both fields, remove a chip, hide and reopen the panel, then let the save succeed and fail.

**Done when** the cleared draft is exactly the saved one.

## Step 9: Edits at the right place (#6, #8)

**Change**

- Add a function that maps an offset through a list of `TextReplacement`s and returns nothing for an offset inside replaced text. Intertext has one, but it is internal.
- `NotesLibrary.replace` applies the edit first and inserts the ID after it, so the range needs no mapping (changed while implementing, simpler than mapping both ends).
- `OpenTodo` carries the disk version its offset belongs to. `toggleTodo` refuses another version and reloads the sidebar. In an open note with unsaved edits, it maps the offset through the edits since the last save, which `recoveryJournal(for:)` lists.
- A click on a checkbox in the editor uses the current text and needs no version.

**Files:** a new `Library/TextReplacement+Mapping.swift`, `Library/NotesLibrary.swift`, `Model/OpenTodo.swift`, `Store/NoteIndexStore.swift`, `App/AppDelegate.swift`.

**Tests:** first edits before, after, and across the ID in the source view; ticks with unsaved text above the item, with a row from before the last save, and with two items of the same name.

**Done when** a tick changes the item the row shows, or nothing.

## Step 10: Index matches the files (#10, #14, #19, #24, #27)

**Change**

- #10: Use the File updates the workspace index and sends `.reloaded`. `report` also handles `.unchanged`, when another app wrote exactly the unsaved text.
- #19: `.indexed` carries the saved document and its version, and `NoteIndexer` stores that pair instead of what the workspace holds later.
- #14: `NoteRecord` gets no ID while Intertext's `idInsertion` is pending. Ticks and Trash insert the ID together with their own edit, as typing does.
- #24: opening the index runs one query on each table and rebuilds the file when one fails. A write that fails because the database is damaged rebuilds it once, and any other failure is tried again with the next event.
- #27: bind text with its UTF-8 length and check the result of every bind.

**Files:** `Library/NotesLibrary.swift`, `Library/LibraryEvent.swift`, `Store/NoteIndexer.swift`, `Store/NoteIndexStore.swift`, `Store/SQLiteConnection.swift`, `Model/NoteRecord+Document.swift`.

**Tests:** after each case, compare the running index with one built fresh from the same files, IDs included. Also a database without `notes_fts`, and a note with a NUL character.

**Done when** both indexes are the same in every case.

## Step 11: Line endings, blocks, and links (#15, #16, #17)

**Change**

- `NoteKeywordLines` keeps each line's terminator apart from its content, so `:END:` is found with CRLF too. New lines use the note's own terminator.
- `NoteHeader` hides only keyword lines (`#+NAME: value`). `#+begin_…` ends the header.
- `Mention.canStart` treats everything from `[[` to `]]` as a link, the description and an unfinished link included.

**Files:** `Model/NoteKeywordLines.swift`, `Editor/NoteHeader.swift`, `Model/Mention.swift`.

**Tests:** adding, changing, and removing title and tags with LF, CRLF, and no final newline, byte by byte; notes that start with a source, example, or quote block; `@name` in both halves of a link, in the editor and the capture panel.

**Done when** a CRLF note keeps its drawer first and its line endings unchanged.

## Step 12: Editor commands (#18, #20, #21, #25)

**Change**

- #18: ⌘S, closing the window, and Quit finish a name that is being typed before they save. Autosave doesn't.
- #20: a failed open clears `requestedURL` and shows the reason, so selecting the note again tries again.
- #21: the link handler gets the URL of the note the link is in, or the notes folder for a capture. The search part of a `file:` link starts at `::`, not at the first colon.
- #25: a list number that can't count up stays the same.

**Files:** `App/AppDelegate.swift`, `Editor/NoteEditorController.swift`, `Editor/NoteTabsController.swift`, `Interface/Capture/CaptureController.swift`.

**Tests:** ⌘S after `@Home` in title and text without moving the focus; a note that is unreadable, then readable; links from a subfolder, from the capture panel, and to `x:y.org`; Return after the largest number and after a longer one.

## Step 13: Sidebar reloads and folder watcher (#22, #23)

**Change**

- `reload()` takes a number and shows its result only if no newer reload started and the store and search text are still the same.
- `NoteIndexStore` answers one reload with a single call, so counts and lists come from the same state.
- `FileWatcher` reports when its stream can't be created or started. The library then scans when the app becomes active and tries the watcher again.
- The watcher tests get a time limit.

**Files:** `Interface/Main/MainWindowController.swift`, `Store/NoteIndexStore.swift`, `Library/FileWatcher.swift`, `Library/NotesLibrary.swift`, `App/AppDelegate.swift`, `InternoteTests/Library/FileWatcherTests.swift`.

**Tests:** an older reload that ends after a newer one; a stream that can't be created and one that can't be started.

## Step 14: Tabs and accessibility (#29, #30, #32)

**Change**

- #29: `NoteTabsController.handle` refreshes only the tab of the event's note. `NoteTabBarView.show` reuses its tab views, and the open notes are stored only when they changed.
- #30: store the active note by its path. An existing number is still read.
- #32: a tab is an accessibility radio button in a tab group, with its title, its state, and a press action. A sidebar checkbox is labeled with its item's text.

**Files:** `Editor/NoteTabsController.swift`, `Editor/NoteTabBarView.swift`, `Services/Preferences.swift`, `App/AppDelegate.swift`, `Interface/Main/SidebarOutlineView.swift`.

**Tests:** an unrelated event keeps the tab views and writes no preference; an empty or removed tab before the active one; roles, labels, and actions.

**Manual check:** choose a tab and tick an item with VoiceOver.

## Step 15: Picker, tests, and String Catalog (#26, #28, #31, #33)

**Change**

- #31: closing the picker cancels its load, and a result counts only for the request that is still open. Escape also works while the names load.
- #28: group the open items by note in one pass, and sort the picker's names into starting and containing in one pass.
- #26: `main.swift` creates the app delegate only when the app doesn't host tests. The test host gets a bundle ID of its own, so it has its own preferences (changed while implementing: tests with another shortcut name would still have shared the app's preferences).
- #33: fill the String Catalog with Xcode's extraction and commit it.

**Files:** `Interface/Mentions/MentionPicker.swift`, `Interface/Main/SidebarNode.swift`, `App/main.swift`, `System/ShortcutRegistry.swift`, `Interface/Settings/GeneralSettingsViewController.swift`, `Resources/Localizable.xcstrings`.

**Tests:** two loads that finish in the wrong order; Escape during a load; one open item in each of 1,000 and 4,000 notes, where the time grows with the number of notes and not with its square; the stored shortcut before and after a test run.

## Review of the fixes

An independent review of steps 1 to 15 found nine gaps, all fixed in 0.12.11 with tests that failed before:

- A save tried again without end when a note was a symbolic link whose file was gone, which also blocked the next launch. This was new in step 5.
- A scan could take back a save that was already running when the scan started, and a conflict of a linked note was reported as saved.
- Quitting didn't wait for a note that was being captured, and text typed in the last moment before quitting wasn't saved.
- The tab of a note in a deleted subfolder couldn't be closed.
- Smaller ones: the ID in a drawer the text shows moved later edits, the index missed a save when typing during it was undone, cancelling one folder change stored the wrong folder when another was waiting, the conflict banner stayed when the file was gone, and a displaced file that couldn't be read was deleted.

## What is left to check by hand

Every step has tests, but these checks need a person at the signed Debug build, with a disposable notes folder:

- [ ] VoiceOver finds, chooses, and closes a tab, and reads and ticks an open item (step 14)
- [ ] Quit and Change… with a note that can't be saved: make the notes folder read-only in Finder, edit a note, and try both buttons (step 5)
- [ ] A conflict that survives a restart opens in a tab with its banner (step 2)
- [ ] Notes on a network share or an exFAT volume are saved (step 4, the way without exchanging files)
