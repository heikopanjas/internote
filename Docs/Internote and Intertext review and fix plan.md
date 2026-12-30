# Internote and Intertext review and fix plan

**29 December 2026 · Findings and proposed work order · All resolved on 30 December 2026**

**Hold the next user-facing Internote build for F01–F06.** A contested save lost the newest external edit in a disposable directory. Five other paths can weaken sharing or include data from a private revision in an AI attachment. No provider received any data during this review. **Hold the next Intertext release for F13.** Shared history can undo the wrong character after a peer document closes. Internote normally uses AppKit undo, so that reproduction applies directly to framework clients.

The consolidated review has **54 open findings**. Local probes or builds reproduced 38 behaviors. Code inspection identified 16 further risks. The total includes contract gaps and product decisions. F01–F52 retain their original numbers. F53 and F54 appear in the phases where the fixes belong.

## Progress

| Fixed | In | Evidence |
|---|---|---|
| [F01](#f01) | Internote 0.48.1 | `NoteReplacementTests`, `NotesLibraryTests.aContestedSaveLosesNeitherSide`, and a run on APFS, HFS+, exFAT and FAT images. The rollback stops at the second foreign version, so the older one stays in place and the newer one is the reported copy. |
| [F02](#f02), [F06](#f06) | Internote 0.48.1 | `AttachmentCollectorTests`, `LinkReaderTests` and `AppDelegateTests`, which inspect the request. The recommendation was adopted: a note in conflict is withheld from AI, and the stricter side decides about printing. |
| [F03](#f03) | Internote 0.48.1 | `HeaderInverseTests` and `EditorSharingTests`, compared by bytes. |
| [F04](#f04) | Internote 0.48.1 | `AIQueryControllerTests` and `LinkReaderTests`, with suspended collection and changes during the prompt. |
| [F05](#f05) | Internote 0.48.1 | `SourceLinesTests`, also for mixed endings and a byte order mark. Intertext needed no change. |
| [F07](#f07) | Internote 0.48.2, Intertext 0.21.2 | `ExactBytesTests`, `PresentationTrackerTests`, `NotesLibraryTests` and `NoteEditorControllerTests`, with spellings of equal and other length. Both survive two launches with opening and closing until one is chosen. |
| [F08](#f08) | Internote 0.48.2, Intertext 0.21.2 | `NotesLibraryTests.withoutEditsAConflictTakesTheFile` for saving, closing, quitting and another change, each with a restart, and `NoteIndexerTests`, which compares with a rebuilt index. The note adopts the file. |
| [F09](#f09) | Internote 0.48.3 | `NotesLibraryTests` (Closing) and `AppDelegateTests.aLateEditIsNeverLostUnasked` for quitting and changing the folder, with edits right after the first save and during the question, and both ways to write blocked. |
| [F10](#f10) | Internote 0.48.4 | `AttachmentCollectorTests.aSelectionStaysOneWhenItsTagIsAttachedToo`, in every order. The excerpt was given precedence. |
| [F11](#f11) | Internote 0.48.5 | `NoteReplacementTests` with a failed copy, which exchanges nothing, and a real access control list; `NoteFilesTests` for the other attributes. |
| [F12](#f12) | Internote 0.48.5 | `DraftKeeperTests` and `AppDelegateTests` for a start right after the note was made, a new draft during the save, and an unreadable draft followed by quitting. |
| [F13](#f13) | Intertext 0.21.1 | `SharedHistoryTests`, with the named example and 40 random sequences compared with full texts. |
| [F14](#f14) | Intertext 0.22.0 | `StaleWorkTests`, also with a batch in which only one edit is stale. Revisions are never used twice in a session, so public initializers of edits stayed. |
| [F15](#f15) | Intertext 0.22.0 | `RecoveryTests.aJournalOfAnotherFileIsRefused`, with an embedded base and with empty files. |
| [F16](#f16) | Intertext 0.22.0 | `StaleWorkTests`, for repeated and swapped completions, a conflict, reopening and edits during a save. |
| [F17](#f17) | Intertext 0.22.0 | `CaretBoundaryTests`, with touching and reversed selections. |
| [F18](#f18) | Intertext 0.22.0 | `CaretBoundaryTests` and `EditCommandTests`, with marks, emoji, flags and CRLF in two views. |
| [F19](#f19) | Internote 0.48.4 | `NoteEditorControllerTests.severalEditsAtOnceFindTheirPlaces` and `SourceMergeTests`. |
| [F20](#f20) | Internote 0.48.4 | `NoteEditorControllerTests` for typing during a change of the header, one undo, and a change of the same words. Both texts stay, and a notice says so. |
| [F21](#f21) | Intertext 0.23.0 | `IncrementalAnalysisTests` with another theme, another transclusion target and the same revision, in both formats, and `PresentationTracker` for the order. An analyzer has a generation for what can't be compared. |
| [F22](#f22) | Intertext 0.23.0 | `IncrementalAnalysisTests.wrongChangesNeverShowWrongText` and `anyChangesGiveTheRightResult`. The snapshot keeps its text, so changes are checked. A typed character takes 1.5 ms for 1 MiB, as before. |
| [F23](#f23) | Intertext 0.23.0 | `TextPositionTests.theLargestPositionsAreClampedToo`, in both encodings. Without the fix the test crashes. |
| [F24](#f24) | Intertext 0.23.0 | `PlainTextTests.literalBlocksLoseOneLineEnd`, for all line ends in code and verbatim blocks. |
| [F25](#f25) | Internote 0.48.4 | `FileDrawerTests`, which compare with the parser on random texts. |
| [F26](#f26) | Internote 0.48.4 | `OrgBlocksTests` and `NotePagesTests`, which compare screen and paper. |
| [F27](#f27) | Internote 0.48.4, Intertext 0.22.0 | `NoteFileTagsTests.everyoneReadsTheSameTags`. Tags are split at colons and white space, as in org 9.8.7, and stay as they are written. |
| [F28](#f28) | Internote 0.48.4 | `HeadingDrawersTests`, `OrgBlocksTests` and the list tests, with LF, CRLF and CR. |
| [F29](#f29) | Internote 0.48.4 | `NoteLinksTests.anIDThatSeveralHaveLeadsNowhere` and `LinkReaderTests.anIDHasToNameOneNote`. IDs differ by case as in Emacs, and one that only differs in it is found when it is the only one. |
| [F30](#f30) | Internote 0.48.4, Intertext 0.22.0 | `LinkRoundTripTests` and `NoteLinksTests.aHeadingWithAnUnusableIDGetsNoOther`. |
| [F31](#f31) | Internote 0.48.4 | `NoteLinksTests.aHeadingIsNeverTakenForAnother`, after reordering, renaming and deleting. |
| [F32](#f32) | Internote 0.48.4 | `AppDelegateTests.aLinkGoesOnlyWhereItWasAskedFor`, with a switched note, folder and draft, a moved caret and a second link. |
| [F33](#f33) | Internote 0.48.4, Intertext 0.22.0 | `LinkRoundTripTests`, `OrgLinkSyntaxTests` and `OrgLinksTests`. A path with two colons can't be written in org, so an ID is used or there is no link. |
| [F34](#f34) | Intertext 0.22.0 | `WorkspaceCodeTests.markersOnlyGoWhereTheyAreSafe`, for PHP, Swift manifests, shebangs, Docker and TeX. |
| [F35](#f35) | Internote 0.48.4 | `NoteLinksTests.idsMayHaveTwoColons`. The longest ID that somebody has counts, and links to a note with such an ID name its file. |
| [F36](#f36) | Intertext 0.23.0 | `WorkspaceExpansionTests`: an excerpt of any length shows the beginning of the text, with tables, lists, quotes and nested transclusions. The recommended rule was adopted. |
| [F37](#f37) | Internote 0.48.5 | `LinkControllerTests.anotherLibraryStartsOver`, with the same path in two folders and Return or Tab still waiting. |
| [F38](#f38) | Internote 0.48.4 | `NoteIndexerTests.openingANoteTellsTheIndexToo` in five orders, compared with a rebuilt index. |
| [F39](#f39) | Internote 0.48.4 | `NoteIndexStoreTests` with an exclusive lock, missing permission and a folder at each of the three paths. The app says when it has no index. |
| [F40](#f40) | Internote 0.48.4 | `AIQueryControllerTests` for Stop before the question, during it and right after consent. |
| [F41](#f41) | Internote 0.48.5 | `AttachmentCollectorTests.aDeletedNoteNeverGoesAlong` and `AIQueryControllerTests`, also for a note deleted after the preview. The recommendation was adopted: notes in the Trash stay out. |
| [F42](#f42) | Internote 0.48.6 | `NoteIndexerTests.newDatesOfAFileReachTheIndex`, in both directions, with a replaced file and dates that change while the row is written. The comparison with a rebuilt index includes the dates. 0.48.8 corrects this fix: `newDatesNeverBringBackWhatWasTakenBack`. |
| [F43](#f43) | Internote 0.48.6 | `QueryStoreTests.aThousandResultsNeedTheSameStatements`, also compared with row numbers written into the statement, and `SQLiteConnectionTests.onlySoManyStatementsAreKept`. |
| [F44](#f44) | Internote 0.48.6 | `NoteIndexerTests` for retries, a path that is used again, and a single rebuild; the tests of the sidebar, both popups, `AttachmentCollector` and the AI popup with reads that fail. An incomplete AI query is not sent. |
| [F45](#f45) | Internote 0.48.6 | `NoteIndexStoreTests.theSidebarHasWhatEachFilterFinds` and `theSidebarNeedsFewStatements`. With 5,000 notes and 400 tags a load took 0.8 to 1.1 s before and about 50 ms after, in a debug build. |
| [F46](#f46) | Internote 0.48.5 | `AIQueryControllerTests` with a suspended save, for a second click and for another question, and both ways the save can end. |
| [F47](#f47) | Internote 0.48.7 | `NotePagesTests.aLongHeaderGoesOnOnTheNextPage` on three sizes of paper and in two of text. The old code lost the first line of the text; pages of an ordinary note look the same as before. |
| [F48](#f48) | Internote 0.48.7 | `OrgTimestampTests`, with days and times that don't exist, leap days, both changes of daylight saving time, and the Gregorian year in files and names. |
| [F49](#f49) | Internote 0.48.1 | `test_release.py`, `make-appcast.sh` with a throwaway key, and the release of 0.48.1, whose online feed has the address and length of the published zip. |
| [F50](#f50) | Internote 0.48.7 | `test_package_versions.py`, and a trial with Xcode and two commits of Intertext: the tested one stays after the branch moved on, and another one is refused. The first run on GitHub is still to come. |
| [F51](#f51) | Internote 0.48.7 | `GridLayoutTests` and `Scripts/layout-gate.sh`: no broken constraints in the whole test run, from 1,771. The cause was the priority of the grids' height. The rendered tabs and popup were compared by eye. |
| [F52](#f52) | Intertext 0.23.0 | A clean build with Swift 6.2.4 and 6.4.4 has no warnings. `WorkspaceMoveTests.editsThatDontFitFailTheTest` shows that the helper still fails. |
| [F53](#f53) | Internote 0.48.4 | `NotesLibraryTests.anotherDeletedNoteAtTheSamePlaceStays` and `AppDelegateTests.aRowInTheTrashDeletesOnlyTheNoteItShows`. |
| [F54](#f54) | Internote 0.48.6 | `MentionPickerTests.onlyNamesThatNotesHaveAreOfferedElsewhere`, for order, unknown names and growth in both modes. |

These are all 54 findings. Internote 0.48.1 is the stable version since 2026-12-29 and contains Intertext 0.21.1, which itself is only published as a prerelease so far. The manual checks of December 24 succeeded. What was fixed after 0.48.1 is not released yet. No finding is open. The counts and descriptions below are those of the review.

## First actions

| Order | Work | Evidence | Completion condition |
|---|---|---|---|
| 1 | [F01](#f01) · Contested replacement | Real file exchanges | Every unverified displaced version survives. The user can retrieve the latest external bytes and local edits. |
| 2 | [F02](#f02), [F05](#f05), [F06](#f06) · Sharing and source identity | Library, parser and serialized attachment probes | No conflict, line ending or stale index entry makes a private value eligible for dispatch. |
| 3 | [F03](#f03), [F04](#f04) · Undo and pending consent | Inverse replay and asynchronous control flow | Undo restores all original restrictions. Revoked consent cannot survive a change. |
| Parallel | [F13](#f13) · Intertext history | Real editing session | Closing a document or branching after undo leaves no invalid replay in a peer. |
| Before publishing | [F49](#f49) · Sparkle retry | Offline publication fixture | Feed metadata and the hosted ZIP agree on every retry. |

Until the P0 checks pass, avoid simultaneous edits of the same file in different editors. For sensitive libraries, suspend note attachments and linked reads. A preview by itself cannot establish what will be sent. For framework clients, disable shared replay across peer closure if a fix cannot be shipped immediately. These are temporary mitigations.

## December 24 follow-up

Rechecking the 34 original Internote findings against 0.48.0 confirmed 27 fixes for the reported scenarios. Removing the Open TODOs sidebar in `f5a4f4c` retired #8. Six issues still need work despite completion of the original 15 steps. Four fit existing findings and two have new IDs. The totals below count each current finding once.

| December 24 ID | Current finding | Remaining work |
|---|---|---|
| #4 | [F01](#f01) · P0 | Preserve the latest external edit during repeated file exchanges. |
| #3 | [F09](#f09) · P1 | Make the final save result part of the quit or folder-switch decision. |
| #9 | [F53](#f53) · P1 | Reject a stale Trash action even when the replacement file also has the Trash tag. |
| #2 | [F07](#f07) · P1 | Keep a recovery record when the disk text looks identical but its bytes differ. |
| #24 | [F39](#f39) · P1 | Preserve a locked index. [F44](#f44) separately covers errors during queries and removals. |
| #28 | [F54](#f54) · P2 | Remove repeated name searches from the structured query and AI attachment pickers. |

## Work order and accountability

| Phase | Responsible component | Open IDs | P0 | P1 | P2 | P3 |
|---|---|---|---:|---:|---:|---:|
| [1 · Persistence and sharing](#phase-1) | Internote Library, Editor and AI, IntertextHost | F01–F12, [F53](#f53) | 6 | 5 | 2 | 0 |
| [2 · Editing and host contracts](#phase-2) | IntertextHost, Editor, Text and Presentation, Internote editor | F13–F24 | 1 | 7 | 4 | 0 |
| [3 · Org structure and links](#phase-3) | IntertextWorkspace, Normalize and Index, Internote Model and Links | F25–F37 | 0 | 11 | 2 | 0 |
| [4 · Index and app behavior](#phase-4) | Internote Store, Library, AI, Mentions and Printing | F38–F48, [F54](#f54) | 0 | 3 | 8 | 1 |
| [5 · Delivery and diagnostics](#phase-5) | Internote release workflows and Intertext tests | F49–F52 | 0 | 1 | 2 | 1 |
| **Total** | | **54** | **7** | **27** | **18** | **2** |

**P0** blocks the affected release because of data loss, unintended disclosure or incorrect history replay. **P1** targets the next corrective release and requires an explicit risk decision if deferred. F49 must precede a stable retry. **P2** covers bounded correctness, reliability and scale work. **P3** covers lower-impact interoperability and diagnostic cleanup. Priority reflects impact and reach. Evidence strength is recorded independently.

**Reproduced** means a local fixture, component call or build exhibited the stated behavior. Each entry limits that claim to the observation. **Traced** means the code permits the sequence and the end-to-end outcome still needs a deterministic test. For a traced item, first establish reachability. If an existing invariant prevents it, record the test and close the item without a production change.

Start with the P0s in phases 1 and 2. Run the P1 work in dependency order across phases before optional polish. Begin the offline release checks immediately. Each change should include a failing fixture, the smallest repair and a passing regression. Keep Intertext headless. Put filesystem coordination, SQLite and AppKit behavior in Internote. Record the two tested revisions together whenever a change crosses repositories.

## Scope and evidence

| Baseline | Review coverage |
|---|---|
| Internote 0.48.0 · `ad5c2362fb585761d8371451874adec2380d6af8` | 300 production Swift files and 168 test files inventoried. Reviewed capture, startup and shutdown, library and recovery, TextKit integration, metadata, sharing, AI, navigation, queries, indexing, printing, settings, documentation, build and release paths. |
| Intertext 0.21.0 · `47cc250d3ad609fe02896a3b7aa9060dcd4d737d` | 260 production Swift files across 13 targets and 108 test files inventoried. Reviewed source storage, Unicode positions, parsing and normalization, identity, resolution, links, transclusion, session history, host synchronization, presentation, package tests and benchmarks. |
| Integration | The generated Internote resolution matched the sibling Intertext revision on `develop`. KeyboardShortcuts 3.1.0 and Sparkle 2.11.1 were checked at the integration boundary. Intertext source links use the reviewed commit. Internote paths are relative to this document. |

The review followed data and control flow across these components, concentrating on failure handling and boundaries between versions of the same note. File counts describe the inventory. They do not imply equal line-by-line scrutiny of each file. Third-party internals, live provider behavior, a real Sparkle installation, notarization, full accessibility testing and a hands-on multi-OS UI pass remain outside the observed results.

| Check | Result |
|---|---|
| Internote · `./build.sh --test` | 1,049 passed, zero failed or skipped. The December 24 follow-up reran the suite at `ad5c236` on arm64 macOS 15.8.6. No new test-host crash report appeared. Strict lint, catalog and script checks passed. App coverage reported 19,597 of 19,597 lines. The earlier run’s action log contained recurring layout warnings tracked in F51. The catalog check compared 374 keys against extraction. A separate localization export remains unverified. |
| Intertext · `swift format lint --strict --recursive Sources Tests Benchmarks Package.swift` and `bash Scripts/coverage.sh` | Ran in a clean temporary archive of the reviewed revision. 820 tests in 95 suites passed. Coverage reported 8,620 of 8,620 lines and 3,642 of 3,642 regions. Two compiler warnings are tracked in F52. |
| Intertext · `swift build -c release` and `.build/release/IntertextTextBenchmark` | Passed on Apple Silicon with Swift 6.2.4. At 1 MiB, Markdown full analysis took 353.3 ms median and 365.9 ms p95. Incremental edit to presentation took 1.47 ms median and 1.55 ms p95. At 10 MiB, text insertion took 10.0 µs p95. Measure Org and AppKit separately before drawing UI conclusions. |
| Additional probes | Disposable Swift fixtures used the compiled Intertext modules and the relevant Internote source files. Tests used temporary directories, synthetic notes and local SQLite stores. Release calls were mocked. No live publication, personal notes or provider traffic were needed. |

The suites execute the covered lines. Several reproductions require a specific **order** of otherwise well-tested operations, a change in **source identity** or two individually valid representations of the same text. Retain the successful baseline and add checks that compare resultant bytes, authorization, history and rebuilt state.

## Decisions for the maintainer

| Item | Recommendation | Alternative to settle before implementation |
|---|---|---|
| F02, F04 | Withhold unresolved conflicts from AI and invalidate pending consent on any material change. | If conflicted notes must remain available, use the strictest applicable policy and show exactly which revision is involved. |
| F10, F41 | Prefer a selected excerpt to automatic whole-note expansion. Exclude Trash by default. | Explicit whole-note or Trash inclusion needs a visible choice, a manual update and tests. The current Trash exception already has a test. |
| F27, F29, F35 | Use a shared grammar and reject ambiguous destructive operations or links. | Specify the accepted imported tag forms, ID case rules and meaning of an exact ID that also parses as a search suffix. Preserve compatible existing files. |
| F13–F16, F22 | Favor explicit stale-result rejection with compatibility wrappers where safe. | Document any public API break, migration steps and the minimum compatible framework revision before updating Internote. |

<a id="phase-1"></a>

## Phase 1 · Persistence, conflicts and sharing

**Start now.** Work in two small changes first, one for replacement and recovery, the other for attachment authorization. Introduce a byte-preserving header reader for F05, then use it in F03 and phase 3. Complete F07 before F08 so that returning to base has a precise meaning. Include the draft in the final persistence barrier. Carry the displayed disk version through deletion in F53 and coordinate its tag checks with F27.

**Exit check.** Run Library, Editor, Capture and AI tests with deterministic write and prompt suspension. In a disposable library, compare all file and recovery bytes after cancellation, restart and conflict resolution. A stale sidebar action must make zero calls to the recycler. Record the full outgoing request in a fake transport. Private sentinels must be absent from titles, bodies, attributes and linked content.

<a id="f01"></a>

### F01 · P0 · Keep the newest file during a contested save

**Internote · Reproduced** · [NoteFiles.swift:188–229](../Internote/Library/NoteFiles.swift#L188-L229) · [NoteFilesTests.swift:172–218](../InternoteTests/Library/NoteFilesTests.swift#L172-L218)

The per-note queue serializes app edits. The December 24 recheck confirmed that an external writer can still interrupt rollback. To reproduce, start with `original`, save `mine`, and atomically write `foreign1`, `foreign2`, `foreign3` to the destination just before the respective real swaps. The call returned `.changed` with `foreign2`. The directory contained only `foreign2`. The third swap moved the newest bytes to the temporary path and line 224 unlinked them using a digest computed **before** that swap.

**Repair** — Stop the rollback sequence when the displaced bytes change again. Retain every unverified displaced file in recoverable storage, report the conflict and identify the recovery copy to the user. Delete a temporary file only after establishing ownership of its current contents. Preserve the existing no-clobber creation path. On volumes without atomic exchange, handle the documented check-to-rename gap explicitly. Offer a separate recovery copy when a safe replacement cannot be guaranteed.

**Regression** — Extend `replaceOld` with one, two and three atomic writers, failed rollback and unreadable displaced bytes. Assert the exact surviving bytes at every path, including recovery. After relaunch the newest foreign bytes and unsaved local edits must both be reachable.

<a id="f02"></a>

### F02 · P0 · Protect the stricter side of an unresolved conflict

**Internote · Reproduced** · [NotesLibrary.swift:86–93](../Internote/Library/NotesLibrary.swift#L86-L93) · [AttachmentCollector.swift:107–119](../Internote/AI/AttachmentCollector.swift#L107-L119) · [NoteEditorController.swift:41–46](../Internote/Editor/NoteEditorController.swift#L41-L46) · [AppDelegate.swift:783–797](../Internote/App/AppDelegate.swift#L783-L797)

Open a public file, edit locally, change its disk copy to private, then scan. The library reported a conflict, yet collecting `.note` returned a public attachment containing the edited buffer. Open documents win unconditionally in `source(of:)`. Printing reads the same one-sided policy. This probe stopped at collection.

**Repair** — Centralize a decision over the current buffer, pending conflict and applicable default. Withhold conflicted notes until resolved or require the strictest applicable policy. Keep the buffer as the content source. Reuse this decision for selections, linked reads, printing and PDF.

**Regression** — Test both directions of public/private disagreement, protected defaults and Use the File versus Keep My Edits. Assert zero private bytes at a fake HTTP client and the required private confirmation for printed output.

<a id="f03"></a>

### F03 · P0 · Undo sharing without weakening the original restriction

**Internote · Reproduced** · [NoteEditorController.swift:601–611](../Internote/Editor/NoteEditorController.swift#L601-L611) · [NoteKeywords.swift:29–38](../Internote/Model/NoteKeywords.swift#L29-L38) · [NoteSharing.swift:15–20](../Internote/Model/NoteSharing.swift#L15-L20)

A header with `private` then `public` is private. The editor records only `.last` before the setter removes duplicates. Applying the setter with `protected`, then replaying the recorded inverse in the model, returned public. The AppKit gesture was not simulated.

**Repair** — Record the inverse source replacements for all matching lines, including positions, casing and terminators. Guard the undo against intervening header changes. Restore the complete prior representation and derive effective sharing again.

**Regression** — Exercise both orders, unknown and empty values, removal and redo in an editor test. Compare header bytes after undo and verify the collector withholds the note.

<a id="f04"></a>

### F04 · P0 · Invalidate attachments before a delayed refresh or consent

**Internote · Traced** · [AIQueryController.swift:197–219](../Internote/Interface/AI/AIQueryController.swift#L197-L219) · [AIQueryController.swift:305–337](../Internote/Interface/AI/AIQueryController.swift#L305-L337) · [AIQueryController.swift:385–393](../Internote/Interface/AI/AIQueryController.swift#L385-L393) · [LinkReader.swift:121–144](../Internote/AI/LinkReader.swift#L121-L144)

`notesChanged()` waits 80 ms and then awaits collection while the old attachments and pending confirmation remain sendable. A known private change can therefore lose to Return or Allow. Linked reads also retain a pre-prompt snapshot across `await allows`. A fresh source check at collection time alone cannot cover either gap.

**Repair** — Invalidate send eligibility synchronously on note, folder and policy changes. Carry a generation and exact attachment identities across collection and consent. Before dispatch, recheck content revision, effective policy and deletion state, then require renewed consent for changes. Repeat after a link prompt.

**Regression** — Suspend collection or the prompt with a continuation. Mark the note private, press Return or Allow before refresh, then resume out of order. Assert no request carries the old attachment and no stale permission authorizes the new one.

<a id="f05"></a>

### F05 · P0 · Recognize sharing in files with CR line endings

**Internote and Intertext · Reproduced** · [NoteKeywords.swift:66–101](../Internote/Model/NoteKeywords.swift#L66-L101) · [NoteHeader.swift:8–35](../Internote/Editor/NoteHeader.swift#L8-L35) · [SourceScanner.swift:5–8](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextCore/SourceScanner.swift#L5-L8)

For `#+TITLE: Hello\r#+INTERNOTE_SHARING: private\r\rBody`, the app returned nil sharing and classified the whole input as header. LF and CRLF controls were private. A public default can therefore apply to explicitly private metadata. The framework recognizes all three terminators.

**Repair** — Use one byte-preserving line iterator shared by header readers. Treat an unreadable or ambiguous sharing declaration conservatively. Preserve original terminators on writes.

**Regression** — Parameterize header, attachment, title and first-body-edit tests across LF, CRLF, CR and mixed files, with public as the default. Verify `Body` stays visible and private.

<a id="f06"></a>

### F06 · P0 · Never mix a private title with a newer public body

**Internote · Reproduced** · [AttachmentCollector.swift:33–47](../Internote/AI/AttachmentCollector.swift#L33-L47) · [AttachmentCollector.swift:86–119](../Internote/AI/AttachmentCollector.swift#L86-L119) · [NotesLibrary.swift:78–94](../Internote/Library/NotesLibrary.swift#L78-L94) · [AIAttachment.swift:17–34](../Internote/AI/AIAttachment.swift#L17-L34)

Index a closed private note titled `before`. Replace it on disk with a public note titled `after` whose body is `new`, then collect before the watcher refreshes. The serialized attachment had title `before` and body `new`. The title can also fall back to the old first line. Group metadata and link prompts use similarly independent name lookups.

**Repair** — Derive title, body, tags and sharing together from one current source snapshot. Use a matching parsed document only when its revision or disk version agrees. Bind excerpt text to the captured revision and drop a stale selection. Revalidate group membership when the index supplied candidates.

**Regression** — Assert the complete fake request, including the title attribute, omits every value from the old private version. Repeat after changing the tag, replacing the file at the same path and changing an unsaved title.

<a id="f07"></a>

### F07 · P1 · Use exact source bytes for dirty state and disk equality

**Internote and Intertext · Reproduced** · [LiveWorkspace.swift:158–169](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextHost/LiveWorkspace.swift#L158-L169) · [LiveWorkspace+Disk.swift:32–45](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextHost/LiveWorkspace+Disk.swift#L32-L45) · [NotesLibrary.swift:499–516](../Internote/Library/NotesLibrary.swift#L499-L516) · [NoteEditorController.swift:401–403](../Internote/Editor/NoteEditorController.swift#L401-L403)

Replace `éa\u{301}` with `e\u{301}á`. UTF-8 bytes changed from `C3 A9 61 CC 81` to `65 CC 81 C3 A1`. Both have five bytes and compare equal as Swift strings. `isDirty` returned false and reporting the original disk text yielded `.unchanged`. A save can silently omit the edit. Recovery and undo matching also use semantic equality.

The December 24 follow-up reproduced the recovery failure on startup. The first byte sequence was on disk and the second was in a recovery record with no base digest. After startup and shutdown, the disk bytes were unchanged, there was no conflict and the record count fell from one to zero. The [existing recovery test](../InternoteTests/Library/NotesLibraryTests.swift#L1058-L1073) uses visibly different strings.

**Repair** — Keep the revision fast path, then use byte equality such as `utf8.elementsEqual` for source comparisons. Audit byte-indexed caches and undo reuse separately from user-facing name comparison. Compare recovered text against the actual disk bytes.

**Regression** — Verify equal-length and unequal-length canonical equivalents, byte-identical undo, and an external normalization change. Save, reopen and compare `Data`, including the recovery journal base. Repeat the two-sequence recovery fixture through launch, open, close and relaunch. Both byte sequences must survive until explicit resolution.

<a id="f08"></a>

### F08 · P1 · Settle a conflict when local edits return to the saved base

**Internote and Intertext · Reproduced** · [NotesLibrary.swift:655–670](../Internote/Library/NotesLibrary.swift#L655-L670) · [NotesLibrary.swift:708–716](../Internote/Library/NotesLibrary.swift#L708-L716) · [LiveWorkspace.swift:129–143](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextHost/LiveWorkspace.swift#L129-L143) · [LiveWorkspace+Disk.swift:40–45](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextHost/LiveWorkspace+Disk.swift#L40-L45)

Edit `Old`, replace the disk version with `New`, report the change, then remove the local edit. Dirty state became false. Save returned `.conflict(.kept)` with no recovery record. Closing the last view returned `.saved` and both the workspace and SQLite still said `Old`. The disk contained `New`.

**Repair** — Define the clean-with-conflict transition explicitly. When edits return exactly to base, adopt the newest disk copy through the normal reload and index path or retain a real conflict until resolved. Never claim `.kept` without durable state.

**Regression** — Test undo to base, last-view close, quit and restart. Wait for the recovery queue and index barrier. Compare the disk, session, conflict banner, recovery directory and rebuilt index.

<a id="f09"></a>

### F09 · P1 · Keep the final save decision valid through shutdown

**Internote · Reproduced** · [AppDelegate.swift:189–208](../Internote/App/AppDelegate.swift#L189-L208) · [AppDelegate.swift:262–285](../Internote/App/AppDelegate.swift#L262-L285) · [NotesLibrary.swift:137–143](../Internote/Library/NotesLibrary.swift#L137-L143) · [NotesLibrary.swift:635–670](../Internote/Library/NotesLibrary.swift#L635-L670)

The quit path checks `saveAll` while editors can still change, then awaits draft handling, freezes and invokes shutdown. Shutdown saves again and drops the results. Folder switching likewise checks before closing tabs. A later edit whose final save and recovery both fail can miss the decision dialog.

A library fixture completed `saveAll()` successfully, then made another edit, set the notes directory to read-only and blocked the recovery path. Shutdown returned with one recorded failure, the old text on disk and no recovery record. The test reproduced the library outcome. The timing of the AppKit quit and folder-switch paths was traced.

**Repair** — Quiesce editing, capture and folder changes before taking the final snapshot. Return and inspect the final outcomes, including the draft, before disposal. Restore editability on cancellation. Drain pending file work before the last recovery barrier.

**Regression** — Pause after a successful initial save check and introduce a late edit. Also block the first write, edit a second note, then fail both persistence paths. Quit and switch-folder tests must keep the original library usable on Cancel and require explicit consent for any newly at-risk text.

<a id="f10"></a>

### F10 · P1 · Keep selected excerpts from expanding silently

**Internote · Reproduced** · [AttachmentCollector.swift:31–65](../Internote/AI/AttachmentCollector.swift#L31-L65) · [ai-queries.org:14–22](../Docs/Manual/ai-queries.org#L14-L22) · [AttachmentCollectorTests.swift:52–55](../InternoteTests/AI/AttachmentCollectorTests.swift#L52-L55)

Select `chosen` in a public note containing `chosen\nadditional`, then attach its `#test` tag. The result contained both `chosen` and `chosen\nadditional`. A non-private excerpt never reserves its URL, so group lookup adds the full file as well. The manual describes selection-only behavior but does not settle overlap.

**Repair** — Give the explicit excerpt precedence in automatic expansion or require a visible choice to replace it with the whole note. Track group deduplication separately from intentional manual additions and compute counts after deduplication.

**Regression** — Test both source orders, two matching tags, repeated attachments and a protected excerpt. Assert the serialized body, character count and prompt correspond to the visible choice.

<a id="f53"></a>

### F53 · P1 · Reject a Trash action on a replacement file

**Internote · Reproduced** · [SidebarViewController.swift:239](../Internote/Interface/Main/SidebarViewController.swift#L239) · [AppDelegate.swift:689–703](../Internote/App/AppDelegate.swift#L689-L703) · [NotesLibrary.swift:428–442](../Internote/Library/NotesLibrary.swift#L428-L442) · [NotesLibraryTests.swift:442–475](../InternoteTests/Library/NotesLibraryTests.swift#L442-L475)

The sidebar passes a path and Trash state. The library checks for an open document and rereads the file tag, which protects a note restored elsewhere. In a disposable library, replacing a scanned note with a different note at the same path while retaining `#+FILETAGS: :@Trash:` changed the digest. The mock recycler still received one call. No file was actually recycled. This occurs even with unambiguous tag syntax, independently of [F27](#f27).

**Repair** — Include the indexed disk version in the displayed note summary. Pass that exact version through the sidebar command and check it against the current bytes in the per-note queue immediately before recycling. On mismatch, preserve the file, refresh the row and require a new action. Retain the current open-note and tag checks.

**Regression** — Delay the watcher, replace a tagged file with a different file carrying the same tag and invoke Delete on the old row. Assert zero recycler calls and unchanged replacement bytes. Repeat without the tag, with a pending edit and with a failed save. A fresh row for an unchanged tagged file must still recycle once and report recycler failures.

<a id="f11"></a>

### F11 · P2 · Surface failures to preserve file metadata

**Internote · Traced** · [NoteFiles.swift:193–203](../Internote/Library/NoteFiles.swift#L193-L203) · [NoteFiles.swift:250–254](../Internote/Library/NoteFiles.swift#L250-L254)

`copyfile` copies ACLs and extended attributes but its result is discarded. The replacement can be reported saved after only POSIX permissions and the creation date were copied.

**Repair** — Check the copy result and capture the error immediately. Distinguish unsupported metadata from an unexpected copy failure. Abort before exchange on a preservation failure and retain the original file.

**Regression** — Inject a failed copy, verify no exchange, then round-trip a real extended attribute, ACL, creation time and mode on a temporary volume that supports them.

<a id="f12"></a>

### F12 · P2 · Retire saved drafts durably and preserve unreadable ones

**Internote · Traced** · [DraftKeeper.swift:23–55](../Internote/Library/DraftKeeper.swift#L23-L55) · [CaptureController.swift:218–241](../Internote/Interface/Capture/CaptureController.swift#L218-L241) · [CaptureController.swift:257–276](../Internote/Interface/Capture/CaptureController.swift#L257-L276) · [AppDelegate.swift:392–413](../Internote/App/AppDelegate.swift#L392-L413)

A successful capture clears the UI and schedules the usual delayed draft write. A crash before it removes the previous `Draft.json` can resurrect a saved draft. A decode failure also appears identical to no draft, so a later empty save can erase the sole unreadable copy.

**Repair** — Distinguish absent, valid and unreadable drafts. Quarantine invalid data and report it. After capture, immediately enqueue generation-checked retirement behind prior writes. For crash-safe deduplication persist a capture identity and reconcile it against the created file.

**Regression** — Simulate restart after note creation and before the next timer, a new draft while clearing, and a corrupt draft followed by quit. Preserve new content and the original corrupt bytes.

<a id="phase-2"></a>

## Phase 2 · Editing sessions, host contracts and presentation

**Start F13 immediately in Intertext.** Separate history invalidation from open identity and disk acknowledgments. Implement F14 before F16. Share the opening and revision checks with the app integration for F19–F20. Keep app-specific recovery choices outside Intertext.

**Exit check.** Run the Intertext host, editor, text and presentation suites. Compare undo and redo with full snapshots and incremental results with a full parse. Resolve the repaired framework in Internote, then repeat source-mode edits, composition and external reload tests through the hosted app.

<a id="f13"></a>

### F13 · P0 · Keep shared undo and redo history contiguous

**Intertext · Reproduced** · [EditHistory.swift:47–55](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextEditor/EditHistory.swift#L47-L55) · [EditHistory.swift:69–84](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextEditor/EditHistory.swift#L69-L84) · [EditingSession+History.swift:6–35](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextEditor/EditingSession+History.swift#L6-L35)

Insert `A` in document A, then prepend `X` to A and insert `B` in B in a single transaction group. Close B, then undo A. `XA` became `A` because the older inverse deleted X. That inverse originally belonged to the insertion of A. Closing B removed the shared action from both stacks without invalidating older coordinates. In another probe, undoing a later B action and the shared action, then branching on A, left the dependent B redo runnable. This affects clients of `EditingSession`. Internote routes normal undo through AppKit.

**Repair** — Invalidate dependent history transitively on peer close, branching and budget eviction. A safe first implementation clears the affected undo prefix or redo suffix across all participating documents, preserving independent actions. Reject a replay if its expected content diverged.

**Regression** — Assert that closing B leaves `XA` intact or correctly rebases the inverse. Add A–B–C chains, redo after branching, eviction with outstanding redo, and an unrelated D. Compare against a model that stores full before/after texts.

<a id="f14"></a>

### F14 · P1 · Reject work from a previous opening of the same URL

**Intertext · Reproduced** · [LiveWorkspace.swift:71–99](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextHost/LiveWorkspace.swift#L71-L99) · [SourceDocument.swift:14–18](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextText/SourceDocument.swift#L14-L18) · [EditingSession.swift:78–94](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextEditor/EditingSession.swift#L78-L94) · [SourceRevision.swift:1–15](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextCore/SourceRevision.swift#L1-L15)

Prepare `1..<2 → X` on `ABC`, close, reopen the same URL with `DEF`, then apply the old transaction. It succeeded and produced `DXF`. Both lifetimes start at revision zero. URI and revision alone are insufficient for asynchronous clients.

**Repair** — Introduce a per-open identity, or allocate monotonically non-reused revisions per URI within the session. Bind transactions, analysis results, save completions and UI callbacks to that identity. Plan a compatible migration for public initializers.

**Regression** — Keep a transaction and pending analysis from the old opening, reopen at the same path, then deliver both. Expect stale rejection and unchanged `DEF`. Include a mixed valid/stale batch and verify atomic failure.

<a id="f15"></a>

### F15 · P1 · Reject a recovery journal belonging to another document

**Intertext · Reproduced** · [LiveWorkspace.swift:101–124](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextHost/LiveWorkspace.swift#L101-L124) · [RecoveryJournal.swift:13–48](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextHost/RecoveryJournal.swift#L13-L48)

A journal for B with base `DEF` and replacement `0..<3 → other` replayed into A with the same base. `recoveredText` correctly checks the base digest, while the host overload ignores `journal.document`. Internote normally uses its separate full-text recovery layer.

**Repair** — Validate standardized URI equality before replay and before opening the session document. If journal relocation is needed, expose it as an explicit checked operation.

**Regression** — Test same-content siblings, two empty files, an embedded base, and equivalent normalized URLs. A mismatch must leave the session and workspace unchanged.

<a id="f16"></a>

### F16 · P1 · Reject superseded save acknowledgments

**Internote and Intertext · Reproduced** · [LiveWorkspace+Disk.swift:92–111](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextHost/LiveWorkspace+Disk.swift#L92-L111) · [LiveWorkspace+Disk.swift:115–127](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextHost/LiveWorkspace+Disk.swift#L115-L127) · [NotesLibrary.swift:648–656](../Internote/Library/NotesLibrary.swift#L648-L656)

Save a request, edit again, report a different disk version and deliver the old acknowledgment again. It cleared the newer conflict. `didSave` overwrites disk state and filters the journal using only the document URL and revision. The API asks hosts to avoid some stale callbacks and Internote serializes normal saves, so the demonstrated risk is at the public host boundary.

**Repair** — Bind each request to the open identity, disk generation and a request sequence. Accept acknowledgment of an earlier text revision if only typing intervened. Return an explicit stale outcome if disk state advanced or the request was already retired.

**Regression** — Exercise old acknowledgment after conflict, duplicate completion, reverse completion order, close/reopen and edits during save. The last case must remain dirty with a replayable suffix.

<a id="f17"></a>

### F17 · P1 · Store normalized selections for redo

**Intertext · Reproduced** · [EditingSession+Commands.swift:61–78](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextEditor/EditingSession+Commands.swift#L61-L78) · [EditingSession+History.swift:23–35](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextEditor/EditingSession+History.swift#L23-L35) · [EditingSession.swift:145–169](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextEditor/EditingSession.swift#L145-L169)

Start with `test`, place carets at byte 1 and 2, delete backward, undo, redo. The initial result had `[0]`. Redo restored `[0, 0]`. Typing `x` produced `xxst`. The live view normalizes the carets but the history records the raw array.

**Repair** — Compute `let after = Self.normalized(carets)` once and use it in the view and history. Apply the same invariant to composition ranges and multi-view restoration.

**Regression** — Expect `xst` and one caret after redo. Cover touching selections, adjacent deletions at a boundary, and repeated redo with reverse selections.

<a id="f18"></a>

### F18 · P1 · Restore valid grapheme boundaries after an edit

**Intertext · Reproduced** · [EditingSession.swift:126–132](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextEditor/EditingSession.swift#L126-L132) · [EditingSession+Commands.swift:92–107](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextEditor/EditingSession+Commands.swift#L92-L107) · [TextSnapshot+Characters.swift:59–68](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextText/TextSnapshot+Characters.swift#L59-L68)

Start with `e` and a before-affinity caret at 1. Insert a combining acute at 1 via a transaction. The caret remained at 1 inside the new grapheme. `isCharacterBoundary` returned false, and Backspace left only scalar 769. Direct selection would have rejected that offset.

**Repair** — After mapping through replacements, snap affected endpoints to valid boundaries in the resulting snapshot according to affinity and selection direction. Normalize after snapping. Keep byte-level transactions legal at scalar boundaries.

**Regression** — Run with multiple views, joining marks, emoji modifiers, flags and a newly formed CRLF. Assert all normal carets are valid after commit, undo and redo, and deletion acts on whole graphemes.

<a id="f19"></a>

### F19 · P1 · Prevent a second source edit from using pre-ID coordinates

**Internote · Traced** · [NoteEditorController.swift:767–803](../Internote/Editor/NoteEditorController.swift#L767-L803) · [NoteEditorController.swift:819–837](../Internote/Editor/NoteEditorController.swift#L819-L837) · [NotesLibrary.swift:546–555](../Internote/Library/NotesLibrary.swift#L546-L555)

A first edit in source mode can insert a drawer in the session while the text storage still lacks it. `followSource(force:)` is queued for later, yet the tracker can advance immediately. A second synchronous storage callback computes its lower bound from old display text and its upper bound from the longer session. The replacement can span new metadata.

**Repair** — Track the displayed revision separately while structural edits await reconciliation. Transform queued changes through the ID insertion or arrange one synchronous mapping outside the storage callback. Validate both endpoints against the same snapshot before forming a range.

**Regression** — Drive two storage changes in the same main-actor turn on a source without an ID, including an IME-style replacement. Drain tasks, undo and save. Expect exactly one valid drawer and both edits at their intended locations.

<a id="f20"></a>

### F20 · P1 · Do not discard typing when a library update is ahead

**Internote · Traced** · [NoteEditorController.swift:722–751](../Internote/Editor/NoteEditorController.swift#L722-L751) · [NoteEditorController.swift:767–787](../Internote/Editor/NoteEditorController.swift#L767-L787) · [NotesLibrary.swift:395–409](../Internote/Library/NotesLibrary.swift#L395-L409)

On revision mismatch the delegate schedules `followSource()` and returns, losing the already accepted AppKit replacement. An open-note header change can advance the document before an awaited save announces it. A disjoint body edit in that interval should survive.

**Repair** — Apply the in-memory change to the editor before awaiting disk I/O. Map any outstanding body edit through known disjoint changes. For overlaps, preserve both texts and surface a conflict instead of replacing the edited view silently.

**Regression** — Pause a Trash or heading-ID save after the source changes, type in the body and resume. Verify exact text, caret and one-step undo. Repeat with a conflicting body replacement.

<a id="f21"></a>

### F21 · P2 · Key incremental presentation by analyzer inputs

**Intertext · Reproduced** · [DocumentAnalyzer.swift:17–34](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextPresentation/DocumentAnalyzer.swift#L17-L34) · [DocumentAnalyzer+Update.swift:26–38](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextPresentation/DocumentAnalyzer+Update.swift#L26-L38) · [PresentationTracker.swift:37–48](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextPresentation/PresentationTracker.swift#L37-L48)

Analyze six paragraphs with the default theme, append `!` to the last and update with a new analyzer whose paragraph rule is bold. For both Org and Markdown the incremental result differed from full analysis. Untouched segments still carry the old theme. The tracker also rejects another presentation at the same revision.

**Repair** — Bind reuse to an analysis identity covering theme, format and the caller’s transclusion generation. Fully analyze on identity change and let the tracker replace same-text results for a newer generation. Internote’s full-restyle path should continue to reset its tracker.

**Regression** — Compare every block, style, source origin and changed range after switching the theme or changing a transclusion target without editing the host. Include the same-revision case.

<a id="f22"></a>

### F22 · P2 · Make the incremental fallback contract enforceable

**Intertext · Reproduced** · [DocumentAnalyzer+Update.swift:7–31](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextPresentation/DocumentAnalyzer+Update.swift#L7-L31) · [ChangedRange.swift:15–36](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextPresentation/ChangedRange.swift#L15-L36)

On the same six-paragraph fixture change the first letter to `F` but supply an equal-length edit to the last letter. The update differed from full analysis in both formats. The method documents fallback when changes do not lead to the new text. The check verifies counts and lengths only. This probe intentionally supplies an inconsistent change history.

**Repair** — Have the document produce a change token tied to the previous and resulting snapshots. Use it for verified reuse. For caller-supplied arrays either validate against retained source or explicitly document a trusted-input precondition and provide a checked path.

**Regression** — Add wrong-offset, wrong-order, omitted equal-size changes and a valid chain control. Assert checked fallback or explicit rejection and retain the existing incremental performance benchmark.

<a id="f23"></a>

### F23 · P2 · Clamp external positions before integer addition

**Intertext · Traced** · [TextSnapshot+Positions.swift:68–81](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextText/TextSnapshot+Positions.swift#L68-L81)

The documented past-end behavior is clamping. In both encodings, `min(lineStart + character, end)` adds before taking the minimum. `Int.max` on a non-first line can overflow even though the clamped answer fits. No crash was induced.

**Repair** — Compute `start + min(character, end - start)` in the chosen units and preserve scalar-boundary validation.

**Regression** — Exercise a second line after an emoji with `Int.max`, a normal overshoot, a negative column and a split surrogate. Both overshoots must return line end.

<a id="f24"></a>

### F24 · P2 · Trim one complete terminator from plain text

**Intertext · Reproduced** · [Document+PlainText.swift:18–40](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextCore/Document+PlainText.swift#L18-L40) · [SourceScanner.swift:5–8](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextCore/SourceScanner.swift#L5-L8)

For both `.txt` and `.swift`, `one` followed by LF produced `one`, while CR and CRLF remained in `plainText`. Swift treats CRLF as one Character. A subsequent block separator can create a spurious blank line.

**Repair** — Use the existing line-terminator predicate on the final Character and drop exactly one complete terminator in the reader projection. Leave the source untouched.

**Regression** — Compare LF, CR, CRLF, two trailing breaks and no break in verbatim and code blocks followed by another paragraph.

<a id="phase-3"></a>

## Phase 3 · Org structure, identity and links

**Start with F25–F28** using the common line handling from phase 1. Settle the ID rules in F29 and F35 before updating serializers, navigation and AI reads. Implement target validation before async insertion. Cover language-specific preambles independently in Intertext.

**Exit check.** For each accepted edit, apply the patches, reparse both sides and resolve every affected claim. Refused plans must leave both files unchanged. Compare the library, picker, SQLite and AI results on the same fixtures. Change the derived index version if persisted interpretations change.

<a id="f25"></a>

### F25 · P1 · Keep the file drawer first when adding metadata

**Internote and Intertext · Reproduced** · [NoteKeywordLines.swift:23–52](../Internote/Model/NoteKeywordLines.swift#L23-L52) · [NoteTitle.swift:13–20](../Internote/Model/NoteTitle.swift#L13-L20) · [NoteFileTags.swift:19–27](../Internote/Model/NoteFileTags.swift#L19-L27) · [Workspace+Identity.swift:58–68](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextWorkspace/Workspace+Identity.swift#L58-L68)

For files beginning with a blank line or two spaces before `:PROPERTIES:` and containing `:ID: abc`, the framework initially resolved `abc`. Adding `#+TITLE: new` put it before the drawer. Reparsing assigned a provisional ID. Existing links stop resolving despite the original ID still appearing in the file.

**Repair** — Derive the insertion boundary from the parsed file drawer, including accepted leading whitespace and its own line ending. Reuse it for new titles, tags and sharing. Make the first-edit ID check operate on that same structure.

**Regression** — For blank-prefixed and indented drawers, add and undo each field on open and closed files. Assert exactly one stable `abc`, no provisional insertion and unchanged inbound links.

<a id="f26"></a>

### F26 · P1 · Keep literal metadata and malformed drawers out of structural edits

**Internote · Reproduced** · [NoteKeywordLines.swift:32–49](../Internote/Model/NoteKeywordLines.swift#L32-L49) · [NoteHeader.swift:18–29](../Internote/Editor/NoteHeader.swift#L18-L29) · [PrintedNote.swift:63–89](../Internote/Printing/PrintedNote.swift#L63-L89)

With `#+begin_src text`, `#+end_example`, `#+TITLE: literal`, `#+end_src` on separate lines, changing the title rewrote the literal inside the source block. An unfinished file drawer followed by text and a heading drawer hid everything through the later `:END:`. The separate print filter likewise scans until an end marker. The first two results were reproduced at model level.

**Repair** — Use parser-confirmed spans for editable metadata and complete drawers. Track the matching block name. Treat unrecognized or incomplete regions as visible source. Use the same boundaries when filtering printed output.

**Regression** — Add fixtures with mismatched and nested markers, example blocks, headings and later valid drawers. Diff raw bytes after title and Trash operations. Compare visible and printed text against the literal content.

<a id="f27"></a>

### F27 · P1 · Unify file tags used by indexing, Trash and writes

**Internote and Intertext · Reproduced** · [NoteFileTags.swift:31–44](../Internote/Model/NoteFileTags.swift#L31-L44) · [NoteRecord+Document.swift:11–21](../Internote/Model/NoteRecord+Document.swift#L11-L21) · [Normalizer+Org.swift:119–141](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextNormalize/Normalizer+Org.swift#L119-L141) · [NotesLibrary.swift:428–442](../Internote/Library/NotesLibrary.swift#L428-L442)

`#+FILETAGS: @Trash foo` appeared in All Notes, yet the app’s direct parser returned context `Trash` and tag `foo`. Intertext splits at colons while the editor splits at whitespace too. The UI can keep offering Delete while the mutation already sees the marker. The recycle check uses the latter interpretation.

**Repair** — Pick one supported grammar for imported files. Use the same tokens in the index, mutation planning, AI eligibility and final recycle check. Preserve unsupported tokens verbatim and refuse ambiguous destructive changes. Rebuild stale rows when semantics change.

**Regression** — Test colon form, whitespace form, repeated lines, literal examples, case variants, and heading-only tags. Require agreement at all call sites before Delete or Put Back succeeds.

<a id="f28"></a>

### F28 · P1 · Preserve heading identity on CRLF paste and recognize literal blocks

**Internote · Reproduced** · [HeadingDrawers.swift:155–169](../Internote/Model/HeadingDrawers.swift#L155-L169) · [MarkupTextView.swift:691–695](../Internote/Editor/MarkupTextView.swift#L691-L695) · [OrgBlocks.swift:6–8](../Internote/Model/OrgBlocks.swift#L6-L8) · [ListMarkup.swift:16–27](../Internote/Text/ListMarkup.swift#L16-L27)

`String.split(separator: "\n")` misses a CRLF grapheme. The known heading ID was stripped from an LF paste but survived its CRLF twin. After `prefix` and a CRLF source-block opener, `isInside` returned false. A second-line no-break space after `[ ]` also survived normalization.

**Repair** — Use the line iterator from phase 1 with terminator-preserving ranges. Remove only matching ID lines in recognized drawers. Check repeated IDs in the pasted batch and keep literal code untouched.

**Regression** — Run identical LF and CRLF fixtures through paste, the mention picker and capture. Assert no duplicate heading claim, no extracted mention in code, a recognized checkbox and unchanged unrelated bytes.

<a id="f29"></a>

### F29 · P1 · Resolve IDs once and reject ambiguous claims

**Internote and Intertext · Reproduced** · [NoteLinks.swift:18–44](../Internote/Library/NoteLinks.swift#L18-L44) · [NoteIndexStore.swift:241–243](../Internote/Store/NoteIndexStore.swift#L241-L243) · [DocumentIndex+Resolution.swift:39–54](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextIndex/DocumentIndex+Resolution.swift#L39-L54) · [LinkReader.swift:50–56](../Internote/AI/LinkReader.swift#L50-L56)

Two notes claiming `same` yielded `.ambiguousID` in Intertext and `a.org` from SQLite. The store uses `COLLATE NOCASE ORDER BY path LIMIT 1`. Following an ID prefers a heading, while the AI helper consults the store first. These paths can select different notes and silently choose one claimant.

**Repair** — Provide one resolver over current document, heading and fragment claims. Preserve ambiguity and verify the chosen file against current source. Treat a missing index separately from a missing target. Specify the policy for case-only differences and use it everywhere.

**Regression** — Test duplicate document IDs, document/heading collisions, case-only IDs, an unsaved ID change, and no SQLite connection. Neither navigation nor link reading may choose a different note silently.

<a id="f30"></a>

### F30 · P1 · Decline unusable heading ID insertions

**Internote and Intertext · Reproduced** · [Workspace+Linking.swift:77–92](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextWorkspace/Workspace+Linking.swift#L77-L92) · [Workspace+Identity.swift:117–124](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextWorkspace/Workspace+Identity.swift#L117-L124) · [NotesLibrary+Links.swift:44–54](../Internote/Library/NotesLibrary+Links.swift#L44-L54) · [NotesLibrary.swift:378–388](../Internote/Library/NotesLibrary.swift#L378-L388)

A heading with `:ID: bad id` or two `:ID:` properties normalizes to no usable ID. `createLink` inserted another ID into that drawer. Applying the edits and reparsing produced `.notFound` for the newly returned ID. The app can change a target file and insert a broken link.

**Repair** — Distinguish a missing ID from an invalid carrier as the document-level path already does. Refuse ambiguous or invalid carriers with a diagnostic. Check that the generated ID resolves uniquely to the intended heading before committing its link.

**Regression** — Extend link-creation tests with malformed, blank, duplicate and colliding IDs. Reparse every successful result. A failed operation must preserve both files.

<a id="f31"></a>

### F31 · P1 · Avoid retargeting a heading by visual proximity

**Internote · Traced** · [NotesLibrary+Links.swift:44–54](../Internote/Library/NotesLibrary+Links.swift#L44-L54) · [NoteHeading.swift:2–9](../Internote/Library/NoteHeading.swift#L2-L9) · [NotesLibrary.swift:395–419](../Internote/Library/NotesLibrary.swift#L395-L419)

The picker captures an ID and position but the later lookup chooses the nearest heading with the same title and level. If repeated headings move or the selected one disappears, another heading can receive the link or a new ID.

**Repair** — Bind a choice to its target file generation. Prefer a unique stable ID for an existing heading. For an unassigned heading, validate the original span and file revision or explicitly ask for reselection on change.

**Regression** — Select the second of two identically titled headings, then reorder, rename or delete it before confirmation. Verify the intended ID or a clean refusal without a file edit.

<a id="f32"></a>

### F32 · P1 · Bind pending links to their initiating note and selection

**Internote · Traced** · [AppDelegate.swift:577–593](../Internote/App/AppDelegate.swift#L577-L593) · [AppDelegate.swift:615–649](../Internote/App/AppDelegate.swift#L615-L649) · [MarkupTextView.swift:305–315](../Internote/Editor/MarkupTextView.swift#L305-L315) · [NoteTabsController.swift:163–180](../Internote/Editor/NoteTabsController.swift#L163-L180)

`insertLink` captures a reusable text view and awaits creation of the target ID. It subsequently computes the link place from the then-current selection. A tab can display another note or the capture panel can contain a new draft. Similarly, an old lookup can navigate after another action. Reassigning `linkTask` does not stop the old task.

**Repair** — Capture library identity, editor or draft generation, source revision and intended range before the await. Revalidate on completion, mapping only the expected same-note ID insertion. Suppress stale navigation and preflight the insertion before touching the target.

**Regression** — Pause the target write. Switch note, folder or draft, move the caret or start another link. No stale completion may edit or navigate the replacement document. Include a same-note link control.

<a id="f33"></a>

### F33 · P1 · Round-trip generated links and path rewrites

**Internote and Intertext · Reproduced** · [Workspace+Linking.swift:124–130](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextWorkspace/Workspace+Linking.swift#L124-L130) · [Workspace+Moving.swift:104–127](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextWorkspace/Workspace+Moving.swift#L104-L127) · [StableIdentifier.swift:3–19](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextCore/StableIdentifier.swift#L3-L19) · [LinkEdit.swift:47–54](../Internote/Editor/LinkEdit.swift#L47-L54)

An Org label `part ] end` produced zero links after parsing. A valid heading ID `hi)` yielded `[link](id:hi))` in Markdown and resolved to `.notFound`. Moving the target of `[[file:t.org][go]]` to `C::D.org` produced the wrong address and `B].org` produced no link. Internote separately changes selected brackets to parentheses.

**Repair** — Introduce format-specific serialization shared by link creation and moves. Escape only forms the matching parser decodes. Reject unrepresentable destinations before returning a plan and preserve the original selected text or explain refusal.

**Regression** — Apply the returned patches in memory, reparse and assert exactly one link with identical label and intended target. Include `]`, `)`, `::`, spaces, non-ASCII, cross-root moves and an unsupported case.

<a id="f34"></a>

### F34 · P1 · Do not insert a code ID outside the language’s comment context

**Intertext · Reproduced** · [LanguageTable+BuiltIn.swift:17–27](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextCode/LanguageTable+BuiltIn.swift#L17-L27) · [CodeHeader.swift:21–57](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextCode/CodeHeader.swift#L21-L57) · [Workspace+Linking.swift:57–75](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextWorkspace/Workspace+Linking.swift#L57-L75)

Creating a document link to `app.php` beginning `<?php` planned `// intertext-id: new` before the opening tag. This puts marker text outside PHP. The same probe put a marker before the tools-version directive in `Package.swift`. The probe inspected generated bytes only.

**Repair** — Add a language or filename-specific insertion policy. Decline automatic IDs for unsupported preambles, mixed markup and ambiguous cases. Keep the existing shebang and encoding support for safe files.

**Regression** — Exercise a PHP-only file, mixed HTML/PHP, a Swift package manifest, a normal Swift source and shebangs. Check that accepted plans preserve required preambles and round-trip the marker.

<a id="f35"></a>

### F35 · P1 · Round-trip IDs containing the search separator

**Internote and Intertext · Reproduced** · [NotesLibrary+Links.swift:30–39](../Internote/Library/NotesLibrary+Links.swift#L30-L39) · [NoteLinks.swift:18–25](../Internote/Library/NoteLinks.swift#L18-L25) · [NoteLinks.swift:54–66](../Internote/Library/NoteLinks.swift#L54-L66) · [StableIdentifier.swift:3–19](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextCore/StableIdentifier.swift#L3-L19)

A note with the unique ID `unique::id` produced `id:unique::id` via `linkTarget` and immediately yielded `.missing` through `target`. Intertext accepts colons in an ID. The app always splits at the first `::`.

**Repair** — Prefer an exact full-ID claim before parsing a suffix, define a disambiguation rule for collisions and use path fallback when needed. Apply the same parser to AI reads and navigation.

**Regression** — Round-trip document and heading IDs containing `::`, normal `id:abc::*Heading` and a collision between the long ID and a short ID plus search suffix.

<a id="f36"></a>

### F36 · P2 · Honor excerpt budgets for tables

**Intertext · Reproduced** · [Workspace+Excerpt.swift:34–79](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextWorkspace/Workspace+Excerpt.swift#L34-L79) · [Workspace+Transclusion.swift:63–71](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextWorkspace/Workspace+Transclusion.swift#L63-L71) · [intertext_software_design.md:919–925](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Docs/intertext_software_design.md#L919-L925)

An Org transclusion with `:intertext-display excerpt 2` kept the entire cell `long cell value`. The table case subtracts the full cost and returns the complete table. A short excerpt can therefore include a very large table. The design allows whole lines for code and verbatim text.

**Repair** — Choose a defined table truncation rule, for example truncate the last visible cell on a grapheme boundary and omit following rows. Avoid materializing nested expansions excluded by the remaining budget.

**Regression** — Assert the visible grapheme count for tables before and after text, wide cells, an empty cell, emoji and nested transclusions. Preserve the documented code-line exception.

<a id="f37"></a>

### F37 · P2 · Invalidate link choices when their library changes

**Internote · Traced** · [LinkController.swift:14–27](../Internote/Interface/Links/LinkController.swift#L14-L27) · [LinkController.swift:73–94](../Internote/Interface/Links/LinkController.swift#L73-L94) · [LinkController.swift:170–179](../Internote/Interface/Links/LinkController.swift#L170-L179) · [MainWindowController.swift:38–46](../Internote/Interface/Main/MainWindowController.swift#L38-L46)

A search captures a store but checks only `loadCount`. Assigning a different store leaves the counter, choices and heading state intact. A delayed Return checks only whether the panel is visible, which is also true if it closed and reopened. Old paths can be interpreted in the new library.

**Repair** — On store or presentation change, invalidate pending searches and choices, clear heading state and close or refresh. Bind the queued Return to the exact search and popup generation.

**Regression** — Hold a search, press Return, close and reopen over another folder containing the same relative path. Releasing the old search must leave the new popup and document untouched.

<a id="phase-4"></a>

## Phase 4 · Index consistency and application lifetime

**Start F38–F40 alongside phase 2.** Protect the index removal path before broadening rebuild use. Establish correctness against a fresh store before optimizing search. Reuse the phase 1 request identity for consent, Stop and saving an answer. Measure the complete picker update in F54 alongside sidebar search.

**Exit check.** Replay all open, scan, edit, close and delete orders with a controlled file watcher and index barrier. Compare the resulting rows and search output to a rebuild. Close each popup during every suspended operation. Verify bounded statement counts, responsive typing and legible PDF output.

<a id="f38"></a>

### F38 · P1 · Index the disk version consumed by opening a note

**Internote and Intertext · Reproduced** · [NotesLibrary.swift:228–236](../Internote/Library/NotesLibrary.swift#L228-L236) · [NotesLibrary.swift:485–516](../Internote/Library/NotesLibrary.swift#L485-L516) · [NoteIndexer.swift:60–85](../Internote/Store/NoteIndexer.swift#L60-L85) · [LiveWorkspace.swift:91–99](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextHost/LiveWorkspace.swift#L91-L99)

Index `b.org` as `Old`, replace its title externally with `Updated`, open it before the watcher, scan and flush. The library returned `Updated` and SQLite still returned `Old`. Opening advances the known disk version without the indexing event. Subsequent scans see matching bytes and skip the repair.

**Repair** — When opening advances the known disk version, enqueue the exact clean document and dates for that version. Keep unsaved changes and conflicted buffers separate from the disk index. Reconcile missed versions when attaching an indexer.

**Regression** — Exercise watcher first, open first, opening during the startup scan and closing immediately. After the index barrier, compare title, tags, sharing, body search and ID lookup with a fresh rebuild.

<a id="f39"></a>

### F39 · P1 · Restrict index removal to known disposable files

**Internote · Reproduced** · [NoteIndexStore.swift:25–49](../Internote/Store/NoteIndexStore.swift#L25-L49) · [NoteIndexStore.swift:53–65](../Internote/Store/NoteIndexStore.swift#L53-L65)

`try? openExisting` funnels a schema mismatch and every thrown open or check error into the same removal path. A temporary schema-7 database passed the table checks. With an exclusive lock in rollback-journal mode, a second reader returned `SQLITE_BUSY` (5). Opening the store replaced the database at the same path, confirmed by a changed file number. The index is derived and the test left Org files untouched.

A separate risk identified by inspection is that `removeItem` can recursively remove a directory occupying an expected file path in app-owned storage.

**Repair** — Classify version mismatch, confirmed corruption, absence and transient errors. Retry or surface transient failures. Verify file type and exclusive ownership before removing the index or sidecars. Report deletion errors and preserve unexpected objects.

**Regression** — Hold an exclusive lock and assert the file number and stored rows survive a second open and retry. Separately inject a permission error and place a directory with a sentinel at each expected path in a disposable fixture. Preserve all sentinels. Retain the successful old-schema rebuild test.

<a id="f40"></a>

### F40 · P1 · Make Stop settle a pending or future link prompt

**Internote · Traced** · [AIQueryController.swift:359–375](../Internote/Interface/AI/AIQueryController.swift#L359-L375) · [AIQueryController.swift:597–604](../Internote/Interface/AI/AIQueryController.swift#L597-L604) · [AIAgent.swift:14–28](../Internote/AI/AIAgent.swift#L14-L28) · [LinkReader.swift:121–166](../Internote/AI/LinkReader.swift#L121-L166)

Stop cancels the answer and resumes an already installed decision. A linked read can still be awaiting file information before `ask` installs its continuation. Cancellation in that interval can leave a late prompt waiting for another response.

**Repair** — Give each answer a run identity. Check cancellation after suspended work and before registering a prompt. Use a cancellation handler and one idempotent main-actor completion path for Stop, dismissal and a user decision. Ignore late progress and state changes.

**Regression** — Suspend just before registration, during the prompt and after consent. Stop or close, then resume the old operation. Require exactly one completion, no suspended task, no late prompt and no further provider request.

<a id="f41"></a>

### F41 · P2 · Resolve the documented Trash exception for manual attachments

**Internote · Reproduced** · [AttachmentCollector.swift:24–48](../Internote/AI/AttachmentCollector.swift#L24-L48) · [AttachmentCollector.swift:86–103](../Internote/AI/AttachmentCollector.swift#L86-L103) · [AttachmentCollectorTests.swift:73–81](../InternoteTests/AI/AttachmentCollectorTests.swift#L73-L81) · [LinkReader.swift:125–130](../Internote/AI/LinkReader.swift#L125-L130)

A public note tagged `:@Trash:` yielded one attachment both as an explicit note and as a selection. The collector comment says deleted notes stay out. An existing test intentionally permits manually opened deleted notes. Group and linked reads exclude them. The code and its documentation describe different rules.

**Repair** — Have the maintainer settle whether explicit attachment is an exception. Recommend exclusion by default with an explicit indication for deleted selections. If retained, document the exception in the popup and manual and keep the privacy check independent.

**Regression** — Test the chosen rule for selections, open notes, tag results and linked reads, including deletion after preview. Keep the existing private-note exclusions in every case.

<a id="f42"></a>

### F42 · P2 · Refresh file dates when bytes stay unchanged

**Internote · Reproduced** · [NotesLibrary.swift:228–232](../Internote/Library/NotesLibrary.swift#L228-L232) · [NoteIndexStore.swift:84–89](../Internote/Store/NoteIndexStore.swift#L84-L89) · [NoteIndexer.swift:118–127](../Internote/Store/NoteIndexer.swift#L118-L127) · [NoteIndexerTests.swift:158–177](../InternoteTests/Store/NoteIndexerTests.swift#L158-L177)

Set the modification date of an indexed file to Unix time 10000 without changing its bytes. After scan and flush the disk reported 10000 and SQLite kept the old date. Scans skip identical content and upsert independently deduplicates on disk version. Date-based ordering can diverge from a rebuild.

**Repair** — Track observed filesystem dates separately from the content digest. Update only the date columns for identical content, with a guard against a superseding disk version. Include dates in comparisons with a rebuilt index at the store’s precision.

**Regression** — Change dates both ways, replace with identical bytes and touch during an in-flight upsert. Check sidebar order, date filters, properties and the absence of unnecessary FTS writes.

<a id="f43"></a>

### F43 · P2 · Bound the prepared statement cache for structured search

**Internote · Traced** · [NoteIndexStore.swift:176–205](../Internote/Store/NoteIndexStore.swift#L176-L205) · [SQLiteConnection.swift:28–32](../Internote/Store/SQLiteConnection.swift#L28-L32) · [SQLiteConnection.swift:115–124](../Internote/Store/SQLiteConnection.swift#L115-L124)

The snippet query embeds the result row IDs in the SQL text. Each different list becomes another cached prepared statement for the connection’s lifetime. The values come from SQLite. The concern is retained memory during long sessions.

**Repair** — Use bounded batches of bound row IDs or bypass the cache for one-off SQL. Bound the general cache and finalize evictions. Preserve the existing ranking and FTS query-plan constraints, including unary plus on rowid.

**Regression** — Run 1,000 distinct result sets through one connection. Count live statements and memory after warmup. Compare ordering and snippets with the existing query for zero, 200 and unlimited matches.

<a id="f44"></a>

### F44 · P2 · Distinguish empty search results from index failures

**Internote · Traced** · [MainWindowController.swift:326–340](../Internote/Interface/Main/MainWindowController.swift#L326-L340) · [QueryController.swift:100–116](../Internote/Interface/Query/QueryController.swift#L100-L116) · [AttachmentCollector.swift:72–82](../Internote/AI/AttachmentCollector.swift#L72-L82) · [NoteIndexer.swift:136–150](../Internote/Store/NoteIndexer.swift#L136-L150) · [NoteIndexer.swift:100–109](../Internote/Store/NoteIndexer.swift#L100-L109)

Several callers erase query errors with `try?`. A failed read can look like an empty library, no matches or a smaller attachment set. The indexer’s recovery on write errors does not cover these reads. Failed deletes are also discarded, so stale hits can remain visible.

**Repair** — Represent loading, legitimate emptiness, a closed store and a failed read separately. Keep the last valid rows for the same library with a retry indicator. Report incomplete groups before dispatch. Route confirmed damage through a bounded rebuild. Queue failed removals for retry and recheck path reuse before deleting a row.

**Regression** — Inject a closed store, busy database and a read error after one successful group. Verify the UI, retry, absence of silent partial sends and a single rebuild only for confirmed damage. Fail a delete, recreate the same path and verify the new row survives retry.

<a id="f45"></a>

### F45 · P2 · Limit sidebar work during search and scans

**Internote · Traced** · [NoteIndexStore.swift:213–219](../Internote/Store/NoteIndexStore.swift#L213-L219) · [SidebarContent.swift:10–13](../Internote/Model/SidebarContent.swift#L10-L13) · [MainWindowController.swift:312–340](../Internote/Interface/Main/MainWindowController.swift#L312-L340) · [NoteIndexer.swift:118–132](../Internote/Store/NoteIndexer.swift#L118-L132)

Each reload asks for every filter’s notes, including collapsed groups. Searching repeats ranking per filter. A newer request can discard the result after the actor has already done the work. Even a skipped upsert can trigger a reload. This is a scaling risk without a measured UI latency claim.

**Repair** — Suppress change callbacks for unchanged rows. Coalesce typing before entering the actor and check cancellation between filters. Batch shared matches or load expanded groups lazily while preserving counts and the per-filter top 200.

**Regression** — Instrument statement count and input-to-display p95 on 5,000 notes with hundreds of tags. Compare collapsed and expanded groups, rapid typing and a no-op rescan. Assert per-filter ordering remains identical.

<a id="f46"></a>

### F46 · P2 · Save each AI answer once and isolate completion

**Internote · Traced** · [AIQueryController.swift:625–635](../Internote/Interface/AI/AIQueryController.swift#L625-L635) · [AIQueryController.swift:528–538](../Internote/Interface/AI/AIQueryController.swift#L528-L538) · [AppDelegate.swift:550–555](../Internote/App/AppDelegate.swift#L550-L555)

Every Save click replaces `saveTask` without guarding the previous operation. The task reads `self.text` when it runs. A late success closes the panel and a failure calls `finish` even if another answer is now active.

**Repair** — Capture the answer, library and run identity before starting the save. Disable repeat saves while pending, clear the matching operation on completion and limit feedback to that run. Preserve a failed answer for retry.

**Regression** — Double-click Save with the first write suspended. Start a different query, then complete the old save with success and failure. Assert one file with the original answer and an undisturbed new query.

<a id="f47"></a>

### F47 · P2 · Paginate an oversized print header

**Internote · Traced** · [NotePages.swift:25–46](../Internote/Printing/NotePages.swift#L25-L46) · [NotePages.swift:60–76](../Internote/Printing/NotePages.swift#L60-L76) · [PageBreaks.swift:18–34](../Internote/Printing/PageBreaks.swift#L18-L34)

The title and properties consume unbounded height on the first page. The remaining height can be nonpositive, yet the break algorithm advances at least one line. The first body line can be clipped.

**Repair** — Lay out header content within the printable rectangle, allowing it to consume multiple pages or occupy a page alone. Start the body on a new page when its first line cannot fit. Keep forward progress for a single oversized line.

**Regression** — Render a PDF with a very long title, many properties, large fonts and small paper. Verify the first and last body lines appear once, within page bounds, and that pagination terminates.

<a id="f54"></a>

### F54 · P2 · Keep query and AI mention filtering linear

**Internote · Reproduced** · [MentionPicker.swift:242–269](../Internote/Interface/Mentions/MentionPicker.swift#L242-L269) · [QueryController.swift:45](../Internote/Interface/Query/QueryController.swift#L45) · [AIQueryController.swift:85](../Internote/Interface/AI/AIQueryController.swift#L85) · [MentionPickerTests.swift:300–312](../InternoteTests/Interface/MentionPickerTests.swift#L300-L312)

The original picker now partitions names in one pass. A second filter introduced in `a128936` searches the entire names array for each matching row in structured query and AI attachment modes. An empty prefix returns all names, so this pass takes quadratic work. The existing scaling test stops at row creation.

With unique names and an empty prefix, the filter alone took median 3.35, 7.80 and 30.87 ms for 1,000, 2,000 and 4,000 names respectively over seven runs in an optimized Swift fixture. These measurements exclude AppKit layout.

**Repair** — In `.completing` and `.attaching` modes, keep only rows matching `.existing` directly. Preserve the order of prefix and substring matches and the ordinary editor’s create and hint rows.

**Regression** — Exercise the full update in both query modes with an empty prefix, a partial match and an unknown name. Verify exact order, exclusion of create and hint rows, and linear growth in filtering work as the vocabulary doubles. Check editor and capture behavior separately.

<a id="f48"></a>

### F48 · P3 · Reject impossible dates and stabilize Org date formatting

**Internote · Reproduced** · [OrgTimestamp.swift:7–20](../Internote/Model/OrgTimestamp.swift#L7-L20) · [NoteTemplate.swift:39–45](../Internote/Model/NoteTemplate.swift#L39-L45) · [NoteFileName.swift:13–17](../Internote/Model/NoteFileName.swift#L13-L17)

`[2026-02-31 Tue]` parsed as March 3 in the local calendar. Calendar construction can normalize invalid components. Using the user’s calendar for interchange also risks different year numbers across machines.

**Repair** — Validate the original year, month, day and time by round-trip in a Gregorian calendar with the intended local time zone. Share the calendar with creation timestamps and file names. Keep locale-specific presentation separate.

**Regression** — Reject February 31 and invalid times. Check leap day, a daylight-saving transition and a non-Gregorian user calendar. Verify the same ASCII filename pattern and Org year.

<a id="phase-5"></a>

## Phase 5 · Release integrity and build diagnostics

**Bring F49 forward before the next stable release.** Start with offline release fixtures. Compare the tested package revisions with the built archive before allowing publication. Fix the repeated AppKit grid conflicts, then check the action log alongside the pass count. Clean up the independent test warnings in Intertext.

**Exit check.** Rehearse initial publication, retry and partial failure locally. Prove the candidate feed verifies the exact immutable asset, including on rerun. Keep the prior feed deployable. Run both projects’ normal quality checks from clean build directories.

<a id="f49"></a>

### F49 · P1 · Generate the update feed from the exact published archive

**Internote · Reproduced** · [release.py:94–126](../.github/scripts/release.py#L94-L126) · [build.yml:124–153](../.github/workflows/build.yml#L124-L153) · [release.yml:66–100](../.github/workflows/release.yml#L66-L100) · [test_release.py:69–77](../.github/scripts/test_release.py#L69-L77)

In the offline release fixture publish the same stable version and commit for runs 42 and 43. The ZIP digests differed. The second call accepted the matching asset name and only one creation command was issued. A feed built from the second package can describe bytes different from the first asset. The publication decision was reproduced locally. The downstream mismatch was traced.

**Repair** — Carry the archive digest from packaging through publishing and feed generation. On retry use the verified existing asset for the feed, or fail before deployment on any mismatch. Preserve immutable release tags and existing branch retention rules.

**Regression** — Mock identical bytes, changed bytes with the same name, a missing asset, a changed commit and an interrupted deployment. Compare the feed length and verification result to the archive actually served. Keep the previous feed on failure.

<a id="f50"></a>

### F50 · P2 · Verify dependency identity through archive generation

**Internote · Traced** · [quality.yml:44–50](../.github/workflows/quality.yml#L44-L50) · [build.yml:43–47](../.github/workflows/build.yml#L43-L47) · [build.sh:117–142](../build.sh#L117-L142) · [build.yml:117–121](../.github/workflows/build.yml#L117-L121)

Intertext follows `develop`. Passing a resolution file between jobs records intent, but there is no final comparison of all resolved revisions and actual checkouts after project regeneration and archiving. A drifted build could ship code that missed the quality run.

**Repair** — Keep branch tracking for development. Record the tested identities and revisions, use the same resolution for packaging and compare the resulting pins and checkouts to that record. Store the manifest alongside the archive.

**Regression** — Use two local Intertext commits. Advance the branch between jobs and regenerate the project. Require either the tested revision in the archive or an explicit failure before publication. Include unchanged pins as a control.

<a id="f51"></a>

### F51 · P2 · Remove recurring AppKit grid constraint conflicts

**Internote · Reproduced** · [SettingsLayout.swift:34–48](../Internote/Interface/Settings/SettingsLayout.swift#L34-L48) · [GeneralSettingsViewController.swift:49–58](../Internote/Interface/Settings/GeneralSettingsViewController.swift#L49-L58) · [AISettingsViewController.swift:62–100](../Internote/Interface/Settings/AISettingsViewController.swift#L62-L100) · [PropertiesController.swift:53–62](../Internote/Interface/Properties/PropertiesController.swift#L53-L62) · [PropertiesController.swift:97–105](../Internote/Interface/Properties/PropertiesController.swift#L97-L105) · [AISettingsViewControllerTests.swift:210–214](../InternoteTests/Interface/AISettingsViewControllerTests.swift#L210-L214)

The passing macOS 15.8.6 action log contains 1,420 `test runtime issue warning` records across eight test files, all reporting conflicting constraints. These are repeated reports of a few patterns. AppKit breaks `GridView.top_containment` when row sizing and first-baseline alignment compete for controls including the shortcut recorder, popups, a stack and the mention bar. Visible clipping was not verified.

**Repair** — Reproduce one row per control type. Keep first-baseline alignment for compatible text rows and center mixed controls vertically with row-specific placement or a baseline-providing wrapper. Check the hidden-row and padding transitions in both grids. Once clean, report new constraint warnings in CI.

**Regression** — Open every settings pane and the Properties popup at all supported text sizes, toggling rows and resizing. Inspect `xcrun xcresulttool get log --path .build/TestResults.xcresult --type action` and count warning objects by type and title once each. Require zero recurring conflicts and check keyboard focus and layout visually.

<a id="f52"></a>

### F52 · P3 · Remove ambiguous nested test macro diagnostics

**Intertext · Reproduced** · [WorkspaceLinkingTests.swift:79](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Tests/IntertextWorkspaceTests/WorkspaceLinkingTests.swift#L79) · [WorkspaceMoveTests.swift:57](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Tests/IntertextWorkspaceTests/WorkspaceMoveTests.swift#L57) · [SourceEdit.swift:17–26](https://github.com/heikopanjas/intertext/blob/47cc250d3ad609fe02896a3b7aa9060dcd4d737d/Sources/IntertextCore/SourceEdit.swift#L17-L26)

The Swift 6.2.4 coverage build reported two redundant `#require` warnings around nested optional extraction in the edit-application helpers. `applied(to:)` can itself fail. Removing its check blindly would weaken the test.

**Repair** — Split input lookup and edit application into separate statements. Require the input and then a nonoptional `String` result before assigning it into the dictionary. Check the diagnostics on the supported toolchain.

**Regression** — Build the tests from a clean directory, confirm both warnings disappear and verify that a missing input and an invalid edit still fail the helper.

## Regression strategy and handoff

### First three fixtures to land

1. **F01 in `InternoteTests/Library/NoteFilesTests.swift`.** Extend the two-writer test with an atomic destination write immediately before each actual exchange. Log the destination and temporary file after each step. The current three-exchange run shows why a check on the temporary path expires as soon as the names change.

   | Exchange | Destination after swap | Temporary after swap |
   |---|---|---|
   | 1 | `mine` | `foreign1` |
   | 2 | `foreign1` | `foreign2` |
   | 3 | `foreign2` | `foreign3` |

   Today cleanup deletes the last column of row 3. Assert that the newest injected version is retrievable at its original path or an explicitly reported recovery location. Allow a safer implementation to stop after fewer exchanges. Test fallback and failed preservation separately.

2. **F02, F04 and F06 in the collector and AI controller tests.** Give the old private title, the new body and the selected excerpt distinct sentinel strings. Use a controllable collector and fake transport. Suspend after lookup, after preview and during consent in three independent cases. Change the file or policy, release the suspended work and inspect the whole request. For a revoked note, accept cancellation or a newly authorized request that contains none of its old values. Drive this through equivalent main-actor turns without timing sleeps.

3. **F13 in Intertext editor history tests.** Model each group with the complete before and after text of its participants. Generate short sequences of insert, group, undo, redo, close, reopen and branch. Replay from the same seed. Compare document bytes and available actions after every step. Include the two-document counterexample in F13 as a permanent, named test even if randomized checks pass.

### Manual checks carried forward from December 24

The maintainer ran them on 2026-12-29 with 0.48.1 and disposable notes. All succeeded.

- [x] Use VoiceOver to identify the active tab, select another tab and close it.
- [x] Make the notes folder read-only after opening a note. Edit it and try Quit and Change Folder. Verify Cancel and the explicit proceed action in separate runs, including a failed recovery write.
- [x] Relaunch with a pending conflict. Verify the tab opens with its banner and both texts remain available.
- [x] Save and reopen on a network share or exFAT volume without atomic exchange support. Verify the fallback and retain both versions after a competing edit.

### Cross-repository completion checklist

- [ ] Keep a failing regression for each confirmed issue in the repository owning the behavior. Record the reason and test evidence for any item closed as unreachable or intentional.
- [ ] For changes to public framework contracts, document compatibility and update the host together. Run the Intertext lint, coverage and release benchmark commands above. Check performance on identical fixtures and add representative Org notes.
- [ ] Resolve the intended Intertext revision through XcodeGen and check the actual checkout. Run `./build.sh --test` in Internote, examine the result bundle and check for new hosted-app crash reports. Keep generated projects, packages and build products out of version control.
- [ ] Rebuild the derived index once on a version change. Compare it with the original Org corpus, including unreadable files, duplicate IDs, CRLF and Trash. Verify opening and closing an untouched note leaves its bytes and modification date unchanged.
- [ ] On the oldest supported macOS and the current CI macOS, use disposable notes to test capture, undo, IME composition, tab and library switching, prompt dismissal, keyboard and VoiceOver access, quit cancellation, PDF export and recovery after forced termination.
- [ ] Rehearse rollback with copies. Preserve journals, drafts and all displaced files. Replace only the derived index when its schema is incompatible. If an archive or feed check fails, keep the previous verified feed published and investigate the candidate offline.
- [ ] Update manuals and project guidance when decisions are adopted. Link each closed item to its regression and tested commits. Obtain maintainer review before release.
