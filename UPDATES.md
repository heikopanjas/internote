# Recent Updates & Decisions

This file is the append-only log of project decisions and notable changes, maintained by coding agents following the `recent-updates` skill. Everything below the marker line is user-owned history: slopctl never overwrites it during init or merge.

<!-- {changelog} -->

### 2026-12-30 (v0.48.11, going back to an older version)

- checked the last open item of the review: the released apps 0.13.3, 0.26.2, 0.29.2, 0.34.0, 0.41.0, 0.48.0, 0.48.1 and 0.48.8 were each started on what 0.48.9 left behind after a session that ended in the middle of its work, and then 0.48.9 on what they left. all quit normally, and nothing but the index was replaced
- the state had made-up notes, one of them with another encoding and two with a byte order mark, four unsaved texts (one for a changed file, one for a missing one), a displaced file, a draft that can't be read, a current draft, the index and settings. each app ran as a copy with its own bundle id and home folder, without access to the real data or the network, on macos 15
- unsaved texts were saved or stayed as conflicts, as they should. displaced files and settings were kept, and the index went to the older version's and back to 9
- an older version does less, but loses nothing: before 0.48.0 the draft isn't shown and waits in its file, 0.48.0 and 0.48.1 show a draft again that had just become a note, and before 0.48.9 an unsaved text of a file with a byte order mark becomes a conflict
- the specification says what keeps it that way
- the plan of the review is deleted, since nothing is left in it. the whole review stays in git: `git show "2b1714e:Docs/Internote and Intertext review and fix plan.md"`
- each run of the tests left empty settings files in `~/Library/Preferences`, 794 by now. the tests keep theirs in a temporary folder that goes away (`TemporaryUserDefaults`), and the old files are removed
- version bump: 0.48.10 to 0.48.11 (PATCH - docs and tests)

### 2026-12-30 (v0.48.10, a software specification)

- the maintainer asked for a smaller `AGENTS.md`: it had 114 kb, and codex reads 32 kib at most and leaves out the rest. it has 23 kb now
- "development guidelines" and "build and release" mixed rules for agents with descriptions of the app. the descriptions are in `Docs/Internote software specification.md`, 140 entries word for word (three got a missing period), in 15 sections by area
- `AGENTS.md` keeps the rules for every change in short form, and a table that says which section to read before changing what
- new decisions about a part of the app go into the specification, so `AGENTS.md` doesn't grow back. `./build.sh --test` fails when it is larger than 32 kib
- the readme and the plans point to the specification
- decided by the maintainer: files managed by slopctl stay unchanged, except `AGENTS.md` and `UPDATES.md`, since slopctl relies on it
- version bump: 0.48.9 to 0.48.10 (PATCH - docs and a check in the build)

### 2026-12-30 (v0.48.9, difficult notes and a plan that looks ahead)

- the plan of the review only has what is still to do. all 54 findings are out of it, after each piece of evidence it named was looked up in the tests and each number in this log; the full text stays in git
- decided by the maintainer: plans look into the future and releases are a thing of the past, so a plan says nothing about versions that were published
- the maintainer did the checks by hand, all of them done: everyday use on macos 15 and 26, keyboard and voiceover in the popups and the settings, and an update through sparkle in an installed copy
- new tests say which error difficult notes have to cause: files that can't be read, ids that are used twice, line ends of other systems, deleted notes and all of it together (`DifficultNotesTests`). they found three bugs:
  - a byte order mark at the start of a file hid its id, title and tags, and the first edit would have put a second id in front of it. it is no part of the text anymore, as in emacs, and stays in the file. the index has version 9 and is rebuilt once
  - a link to a heading whose id is in the note twice failed without a message
  - a file outside the notes folder was refused with an error of intertext, and the step that moves a file to the system's trash didn't look. nothing in the app leads there
- measured, from a keystroke in the search field to the list in the window, with 5,000 notes and 400 tags in an optimized build: 250 ms at most, when 14,000 rows open. 100 ms of it are the wait for more letters, 25 ms reading, 90 ms making the rows
- org was measured in intertext 0.23.1: it is 10 to 25% faster than markdown
- left in the plan is one item, going back to an older version
- one more was cleared on the way: the localization export has exactly the 393 strings of the catalog
- a broken layout constraint fails the run on github too. before, it was only reported there, but the first runs on macos 26 had none
- version bump: 0.48.8 to 0.48.9 (PATCH - bug fixes, build script and docs)

### 2026-12-30 (v0.48.8, words that were taken back)

- fixed a bug of 0.48.6 that the first run on github found: when words typed during a save were taken back and the watcher told about the saved file right then, the search index got the words that aren't in the file, and kept them until the note changed again. the files were never affected, and no build with it was published
- the test that failed there only sometimes gets into that order; a new one always does
- the run also showed no broken layout constraints on macos 26
- version bump: 0.48.7 to 0.48.8 (PATCH - bug fix)

### 2026-12-30 (v0.48.7, layout, printing, dates and packages)

- the last findings of the review of 2026-12-29: f47, f48, f50 and f51
- f51: the 1,771 layout warnings of a test run had one cause, a grid that kept its height with the highest priority. it showed too: labels stood 1.5 points below the text of their menus, and the field for the shortcut was too flat. lining rows up by their middle, as the review proposed, was tried first and dropped, since it only hid the cause
- f51: `./build.sh --test` fails for broken constraints now. on github they are only reported, until a run there has shown that they are gone on its macos too
- f47: a title or properties that are too long for the first page go on on the next one. before, they ran off the paper and the first line of the text was lost
- f48: a day or time that doesn't exist, such as february 31, is no date anymore, and dates in files are gregorian whatever calendar the mac has. whether a day exists is checked without a time zone, as a note can come from a place where the skipped hour of spring exists
- f50: a release is only built with the packages that were tested. checked with two commits of intertext: a branch that moves on between the jobs changes nothing, and a build that took the newer one is refused
- version bump: 0.48.6 to 0.48.7 (PATCH - bug fixes)

### 2026-12-30 (v0.48.6, index and search)

- findings f42 to f45 and f54 of the review of 2026-12-29
- f44: a search or list that can't read the index says so and can be tried again, instead of looking empty. the sidebar keeps its notes meanwhile, and an ai query isn't sent while the notes of a context or tag couldn't be looked for. decided so because a message in the popup alone could be missed, and the user counts on those notes
- f44: damage is noticed by reads too and repaired once, only after the tables were checked: sqlite uses the same code for a wrong statement. notes that couldn't be stored or removed are tried again without waiting for the next change
- f42: new dates of a file whose text stayed the same, as after a sync or a restored backup, reach the list
- f45: the sidebar reads one list instead of one for each entry. measured with 5,000 notes and 400 tags in a debug build: 0.8 to 1.1 s before, about 50 ms now. a load for an outdated text is cancelled, and notes that didn't change load nothing anymore
- f43: the row numbers of a structured query are one bound value, and at most 64 prepared statements are kept
- f54: the picker of queries and ai messages leaves out new names directly instead of searching all names for each row
- notes of the same second are sorted by path now; their order depended on when they were indexed
- version bump: 0.48.5 to 0.48.6 (PATCH - bug fixes)

### 2026-12-30 (v0.48.5, drafts, metadata and answers)

- findings f11, f12, f37, f41 and f46 of the review of 2026-12-29
- f11: a save that can't copy the access rights and extended attributes of a note, such as finder tags, fails and leaves the file as it is. before, they were lost without a word. checked first: attributes the system protects copy without an error, so no note becomes impossible to save
- f12: a saved draft is gone from its file at once, and its record names the note it becomes, so a crash in between doesn't bring it back as a second note. a draft file that can't be read is kept aside and named in a message, instead of being overwritten by the next draft
- f37: changing the notes folder closes the link popup, and return counts only for the search it was pressed in
- f41: a note in the trash never goes along with an ai query, also when it is open or was selected, and the popup says so. the review recommended this: nobody expects a deleted note to be sent, and links to one were refused already
- f46: an answer is saved once, and the end of a save no longer closes or changes the popup for another question. an answer that couldn't be saved and was replaced meanwhile can be copied from the message
- version bump: 0.48.4 to 0.48.5 (PATCH - bug fixes)

### 2026-12-30 (v0.48.4, all p1 findings of the review)

- fixed the remaining p1 findings of the review of 2026-12-29: f10, f19, f20, f25 to f33, f35, f38 to f40 and f53. f14 to f18 and f34 are in intertext 0.22.0, which this version needs, with parts of f27, f30 and f33
- drawers, blocks and tags (f25 to f28): one reader each for the file drawer, blocks and file tags. a new title or tag no longer goes above a drawer that comes after blank lines, a title in a source block is left alone, a broken drawer shows instead of hiding text, `#+FILETAGS: @Trash foo` means the same to the index, the trash and a model, and pasted headings lose a known id with any line ending
- links (f29 to f33, f35): an id that several notes or headings have leads nowhere, with a message, since any choice could be the wrong note. ids are found without sqlite now. headings are never found by their place anymore, a link that waits for an id goes in only where it was asked for, and labels and paths are written so that org reads the same
- typing (f19, f20): what is typed while the source is ahead of the text goes to its place in the new source, and never is dropped. where both changed the same words, both stay and a notice says so
- index (f38, f39): opening a note tells the index about its file. a locked index stays, instead of being deleted and rebuilt, and nothing but the index's own files is ever removed. new: a message when the index can't be opened, since an empty list looked as if the notes were gone
- ai (f10, f40): a selection stays one when a context or tag of its note is added, and after stop no question about a link comes anymore
- trash (f53): the system's trash gets only the version of a note the list showed
- the index has version 8 and is rebuilt once, because file tags are read differently
- two tests of printing changed: they expected that any end closes a block and that a broken drawer is left out, which is what f26 is about
- version bump: 0.48.3 to 0.48.4 (PATCH - bug fixes)

### 2026-12-30 (v0.48.3, closing the library)

- fixed f09 of the review: quitting and changing the notes folder decided after one save, and an edit that came in while they waited for the draft, a question or the tabs could be lost without a word when neither the note nor its recovery record could be written
- the library now closes itself: it saves and asks until every open note is saved or has the text that was agreed to, and takes no more changes from that moment on. a check in the app alone could not do that, since changes also come from the disk, checkboxes and the sidebar
- editing is off from the first decision on, in the tabs and in the new note panel, and comes back with cancel. undo changed a frozen note before
- the draft is kept before the notes are saved now, so the library is the last thing that is decided
- found by a test: a recovery record that was planned before a save could still be written after shutting down, where the next library reads it
- version bump: 0.48.2 to 0.48.3 (PATCH - bug fix)

### 2026-12-30 (v0.48.2, exact bytes and conflicts without edits)

- fixed f07 and f08 of the review, both with intertext 0.21.2, which this version needs
- f07: a text that only differs in how its characters are spelled, such as é as one scalar or as two, counted as the same. such an edit wasn't saved, and a recovery record with one was deleted. sources are compared by their bytes now
- the undo history behind the source view is only used again for the same bytes. the check whether the text shows the source compares bytes too, though the revisions kept it right before
- f08: when the edits are taken back during a conflict, the note takes the file's text with the next save, on closing, and on quitting. before, the note and the index kept the old text and the bar stayed. this is the first of the two ways the review names, since there is nothing left to choose
- left over from f05: the first text below a header that ends with a cr got a newline too many
- version bump: 0.48.1 to 0.48.2 (PATCH - bug fixes)

### 2026-12-29 (v0.48.1, release and manual checks 23:56)

- 0.48.1 is released. the new check of the sparkle feed passed in its first run on github, and the online feed fits the published zip
- the maintainer ran the four manual checks left from december 24: voiceover, a read-only folder, a pending conflict after a relaunch, and a volume without atomic exchange. all succeeded
- the review plan has both, so only its 46 other findings are open

### 2026-12-29 (v0.48.1, release blocking findings 23:20)

- fixed the findings that hold a release: f01 to f06 and f49 here, f13 in intertext 0.21.1
- f01: a save that another app interrupts more than once deleted the newest version. now only a file whose content is known is deleted, and any other version is kept in recovery/displaced and shown to the user
- found while testing f01 on real volumes: fat reports a successful exchange of names but replaces the file, and exfat had no way to create a note. the volume is asked what it can do, and both work now
- f02: while a note and its file differ, the stricter sharing counts for ai queries, linked notes, printing and pdf, and ai queries leave the note out. this is the recommendation of the review
- f03: undoing a change of the sharing brings back all lines byte for byte. before, only the last one came back, which could be less strict
- f04: a change stops sending at once and not only when the notes were found again, the notes are looked at once more right before sending, and a linked note is read again after the user agreed
- f05: headers are read by one reader for lf, crlf and cr. also a byte order mark or an odd separator no longer hides that a note is private
- f06: title, text, tags and sharing of an attachment come from one source, and a selection goes along only while its text is still there
- f49: the feed is deployed only for the exact file that is published
- not checked: a real run of the workflows on github, and the manual checks listed in the review
- version bump: 0.48.0 to 0.48.1 (PATCH - bug fixes)

### 2026-12-29 (v0.48.0, consolidated code review 22:28)

- merged the six remaining december 24 issues into the internote and intertext review and removed the superseded plans and verification report
- four issues had entries already. the stale trash action and slow query pickers bring the total to 54 open findings
- one report now keeps the evidence, repair steps and outstanding manual checks together

### 2026-12-29 (v0.48.0, link field 19:13)

- wish of the maintainer: command l opens a field, like the one for structured queries, that finds notes while typing and makes a link at the caret. also from the format menu, and in the new note panel
- return links to the selected note and tab shows its headings. a web address, also without https, comes first in the list. a selection becomes the text of the link, and a link that is there gets another target
- decisions by the maintainer: the field opens at the caret, and links name notes by id. a note without one is linked by its file name and stays as it is; a heading gets an id with the first link to it
- the popup opens above the line when there is no room below it, and keeps its height there, so the field doesn't move while typing
- links made this way were followed with org 9.8.7 in emacs
- the list of the structured query is a view of its own now, which both popups share
- forty-sixth step of the features implementation plan, which finishes its part n
- version bump: 0.47.1 to 0.48.0 (minor - new feature)

### 2026-12-29 (v0.47.1, undo after a look at the source 18:59)

- fixed: a look at the source emptied the undo history of the note, as the maintainer found while checking a pasted heading there. the note and its source now each keep their own, and it comes back as long as nothing changed in between
- after an edit in the other view it starts over as before, since the steps wouldn't fit the text
- version bump: 0.47.0 to 0.47.1 (patch - bug fix)

### 2026-12-29 (v0.47.0, drawers below headings 18:49)

- the property drawer below a heading, or below its planning line, doesn't show in the note anymore, only in the source. links to headings will write ids there, and notes from org-roam are full of them
- a drawer stays right below its heading, whatever is typed or deleted beside it, and goes only with it. return at the end of a heading goes on below the drawer. one without a heading shows as text, so nothing gets lost out of sight
- a pasted copy of a heading has no id when the original is still there, since a link couldn't tell the two apart. what was cut and pasted keeps it
- the space around headings is the same with a drawer and without, and a heading with only a drawer has nothing to fold
- fixed: return at the start of a heading's text left the star on a line of its own; the new line now goes above the heading, as it was meant to
- found on the way: letters typed into a heading of a very long note take intertext 0.1 s in a debug build, with or without drawers
- forty-fifth step of the features implementation plan
- version bump: 0.46.0 to 0.47.0 (minor - new feature)

### 2026-12-29 (v0.46.0, links to headings 18:30)

- links to a heading open the note there, with the heading at the top and nothing folded over it. until now they opened the note at its start or did nothing, though existing org files have them
- it finds what org finds: the text of a heading, a custom id, a name, a target in angle brackets, a heading's own id, and all of these after the id of a note, which emacs writes since org 9.7. as in org, capital letters, counters, and priorities make no difference
- links within a note work too, and back and forward go through the places in it
- decision by the maintainer: when the target is gone, a short message over the text says so, and the note opens at its start as far as the link names one
- a file link to a note that doesn't exist now gets the message too, instead of an empty tab
- for ai models a link to a heading counts as one to its note, so a private note stays closed
- forty-fourth step of the features implementation plan
- version bump: 0.45.0 to 0.46.0 (minor - new feature)

### 2026-12-29 (v0.45.0, shortcuts for lists 18:10)

- wish of the maintainer: shortcuts for list items and checkboxes. option command l turns lines into list items and shift command l into checkboxes, also from the format menu, in notes, their source, and the new note panel
- decision by the maintainer: a line with text turns into an item, and the same key turns it back. several selected lines change together
- decision by the maintainer: command i stays italic and shift command i the ai query, so the lists got other keys. shift command l is the checklist in apple notes too
- in the new note panel command l made a checklist item until now; it is free for links, which come next
- headings, tables, keywords, and the text of blocks stay as they are, and so does an item that org would read as something else without its bullet
- forty-third step of the features implementation plan, in its new part n
- version bump: 0.44.1 to 0.45.0 (minor - new feature)

### 2026-12-29 (v0.44.1, drafts survive quitting 17:47)

- the draft in the new note panel was lost when internote quit, without a warning. it is now kept in a file with its title, text, contexts, tags, and sharing, at most a second behind the typing, so it also survives a crash
- the panel shows it the next time it opens, as after escape; saving the note or emptying the panel removes the file
- if the draft can't be kept, quitting asks first
- decision by the maintainer: example blocks have to show as existing org files mean them, and are done together with 7.3, which gives code blocks their look
- version bump: 0.44.0 to 0.44.1 (patch - bug fix)

### 2026-12-29 (v0.44.0, no lines about stale files 17:29)

- build.sh leaves out what xcode says about stale files: tests and debug builds go to different folders, and each build named every file of the other one, more than a hundred lines that hid real warnings
- everything else xcode says stays, and a build that fails still fails, which was tried with a stand-in for xcodebuild
- no version bump: the app is the same

### 2026-12-29 (v0.44.0, practice note 17:22)

- help > create practice note makes a note with a checklist, headings to fold, formats, a table, a tag to type, and a link, and says what to try with each
- decision by the maintainer: only on request, never at the first start, so nobody finds a note they didn't ask for
- it is an ordinary note, made like any new one. choosing the item again makes another one and leaves the first alone
- its text is practice.org beside the pages of the manual, whose first steps mention it
- forty-second step of the features implementation plan, which finishes its part m
- version bump: 0.43.1 to 0.44.0 (minor - new feature)

### 2026-12-29 (v0.43.1, margin of the title in the manual 17:18)

- the title of a page had no margin when the lines are longer than the help window is wide, as the maintainer saw. it follows the margin of the text, but was told only about changes, and the first one came too early
- version bump: 0.43.0 to 0.43.1 (patch - bug fix)

### 2026-12-29 (v0.43.0, manual in the app 17:11)

- help > internote help, command ?, opens a manual of 14 short pages with links between them. the pages are org files in docs/manual, which the app ships, so they work offline, fit the installed version, and can be read on github too
- decision by the maintainer: a window of its own, only to read. the pages never get into the notes folder, where they would show up in searches, counts, and ai queries and get out of date
- the window has the title bar of the other windows with contents, back, and forward, follows the settings for typography and paper, and opens before a notes folder is chosen. command f searches the page
- its text has no hidden markup, like a printed note, so a search doesn't find what doesn't show
- tests follow every link and compare the page with the shortcuts with the menus, so neither can fall behind
- found on the way: intertext doesn't know example blocks and reads their text as org, also in notes. the manual uses source blocks for its examples
- fortieth and forty-first step of the features implementation plan
- version bump: 0.42.1 to 0.43.0 (minor - new feature)

### 2026-12-29 (v0.42.1, title bar of the new note panel 16:45)

- wish of the maintainer: the new note panel has the same title bar as the main window, in height, color, hairline, and the places of its buttons, instead of the lower one of the system
- the name new note stays, in the middle and in the font of the tabs
- on white paper the rows around the draft have the color of the title bar too, instead of the darker gray of system windows; the other papers had that already
- both title bars share one class now, so they can't drift apart
- version bump: 0.42.0 to 0.42.1 (patch - another look)

### 2026-12-29 (v0.42.0, back and forward 16:39)

- a link in a note replaced the note in the tab, or brought another tab to the front, and there was no way back; the first note then opened at its top. the maintainer noticed it while planning the manual, which teaches people to follow links
- each tab now has a history, with two arrows before the tabs and back and forward in the view menu, command [ and command ]. a note comes back with its caret, its place on the screen, and its folds
- decisions by the maintainer: this comes before the manual, the arrows are always there and dimmed without a step, and every note shown in a tab is a step, not only links
- after a link to a note in another tab, back returns to the first tab
- command click opens a link in a new tab, as it does in the sidebar
- the sidebar now also marks the note a link opened in the same tab
- undo doesn't come back with a note, since leaving it saves and closes it, and the history ends with the tab
- the tabs start 60 points further right to make room for the arrows
- thirty-ninth step of the features implementation plan, the first of its new part m
- version bump: 0.41.0 to 0.42.0 (minor - new feature)

### 2026-12-29 (v0.41.0, readme after the release 16:21)

- the readme was compared with the app after the release of 0.41.0; nothing in it was wrong, but three things were missing
- it now says that a deleted note stays in the folder with the tag trash and can be put back, since people expect the file to be gone, and that deleting it again there moves the file to the trash of the mac
- it names the menu item for the pdf export, which has no shortcut, and says beside the sharing that private notes also ask before they are printed or exported
- no version bump: only documentation

### 2026-12-29 (v0.41.0, printing and pdf export 14:19)

- file > print with command p, and file > export as pdf, for the note of the active tab with its latest edits, in the font and the spacings of the typography settings
- decision by the maintainer: the title and the line of the note header are on the first page, without the sharing, the title is small on the others, and every page has its number
- decision by the maintainer: a private note asks each time before it is printed or exported
- a heading stays with the two lines after it, and no single line of a paragraph is left alone on a page
- a pdf has real text with its fonts, and no hidden markup, link targets, ids, or comments that could be copied out of it by accident; web links can be clicked
- the app makes the pages itself, since the text system in use has none and the older one is ruled out. a trial showed first that it works; only checkboxes needed another way of drawing
- thirty-seventh and thirty-eighth step of the features implementation plan, which finishes its part l
- version bump: 0.40.2 to 0.41.0 (minor - new feature)

### 2026-12-29 (v0.40.2, eggshell paper 14:08)

- wish of the maintainer: a sixth paper tone, eggshell, with #f8f6f0 for the page, between white and ivory. the title bar, the tabs, and the sidebar have matching steps of it
- version bump: 0.40.1 to 0.40.2 (patch - one more color)

### 2026-12-29 (v0.40.1, blue paper 14:07)

- wish of the maintainer: a fifth paper tone, blue, with #e7eefd for the page. the title bar, the tabs, and the sidebar have matching steps of it, as in the other tones
- version bump: 0.40.0 to 0.40.1 (patch - one more color)

### 2026-12-29 (v0.40.0, paper tones and text contrast 13:45)

- a new tab paper in the settings: white, ivory, sepia, or gray, and how dark the text is, with a small window as a preview
- decision by the maintainer: one tone for the whole window, or one each for page, title bar, and sidebar. single areas start from the tone the window had
- white is exactly the look before, so the title bar still matches rex
- decision by the maintainer: there is no dark mode. the app is now always light; until now it followed a dark system, which would have put white text on tinted paper. the dark colors are gone from the code
- ordinary text keeps a contrast of at least 7 to 1 on every tone, which a test checks
- thirty-sixth step of the features implementation plan
- version bump: 0.39.0 to 0.40.0 (minor - new feature)

### 2026-12-29 (v0.39.0, typography presets 13:36)

- a menu preset at the top of the typography tab with standard, book, modern, and compact, each a font with size, figures, spacings, alignment, and line length that fit each other. good defaults do more for most people than many controls
- decision by the maintainer: these four. bullets and checkboxes stay as chosen, and any other change shows custom
- book has compact line spacing instead of the planned relaxed one, since iowan old style brings much space between its lines already and looked double-spaced
- decisions by the maintainer for the next steps: paper tones for the whole window or for page, title bar, and sidebar on their own; no dark mode; printed pages with title and header line; private notes ask before they are printed
- thirty-fifth step of the features implementation plan, in its new part l
- version bump: 0.38.3 to 0.39.0 (minor - new feature)

### 2026-12-29 (v0.38.3, no text without a note 13:15)

- wish of the maintainer: without an open note the window no longer says no note selected, neither without tabs nor in an empty tab. a note that can't be opened still says why
- the popup for properties keeps the text, since it would be empty without a note
- version bump: 0.38.2 to 0.38.3 (patch - a text removed)

### 2026-12-29 (v0.38.2, show in finder beside the file 12:56)

- wish of the maintainer: in the popup for properties the button show in finder is right after the file name instead of below it. a path that is too long for both is cut in the middle, and its tooltip has all of it
- version bump: 0.38.1 to 0.38.2 (patch - another look)

### 2026-12-29 (v0.38.1, the sharing in the line of the properties 12:47)

- wish of the maintainer: in the note header the sharing is no longer a lock at the upper right, but the first item of the line with the other properties, before the creation date
- it is the lock and its word, such as public, in the look of the line, dimmer where the setting for unmarked notes decides. a click still offers the other choices, also in the new note panel
- the title has the whole width again, and the line only breaks between two properties
- version bump: 0.38.0 to 0.38.1 (patch - another place in the header)

### 2026-12-29 (v0.38.0, a place for every property 12:39)

- wish of the maintainer: for each property of a note the settings say whether it shows in the popup, in the note header, or in both. this replaces the checkboxes for the sharing from 0.36.0 and the menu for contexts and tags from 0.37.0
- at first everything is where it was: contexts and tags in the header, the rest in the popup. choices made with 0.36.0 and 0.37.0 are not taken over, since neither was released
- decision by the maintainer: the dates, the file, and the size are one quiet line in the header, below the title and the chips; the sharing stays a lock and contexts and tags stay chips
- decision by the maintainer: the lock in the sidebar keeps a checkbox of its own
- the words above the text are counted only when the typing pauses, so typing in long notes stays as fast as it was
- version bump: 0.37.0 to 0.38.0 (minor - new feature)

### 2026-12-29 (v0.37.0, a place for contexts and tags 12:27)

- wish of the maintainer: the properties tab in the settings says where a note's tags show: in the note header, as before, in the popup for properties, or in both; also in the new note panel
- contexts and tags stay together, since they are one row of chips. there is no choice for neither: a name that is typed leaves the text for them and would seem lost
- in the popup they are the same chips as in the header, in the size of its text, and can be taken out of the note there
- version bump: 0.36.0 to 0.37.0 (minor - new feature)

### 2026-12-29 (v0.36.0, settings for properties 12:19)

- wish of the maintainer: a tab properties in the settings, between source and ai, with the size of the text in the popup and the places where a note's sharing shows
- the text size is like the sidebar, as before, or small, medium, or large, the sidebar's three sizes
- the sharing shows in any combination of the popup, the sidebar, and the upper right of the note, where the lock was until 0.34; at first only in the popup, as before. all of them can be off, since file > sharing always works
- decisions by the maintainer: in the sidebar only notes with a sharing of their own have a lock, so the list stays quiet, and the context menu there has a menu for the sharing, also for closed notes
- the sidebar reads the sharing from the index, which is built anew once. what may be sent is still decided only by the note itself
- version bump: 0.35.1 to 0.36.0 (minor - new feature)

### 2026-12-29 (v0.35.1, more room in the popup for properties 12:08)

- wish of the maintainer: the popup for a note's properties is bigger, 480 instead of 380 points wide, with wider margins and more space between the properties, since they stood too close together
- it has the font of the sidebar, which follows the sidebar size in the system settings, and its two controls have the size that goes with it; also in the new note panel
- version bump: 0.35.0 to 0.35.1 (patch - another look)

### 2026-12-29 (v0.35.0, popup for a note's properties 12:05)

- decision by the maintainer: a button between the ones for the sidebar and for structured queries opens a popup with the note's properties, and the choice of the sharing moves there from the lock beside the title, which is gone. one symbol beside the title had no room for more properties
- the popup shows the sharing, the dates, the file with a button for the finder, and the number of words and characters. contexts and tags are left out, since they are below the title
- the new note panel has the button in its title bar and a popup of its own for the draft, with the sharing and the size
- shortcut shift command p, and file > properties. file > sharing stays, and now also works while this popup shows
- the maintainer chose the symbol interface.window.stack, which only macos 27 has, so it is in the asset catalog, exported from the sf symbols app. the export came out as a black blob, since it doesn't say which shapes cut into others; the outline and a filled version were computed from its shapes
- the tabs start 30 points further right to make room for the button
- inside, the popups are split into a panel, one with a field, and a switcher that both windows use
- thirty-first step of the features implementation plan, in its new part k
- version bump: 0.34.0 to 0.35.0 (minor - new feature)

### 2026-12-28 (v0.34.0, more time for the test of long tables 22:56)

- laying out a table of 500 rows may take 3 s in its test instead of 1.5 s. a slow runner on github took 1.59 s, which stopped the first run of the release 0.34.0; the same code passed before and after
- decision by the maintainer: a limit leaves room for slow runners and is there to catch a serious slowdown
- no version bump: only a test

### 2026-12-28 (v0.34.0, a test for macos 26 19:59)

- the first run on github of 0.34.0 failed in one new test, which opened a popup over a window that was never shown; macos 26 doesn't attach it then. the app always shows its window first, and so does the test now
- no version bump: only a test

### 2026-12-28 (v0.34.0, open todos taken out of the sidebar 19:08)

- decision by the maintainer: the entry open todos leaves the sidebar, since it isn't useful enough for its place. checkboxes are ticked in the note, as before
- everything only this entry needed is gone too: the open items in the index, ticking items of notes that aren't open, flipping todo headings, and following an item through later changes of its file
- deleting and putting back is now the only change of a note that isn't open, and reads and writes the file in one go
- the index is built anew once
- version bump: 0.33.1 to 0.34.0 (minor - a feature removed)

### 2026-12-28 (v0.33.1, no modification date in the note 18:55)

- decision by the maintainer, taking back the one from earlier today: notes no longer get #+INTERNOTE_MODIFICATION_DATE, and the date of the file counts again for the order of the notes
- the date of the file is right by itself whichever program saves the note, while the line needed a hook in emacs, and every edit changed the header of the note too
- the creation date stays in the note, since a file can lose its own when a program saves it as a new one
- the line is taken out of the notes that got one; 0.33.0 was never committed or released
- version bump: 0.33.0 to 0.33.1 (patch - an unreleased feature removed)

### 2026-12-28 (v0.33.0, the notes folder needs no git 18:49)

- reminder by the maintainer: the notes folder may be under git, but it can just as well be an ordinary folder, so nothing may need git or assume it
- the app never did; only the reasons given for the modification date sounded like it, in the readme, agents.md, and the entry below. files get new dates from copies, restored backups, and syncing too, so the date in the note helps in every folder
- no version bump: only documentation and comments

### 2026-12-28 (v0.33.0, modification date in the note 18:44)

- every save with changes writes the time into the note as #+INTERNOTE_MODIFICATION_DATE, also for ticks and deletions of closed notes; opening a note changes nothing
- decision by the maintainer: this date counts for the order of the notes and for what a model is told, and the file's date only without it, since the notes are in git, where a clone or checkout gives every file a new date
- emacs doesn't change the line by itself; the readme has a few lines of setup for it, tested with org 9.8.7
- the open note follows the date without a step to undo. following it first took 0.1 s in a note of 100 kb, once a minute while typing, since any change of the header has the whole note analyzed again; now it takes 0.3 ms
- the index is built anew once
- thirtieth step of the features implementation plan
- version bump: 0.32.0 to 0.33.0 (minor - new feature)

### 2026-12-28 (v0.32.0, sharing as a keyword 18:44)

- decision by the maintainer: the property drawer holds only what emacs and org understand, and everything only internote understands is a line that starts with #+INTERNOTE_. the creation date is the one exception, since emacs users agree on that property though org doesn't know it
- so the access became #+INTERNOTE_SHARING, a name that isn't about ai only: it is meant for everything that sends notes out of the app, which today is only ai queries. the values public, protected, and private stay
- file > sharing instead of file > access; the setting for unmarked notes starts at protected again
- the app doesn't read the old property. it was never pushed or released, and the five notes that had it are converted once
- lines of this kind are taken out of ai answers before they become a note, or a model could mark one as public; not a risk that was there in practice, but the drawer had it too
- lost with this: emacs can't search for the value as a property, and headings don't inherit it
- twenty-ninth step of the features implementation plan, in its new part j
- version bump: 0.31.1 to 0.32.0 (minor - changed feature)

### 2026-12-28 (v0.31.1, locks instead of colors for the access 17:43)

- decision by the maintainer: no color code for a note's access, but symbols: a closed lock for private, an open one for public, and an open one with a warning for protected; also in the menus
- the symbol is dimmer when the setting for unmarked notes decides, which the outline showed before
- the line about private notes in the ai popup isn't red anymore, but has the color of the one about notes that were left out
- version bump: 0.31.0 to 0.31.1 (patch - another look)

### 2026-12-28 (v0.31.0, badge and menu for the access 16:59)

- a small colored rectangle at the upper right of the title says whether a note may go to an ai model: green for public, orange for protected, red for private; a click changes it, and so does file > access
- it is filled when the note says so itself and only outlined when the setting for unmarked notes decides, so both can be told apart; without color there is a symbol
- the new note panel has it too, and a choice there goes into the new file
- not possible behind an open popup, which would still list the note as it was
- twenty-eighth step of the features implementation plan
- version bump: 0.30.0 to 0.31.0 (minor - new feature)

### 2026-12-28 (v0.30.0, ai queries respect a note's access 16:59)

- private notes never go to a model, whichever way they are attached: as the open note, a selection from it, through a context or tag, or through a link; the popup names them
- protected notes are sent only after a question, once for each message; they can be left out there, and escape sends nothing
- decision by the maintainer: notes without a mark count as protected, which settings > ai can change for all of them, and a note that is marked public is read through a link without a question; one that is public only through the setting is still asked about
- notes are looked at again when they change while the popup is open; not in the plan, but emacs could make one private after it was gathered
- came before the badge, so that a red badge never promises what the app doesn't do
- twenty-seventh step of the features implementation plan
- version bump: 0.29.3 to 0.30.0 (minor - new feature)

### 2026-12-28 (v0.29.3, properties of notes 16:59)

- the app can read and change properties in a note's drawer, with access as the first one: public, protected, or private; nothing to see yet
- decision by the maintainer: the property is named access, without ai in its name, and has words instead of colors as values. org has no property for this; checked with org 9.8.7, which reads and writes it and passes it on to headings
- a value the app doesn't know counts as private, and of several the strictest, since whoever wrote it wanted to protect the note
- no file is changed for this: notes without the property get no line
- it counts for internote only; other programs that can read the folder still read every note
- new part i of the features implementation plan, whose twenty-sixth step this is
- version bump: 0.29.2 to 0.29.3 (patch - nothing to use yet)

### 2026-12-28 (v0.29.2, faster typing in long notes 14:56)

- a keystroke in a note of 100 kb takes 4.2 ms instead of 7.2 in a debug build: with every letter the title, contexts, and tags above the text were read anew from the whole note, though only lines starting with an asterisk, a number sign, or a colon can change them
- found by the first run on github since 0.26.2, where only the test for this time failed, with 17.5 ms instead of 16 at most; that runner takes more than twice as long as this mac, so the test was at its limit there before too, and the limit stays
- the caret's table is no longer looked for in notes without tables, which took 0.2 ms
- random edits check that the title, contexts, and tags still follow every change that matters
- version bump: 0.29.1 to 0.29.2 (patch - faster)

### 2026-12-28 (v0.29.1, tables in ai answers 14:30)

- the instructions for ai answers no longer hold models back from tables: 0.29.0 allowed them for comparisons only and called lists better for everything else
- what stays is how org writes a table and a bar inside a cell, which the app needs to draw them
- version bump: 0.29.0 to 0.29.1 (patch - better answers)

### 2026-12-28 (v0.29.0, tables 14:19)

- org tables show drawn: columns line up, text wraps in every cell, numbers are on the right, the header is semibold, and links work; before they were raw text
- decision by the maintainer: tables always show drawn and are changed in the source view, so nothing moves when the caret comes near; horizontal lines only, as in well set books
- a row that stays ordinary text can't wrap inside its cells, since the text system lays it out as one paragraph; so each line of a table is one picture, drawn from the layout of the whole table
- the caret never is in a table: it is selected, passed, copied, and deleted as a whole, and return or typing goes below it instead of replacing it
- lines that are being typed stay text until the caret leaves them, also when they continue a table; not in the plan, but without it a table couldn't be typed at all
- words in tables are found by search now; the index is built anew once for that
- ai answers may have tables again
- needs intertext 0.21.0, which reads org tables since today
- twenty-third to twenty-fifth step of the features implementation plan
- version bump: 0.28.1 to 0.29.0 (minor - new feature)

### 2026-12-28 (v0.28.1, ai queries checked with real models 13:49)

- the maintainer asked claude and openai real questions in the signed debug build; both answered well, and links were read, also a page on an always allowed website that was linked nowhere
- the features plan no longer lists these checks as open; keys on a second mac remain to be checked

### 2026-12-28 (v0.28.1, any page on allowed websites)

- asked for the number of issues of a project on github, a model knew the right address, but only told the user where to look: it could open nothing but written addresses, also on websites that are always allowed
- decision by the maintainer: on these websites a model may open any page, also one whose address it knows or worked out; it is told their names for that, also when a question has no links. everywhere else only written addresses are opened, as before
- a page there that leads on to another website is now asked about before that one is contacted, not only before its text goes to the model: otherwise a made up address could carry something away through a website that forwards its visitors
- up to 50 links of the navigation next to a page's text are kept, in front of it; the tabs of a github project were lost before
- version bump: 0.28.0 to 0.28.1 (patch - bug fix)

### 2026-12-28 (v0.28.0, websites that are always allowed)

- the question about a web page can allow its website for good, with shift command return; the list is in settings > ai, where websites are added and removed
- decision: an entry stands for a website and its subdomains, but not for another port, and www is left out. notes are still asked about each time
- a page on such a website that leads on to another one is asked about before its text goes to the model, since trust in one website is none in the next
- the rule that only written addresses are opened stays, also for these websites
- twenty-second step of the features implementation plan
- version bump: 0.27.0 to 0.28.0 (minor - new feature)

### 2026-12-28 (v0.27.0, ai queries follow links)

- claude and openai can read the web pages and notes that are linked in a question, in its notes, and in what they have read, up to ten for each question
- decision: the user is asked about every link, with the whole address, since a question can't list beforehand what a model will want; command return allows, command d refuses, and return alone does nothing. an auto mode, and contexts or notes that never go to a model, may come later
- the popup says before a question that links will be asked about, and afterwards which ones were read, refused, or couldn't be read
- what a model says before it reads a link isn't part of the answer and disappears
- a held down key no longer triggers command return in a popup again and again
- twenty-first and last step of part g of the features implementation plan; a real question to each provider is still to be tried by the maintainer
- version bump: 0.26.5 to 0.27.0 (minor - new feature)

### 2026-12-28 (v0.26.6, reading links for ai models)

- the app can read linked notes and web pages for a model, still without an interface
- decision: only links that are written in the message, in a note, or in something already read are opened. a note or page could otherwise make a model send away what it knows inside an address made up for that; links on web pages never lead to notes
- addresses in the user's own network, ip addresses, and those with a password are never opened, redirects included; a name that leads there through dns isn't noticed, which asking about each link makes up for
- http links are opened with https, since macos refuses apps anything else and an exception would weaken the whole app; sites without https can't be read
- decision: libxml2 of the system reads html, since foundation's parser drops the elements that tell a page's text from its navigation; pages that need their scripts, and pdf files, can't be read
- forms are read, unlike planned, since some sites wrap the whole page in one; only their fields are left out
- twentieth step of the features implementation plan
- version bump: 0.26.5 to 0.26.6 (patch - nothing to use yet)

### 2026-12-28 (v0.26.5, a tool for ai models)

- the app can let claude and openai ask for links while they answer, still without anything that reads them
- decision: one small agent of our own for both providers, with a single tool named read_link, instead of their own web tools; those know nothing of notes, differ from each other, and would read pages without asking
- what a model wrote goes back exactly as it came, its encrypted reasoning included, since the providers refuse a changed conversation
- a question may take at most 12 requests, and claude is asked to cache what it was sent, since every request sends everything before it again
- nineteenth step of the features implementation plan
- version bump: 0.26.4 to 0.26.5 (patch - nothing to use yet)

### 2026-12-28 (v0.26.4, no tables in ai answers)

- the instructions for ai answers ask for lists instead of tables, since notes show org tables as raw text with columns out of line
- decision: only until notes show tables with aligned columns; the plan says under later to take the line out then
- version bump: 0.26.3 to 0.26.4 (patch - better answers)

### 2026-12-28 (v0.26.3, scroll position with other settings and widths)

- a scrolled note jumped to other lines whenever the typography or source settings changed, the line length included, and when the window or the sidebar changed the width of the text; the cause is the same as for ticked checkboxes: the layout is thrown away, and textkit 2 then estimates the height
- now the first line on the screen stays, with the same part of it above the edge when it gets another height; only at the very end of a note that gets shorter the view has to move
- cost: a scrolled note is laid out as a whole for every step of the line length slider and of a resized window, in a debug build 15 ms for 7 kb of headings and lists, 36 ms for 100 kb of paragraphs, and 0.11 s for 53 kb of headings and lists; at the top of a note it still takes 1 ms
- version bump: 0.26.2 to 0.26.3 (patch - bug fix)

### 2026-12-27 (v0.26.2, steady timing of keystrokes 23:45)

- the test for the time of a keystroke takes the fastest of 50 instead of five: on a github runner other tests slowed down all five once; the limit stays 16 ms, and typing takes 7.3 ms here, about as long as in 0.13.3 with 7
- version bump: 0.26.1 to 0.26.2 (patch - test only)

### 2026-12-27 (v0.26.1, fast queries on macos 26 23:10)

- structured queries took seconds with a few thousand notes on macos 26: its newer sqlite merges the ranking into the main statement and searches the whole index again for every note; the ranking is now a materialized common table expression, which is as fast in both versions
- found by the time limits of the tests on github, which run on macos 26, while development happens on macos 15; sqlite from homebrew shows the same behavior and helps to check statements
- the test of the popup's place uses a window that fits the small screen of a ci runner, where the system moved a larger one after the popup had opened
- version bump: 0.26.0 to 0.26.1 (patch - bug fix)

### 2026-12-27 (v0.26.0, ai popup 21:52)

- shift command i, edit > ai query, or the title bar button opens a popup to ask claude or openai about the selected text or the open note, and about the notes of contexts and tags added with at and number signs
- the popup shows what goes along and what was left out before anything can be sent; each attachment can be removed
- the answer appears as it arrives, styled like a note, and can be stopped, copied, inserted at the caret, or saved as a new note, all from the keyboard
- inserting never replaces the selection, so nothing gets lost, and is one step to undo
- without an api key the popup leads to the ai settings
- fixed on the way: without results the query popup was 6 points higher than its shape, which showed as an edge at the top and a field that was too low, and a long answer could reach below the screen; constraints stronger than a window's hold on its size made it higher, so those that may give way now have a low priority
- fixed on the way: ticking a checkbox scrolled the note up, short ones to the top: restyling the whole note throws its layout away, and textkit 2 then estimates its height too low; now the first line on the screen stays in its place, also when a note changes from elsewhere
- fixed on the way: after ticking a checkbox in the editor the caret stayed where it was before, in a note just opened at the top, since appkit doesn't move it when a link is clicked; now it goes to the clicked item. a tick that also changes a counter or a parent above the caret no longer moves the caret down to the ticked line
- eighteenth and last step of the features implementation plan
- version bump: 0.25.2 to 0.26.0 (minor - new feature)

### 2026-12-27 (v0.25.2, notes for ai queries 21:42)

- the app can gather what goes along with an ai query, still without an interface: the selected text or the open note with its unsaved edits, and the notes of contexts and tags
- notes of contexts and tags go along newest first, up to 200000 characters, since every question costs what it sends; what doesn't fit is named instead of cut or left out silently
- deleted notes and the header of a note's file are never sent
- seventeenth step of the features implementation plan
- version bump: 0.25.1 to 0.25.2 (patch - nothing to use yet)

### 2026-12-27 (v0.25.1, ai answers 21:38)

- the app can ask claude or openai a question with notes attached and read the answer as it arrives, still without an interface
- answers are asked for in org format, in the language of the question, and without a file header, so they can become notes
- an answer counts as complete only when the provider says so; one that breaks off, is stopped, or gets too long keeps what arrived and says why it ended
- openai is told not to store the questions and answers, which it would do for at least 30 days otherwise
- sixteenth step of the features implementation plan
- version bump: 0.25.0 to 0.25.1 (patch - nothing to use yet)

### 2026-12-27 (v0.25.0, ai settings 21:12)

- settings have an ai tab with the api keys of claude and openai, and menus for the provider, model, and effort of ai queries, which come next
- a key is stored in the keychain on return or save, and the tab says at once whether it works and how many models there are to choose from
- the providers are asked for their models only while the tab is open; notes leave the mac only with an ai query, and the tab says so
- a choice that stops working gives way: to the provider that has a key, the provider's standard model, or the model's own effort
- fifteenth step of the features implementation plan, which completes its fifth part
- version bump: 0.24.2 to 0.25.0 (minor - new feature)

### 2026-12-27 (v0.24.2, ai providers and models 21:05)

- the app can list the models of claude and openai with the efforts each accepts, still without an interface; adapted from interdict and checked against both providers' current documentation
- the standard models are gpt-6.2 sol and, as the user chose, claude sonnet 5.6: unlike opus 5.6 it has no required data retention of 30 days, which matters for private notes
- an effort is only sent when one was chosen, and an openai model whose page wasn't read yet offers none, since a wrong effort fails every request
- errors have a clear message, such as for a rejected key, spent credit, too many requests, or no connection; logs and messages never have a key or any text in them
- fourteenth step of the features implementation plan
- version bump: 0.24.1 to 0.24.2 (patch - nothing to use yet)

### 2026-12-27 (v0.24.1, api keys in the keychain 20:57)

- the app can keep an api key for claude and one for openai in the keychain, still without an interface; the code is interdict's, adapted
- icloud syncs the keys to the user's other macs, and they are internote's own, not shared with interdict
- the app has its first entitlement, the keychain access group, which the provisioning profile already allows; tests build without it and never touch the real keychain
- thirteenth step of the features implementation plan
- version bump: 0.24.0 to 0.24.1 (patch - nothing to use yet)

### 2026-12-27 (v0.24.0, folding 20:47)

- tab on a heading opens or folds its next level, and shift tab everything below it; a badge shows that a heading is folded, and a click on it opens it
- the hidden lines are only left out of the layout, so folding never changes a file
- a fold stays with its heading when it moves or changes its level, and opens as soon as anything in it changes, such as by undo or by emacs, so nothing changes out of sight
- selecting past a folded heading takes its lines along, deleting into it opens it, and return at its end starts a heading of the same level after it
- folds last while the note is open in its tab, also through the source view, and are never stored
- twelfth step of the features implementation plan, which completes its fourth part
- version bump: 0.23.0 to 0.24.0 (minor - new feature)

### 2026-12-27 (v0.23.0, folding prototype 20:31)

- folding is possible with textkit 2, which can leave paragraphs out of the layout while the text keeps them; tried in a throwaway program and in the real editor
- a fold opens and closes in 5 to 30 ms in a note of 100 kib, and key presses take as long as without folds
- the plan has what the feature must take care of: the caret, deleting and return at a fold's edge, and the scroll position
- eleventh step of the features implementation plan
- no version bump: only the plan changed

### 2026-12-27 (v0.23.0, changing levels 20:13)

- option left and option right move the heading or list item at the caret out or in by a level, with everything below it; anywhere else the keys move the caret by a word as before
- an item goes in below the item before it and out after its parent, as in emacs, and the numbers of both lists count anew; the item takes the kind of bullet of the list it joins
- no change turns text into a heading: a star that would reach the start of a line becomes a hyphen, and code in a block stays indented far enough
- the structure was compared with emacs on random notes; internote leaves more as it is, such as mixed bullets and the first number of a list
- tenth step of the features implementation plan
- version bump: 0.22.0 to 0.23.0 (minor - new feature)

### 2026-12-27 (v0.22.0, moving headings and list items 19:53)

- option up and option down move the heading or list item at the caret past its neighbor on the same level, with everything below it, as one step to undo; anywhere else the keys move the caret by paragraph as before
- the blank lines between the parts and the numbers of a list stay in place, so a move back restores every byte
- the structure follows org: random notes gave the same results as emacs, except in lists that are indented unevenly, where emacs indents anew and internote leaves everything as it is
- a note of 100 kib is read in 13 ms for a move in a debug build
- ninth step of the features implementation plan
- version bump: 0.21.0 to 0.22.0 (minor - new feature)

### 2026-12-27 (v0.21.0, query popup 19:31)

- structured queries have an interface: shift command f, edit > structured query, or the title bar button opens a popup, and the same or escape closes it; as the user chose, it hangs from its button by a triangle and is 840 points wide
- notes appear while typing with their contexts and the text around the match; the arrows select, return opens, and command return opens in a new tab, so the hands stay on the keyboard
- at and number signs offer the names the notes have and complete them in place; the picker of the notes takes them out of the text instead
- and, or, and not are operators in lowercase too, as the user chose, which 0.20.1 allowed in capitals only; in quotes they are ordinary words
- an unfinished query finds the notes of its finished part, since otherwise the list would vanish while typing an operator; only a wrong query is reported, with its wrong part in red
- the popup is a panel of its own instead of a view in the window, so the mouse pointer, the shadow, and voiceover work as in any window; formats and close tab stop at it instead of reaching the note behind it
- eighth step of the features implementation plan, which completes its third part
- version bump: 0.20.2 to 0.21.0 (minor - new feature)

### 2026-12-27 (v0.20.2, queries on the index 19:09)

- the index answers structured queries, still without an interface: every term is a condition of its own, because contexts and tags are in other tables than the words
- notes with the words asked for come first, the best match on top, then the newest; deleted notes are left out, and the words found are marked as in search
- a query over 5,000 notes takes 2 to 43 ms in a debug build; the first versions took up to 1.5 s, because sqlite repeated a whole search or went through the whole ranking for every note
- seventh step of the features implementation plan
- version bump: 0.20.1 to 0.20.2 (patch - nothing to use yet)

### 2026-12-27 (v0.20.1, query language 19:01)

- the language of structured queries is there, without an interface yet: contexts with @, tags with #, words, text in quotes, and, or, not, and parentheses
- operators are in capitals, so and, or, and not in lowercase are ordinary words; a word finds everything that starts with it, as in the sidebar
- errors say what is missing and where, and whether the query is wrong or only unfinished, so the popup won't complain in the middle of typing
- sixth step of the features implementation plan
- version bump: 0.20.0 to 0.20.1 (patch - nothing to use yet)

### 2026-12-27 (v0.20.0, formats from the keyboard 18:50)

- a format menu turns bold, italic, underline, strikethrough, and code on and off for the selection, the word at the caret, or what is typed next, with command b, i, and u, and shift command x and c; code is shift command c instead of command e, as the user chose
- the sidebar opens and closes with shift command b, since command b is bold on every mac
- org takes markers only at the borders of words, so part of a word becomes the whole word; what org can't express is refused instead of leaving stray markers
- a word can have two formats: intertext 0.20.1 reads markers that touch, as emacs does; its fix was made and pushed for this
- fourth and fifth step of the features implementation plan
- version bump: 0.19.0 to 0.20.0 (minor - new feature)

### 2026-12-27 (v0.19.0, space around headings 18:33)

- the space around headings is counted in lines of text, so it grows with the size and the line spacing: 1.75, 1.5, or 1.25 lines above by level, and much less below, so a heading clearly belongs to the text after it
- blank lines above a heading are part of its space; before, they came on top of it, 49 instead of 26 points, and notes with and without them looked different
- a subheading right below a heading stays close to it, at half the space
- third step of the features implementation plan, which completes its first part
- version bump: 0.18.0 to 0.19.0 (minor - new feature)

### 2026-12-27 (v0.18.0, hanging indents in lists 18:15)

- wrapped lines of a list item start below its text instead of below its bullet, and so do lines the file breaks and later paragraphs of the item; lists were hard to scan before
- each level moves in by the same clear step instead of by the width of its spaces, about a third of that
- the files keep their spaces; they are drawn as empty places of an exact width, because justified text stretches spaces and textkit ignores tab stops in hyphenated lines
- typing in a single unbroken list of 100 kib takes 0.12 s, which it did before too, since intertext replaces a list as a whole; noted in the plan for later
- second step of the features implementation plan
- version bump: 0.17.0 to 0.18.0 (minor - new feature)

### 2026-12-27 (v0.17.0, wider lines and a custom length 18:07)

- narrow, normal, and wide have about 75, 90, and 110 characters instead of 60, 70, and 85, since the user found all three too narrow
- line length has custom at the end of its menu like the others, with a slider below it for 40 to 160 characters; it starts with the length in use
- another line length only moves the column and doesn't style the text anew, so notes follow the slider smoothly
- version bump: none, 0.17.0 is not committed yet

### 2026-12-27 (v0.17.0, line length 17:58)

- notes have a column of about 70 characters in the middle of the window instead of lines as wide as the window, because long lines are hard to read; the title and the chips line up with it, and so does the new note panel
- line length in the typography settings offers narrow, normal, wide, and full width; the source view stays as wide as the window
- the width comes from a mixed english and german sample in the font in use, which gives lines of 62 to 74 characters in both languages
- first step of the features implementation plan
- version bump: 0.16.0 to 0.17.0 (minor - new feature)

### 2026-12-27 (v0.16.0, plan for the next features 17:54)

- docs/features implementation plan.md turns the open items of the note features & ideas into 18 steps in six parts: reading, formatting and shortcuts, structured query, folding and structuring, ai settings, and ai query
- reading comes first because it improves every note, and the ai parts last because they need the popup of the structured query and keys in the keychain
- seven open decisions have a default each, so no step has to wait; folding starts with a prototype, since it is the riskiest part
- version bump: none, documentation only

### 2026-12-27 (v0.16.0, own sheet for custom spacings 17:32)

- custom for the line, paragraph, and character spacing opens one sheet of internote's own instead of the spacing panel of macos: the user found it cramped and unclear which value belongs to what, and its layout can't be changed
- the sheet has a named group each for lines, paragraphs, and characters, labels that say what they set, and more room; the character spacing moved there from its field in the pane
- an exact line height is the same minimum and maximum, so the panel's three choices for it are gone
- values keep two decimals, while the system's panel rounded them to one
- version bump: none, 0.16.0 is not committed yet

### 2026-12-27 (v0.16.0, system panels for custom values 17:25)

- custom for the text size opens the fonts window, and custom for the line and paragraph spacing opens the spacing panel of macos, which textedit has too, instead of number fields, as the user prefers; notes follow each change, and cancel brings the values back
- this corrects the entry below: macos does have a panel for spacing, just not in the fonts window; only character spacing has none with a number, so it keeps its field
- the panel also sets a least, greatest, or exact line height, the space between lines, and the space before paragraphs; headings get them in proportion to their size
- the panel's points are stored as fractions of the text size, so the spacings still grow with it
- version bump: none, 0.16.0 is not committed yet

### 2026-12-27 (v0.16.0, custom fonts and spacings 17:11)

- the menus for the reading font, the text size, and the line, paragraph, and character spacing end with custom after a separator, as the user asked
- a custom reading font comes from the system's fonts window with its style, so light or medium text is possible; headings and bold text are always heavier than it
- a size picked in that window becomes the custom text size; the other custom values are numbers in a field beside their menu, since the window has none for spacing
- the space around paragraphs grows with the text size, so the spacings fit a custom size; this also changes notes with a small, large, or extra large text size a little, while medium stays the same
- the source tab keeps its menus as they are
- version bump: 0.15.0 to 0.16.0 (minor - new feature)

### 2026-12-27 (v0.15.0, about tab 17:02)

- the settings have an about tab with the icon, the name, the version, and the copyright, adapted from interdict, and about internote in the app menu opens it instead of the standard panel, as the user asked
- the update controls moved there from the general tab, with a button to check for updates now as in interdict; check for updates in the app menu stays
- about internote is disabled until a notes folder is chosen, like settings, since both open the same window
- version bump: 0.14.1 to 0.15.0 (minor - new feature)

### 2026-12-27 (v0.14.1, buttons for queries in the title bar 16:06)

- the sidebar button is square.stack.3d.up, filled while the sidebar shows, instead of rex's rectangle.stack; it also follows a sidebar that opens for a search or closes when its edge is dragged
- two new buttons to its right, rectangle.stack for structured queries and sparkles.rectangle.stack for ai queries, have a tooltip but do nothing yet, as the user asked
- the tabs start 60 points further to the right, so the title bar no longer matches rex there
- version bump: 0.14.0 to 0.14.1 (patch - new look, the queries themselves come later)

### 2026-12-27 (v0.14.0, six checkbox shapes in three sizes 15:53)

- checkboxes come in six shapes of sf symbols, seal, bubble, circle, square, diamond, and app icon, besides as typed, and in three sizes, small, medium, and large, both in the typography settings, as the user asked; ticked ones are outlined like checkmark.square now, not filled
- macos 15 has no checkmark.app, and no minus in a seal, a bubble, or an app icon for partly ticked items, so internote draws the mark into the empty shape where the symbol is missing, and uses the symbol where a system has it
- version bump: none, 0.14.0 is not committed yet

### 2026-12-27 (v0.14.0, no bullets before checkboxes 15:36)

- a drawn checkbox stands without the bullet before it, as the user asked: the checkbox already marks the item; numbers stay, and checkboxes shown as typed keep their bullet
- the bullet goes with its checkbox, so backspace at the start of the text removes both and no bullet shows up in its place
- spaces typed before the checkbox nest the item, and text typed there goes to the start of the item's text, since org takes nothing but white space before a list item
- version bump: none, 0.14.0 is not committed yet

### 2026-12-27 (v0.14.0, no markup in the normal view 15:29)

- the normal view shows no org markup anymore, at the caret neither: emphasis markers, the stars of headings, and the brackets and targets of links are hidden; before, the markers of the caret's line showed again and shifted the text, and stars and brackets always showed, which distracted the user
- show source shows everything, and the files don't change; a heading without text keeps its stars until it has some
- the caret, typing, deleting, and copying work on what shows, and markup goes only when nothing it marks is left, so no half of a pair stays behind
- letters typed at the end of emphasis go inside it, since org takes no emphasis inside words; right after the closing marker was typed they don't, or a path such as /usr/local could not be typed
- links without a description show their target and can be clicked, and every link has its address as a tooltip
- bullets and checkboxes are drawn in a style chosen in the typography settings: seven bullets, one by level and one as typed among them, and squares, circles, or the characters for checkboxes, as the user suggested
- heading levels 3 to 6 differ in size and italics, since only the stars told them apart
- the settings window is 860 instead of 640 points wide and its previews 460 by 500 instead of 250 by 380, because the preview looked too dense
- clicks on a drawn checkbox and beside hidden markup were tried with real mouse events in a separate program, and the settings panes and sample notes were checked as rendered images, in light and dark mode; the check by hand in the signed app is still open
- version bump: 0.13.4 to 0.14.0 (minor - new feature)

### 2026-12-25 (v0.13.4, readme 14:45)

- added a readme for people who use or build the app: features, installation, shortcuts, the file format, and how to build and test
- version bump: none, documentation only

### 2026-12-25 (v0.13.4, first real update 14:30)

- the first real update worked: an installed 0.13.2 found 0.13.3 through check for updates in the app menu, installed it, and opened again as 0.13.3 (7), signed and notarized; with this every part of ci and sparkle was tried once
- 0.13.3 was the first release through a pull request from develop to main
- fixed: the notes of a prerelease listed the changes since the wrong version, 0.13.2 after 0.13.3 was out, because the tag of a release is on a merge commit in main that develop doesn't contain
- version bump: 0.13.3 to 0.13.4 (patch - release notes fix)

### 2026-12-25 (v0.13.3, names and tags of releases 14:05)

- releases on github are named internote-v0.13.3 and prereleases internote-v0.13.3-develop-5 or internote-v0.13.3-feature-name-5, instead of internote 0.13.3 and internote 0.13.3-develop.5, as the user asked
- the tags of prereleases have hyphens too, v0.13.3-develop-5 instead of v0.13.3-develop.5, so a name is internote- and the tag; stable tags stay v0.13.3, which the update feed needs
- the two releases already published keep their names and tags; the publisher still recognizes tags with dots and retires them in their turn
- version bump: 0.13.2 to 0.13.3 (patch - release naming)

### 2026-12-25 (v0.13.2, first stable release 13:50)

- 0.13.2 is the first stable release: signed and notarized on github, with the sparkle feed online at https://heikopanjas.github.io/internote/appcast.xml; the signatures of the feed and the archive, the notarization, and the download were checked after publishing
- main exists from now on and holds only releases, which come from develop through a pull request
- the ruleset protect main was off for the one push that created the branch, since a pull request needs an existing one, and is active again unchanged
- a real update from one version to the next is still to be tried with the next release
- version bump: none, documentation only

### 2026-12-25 (v0.13.2, no checkbox bug on macos 26 13:25)

- correction of 0.13.1: the checkboxes of open items never had a wrong size on macos 26. the test set the small size before the view loaded, which then took the size from system settings: small on the development mac, medium on the runner. with medium set for the test host, the test failed the same way on macos 15
- the row sets the size of its checkbox as before 0.13.1, and the test sets the small size after the view loaded
- build.sh --test lints first: it takes a second, while a mistake showed only after minutes of tests on a runner, and not at all when a test failed
- version bump: 0.13.1 to 0.13.2 (patch - reverted change and test fix)

### 2026-12-25 (v0.13.1, checkbox size and tests on ci runners 13:10)

- fixed: five tests failed in the first run on github, where the screen is small and not retina, the processor is slower, and macos is 26: windows now go where the screen has room, the tab's badge is drawn at 2x, and the time of a keystroke is the fastest of five, with the same limit of 16 ms
- fixed: on macos 26 the checkboxes of open items were too large in a sidebar with small icons; their row now sets the size when it gets its own from the outline view. the first run on github showed this, and only the next one can confirm the fix
- version bump: 0.13.0 to 0.13.1 (patch - bug fix and test fixes)

### 2026-12-25 (v0.13.0, sparkle updates 12:56)

- automatic updates with sparkle 2.11.1, pinned with exactversion; newer than interdict's 2.10.1 because 2.11.1 fixes memory safety problems
- check for updates… is in the app menu, and the general settings have the checkboxes for automatic checks and downloads, which read and write sparkle's own settings; sparkle asks at the second launch whether it may check on its own
- debug builds and the test host never check, so a development build doesn't replace itself
- no notification for a found update as in interdict, since internote always has a dock icon
- the feed is https://heikopanjas.github.io/internote/appcast.xml, signed with a new key pair for internote (keychain account com.panjas.internote); internote/info.plist requires a signed feed that names the app, and verified archives
- a push to main writes the feed with scripts/make-appcast.sh, which refuses a feed or an update without a signature, and deploys it once the release exists and is the latest; the update is the release's own zip, so there is no second release for archives as in interdict
- sparkle updates were out of scope for v1; the plan and the mission statement say so no longer
- not yet tried: a real update from one published version to the next, which needs two releases
- version bump: 0.12.12 to 0.13.0 (minor - new feature)

### 2026-12-25 (v0.12.12, ci on github actions 12:55)

- build.yml tests every push and pull request to main, develop, and feature branches with ./build.sh --test; a push also builds the signed app and publishes it: a notarized release from main, a prerelease from develop (the newest five stay) and from feature branches (the newest one)
- signing, workflow structure, and publisher come from interdict and the-pool; unlike interdict's, pull requests never see the signing secrets, and the app is built by build.sh --release instead of steps of its own
- the app is built with the intertext commit that was tested, since the package is followed on a branch, and the release notes name it
- build.sh takes the build number and the notarization keychain from the environment, packages the release as internote-x.y.z.zip, and prints apple's log when notarization is refused
- fixed: the check of the string catalog depended on the build location in the user's xcode preferences and would have failed on every other mac
- fixed: two tests failed now and then when the window of another test became key while they waited for the list of names
- fixed: four tests started a library without waiting for the recovery record it should find, so one of them failed now and then
- version bump: 0.12.11 to 0.12.12 (patch - build changes and test fixes)

### 2026-12-24 (v0.12.11, gaps found by a second review 18:48)

- fixed: saving a note that is a symbolic link whose file is gone tried again without end, so its tab, quitting, and the next launch hung; this was new in 0.12.0
- fixed: reading the whole folder could take back a save that was already running, until the next change of the file
- fixed: when another app changed the file of a linked note, the save was reported as done and no conflict showed
- fixed: quitting right after saving a new note could end the app before the note was written; a failed capture now keeps the app running with its draft
- fixed: the tab of a note whose subfolder was deleted could not be closed; the note is written again with its folder, but the notes folder itself is never made anew, since its volume may just be away
- fixed: later edits landed in the wrong place when a new id went into a property drawer that shows in the text
- fixed: the index missed a save when text typed during it was undone, the conflict banner stayed when the file was gone, and cancelling a folder change stored the wrong folder while another one was waiting
- a failed save gives the reason, such as permission denied, instead of naming a hidden temporary file
- these came from an independent review of the code review fixes and a look at the running app
- version bump: 0.12.10 to 0.12.11 (patch - bug fixes)

### 2026-12-24 (v0.12.10, picker, tests, and string catalog 18:18)

- fixed: contexts that were still being read when their list closed could show up in a list of tags opened at the same place
- escape closes the list of names while it is still being read
- the sidebar's open items and the list of names take time in proportion to their number; with 4,000 notes with open items every reload took seconds in a debug build
- the string catalog holds all 127 strings of the interface; scripts/sync-strings.sh fills it, and build.sh --test fails when it is out of date
- the test host has a bundle id of its own, so tests can't touch the app's preferences; before, they stored the default shortcut there when none was set
- last step of the code review fixes (findings 26, 28, 31, and 33); all 34 findings are fixed, and the plan lists four checks that need a person
- version bump: 0.12.9 to 0.12.10 (patch - bug fixes)

### 2026-12-24 (v0.12.9, tabs and accessibility 18:15)

- fixed: every note indexed, thousands during a scan, rebuilt all tabs and wrote the preferences; tabs keep their views now, and only what happens to a tab's own note refreshes them
- fixed: with an empty tab in front or a missing note, the wrong tab was active after a restart; the active note is stored by its path, and the number of earlier versions is still read
- voiceover sees the tabs as tabs with their titles and state and can choose and close them; the checkboxes of open items have their text as label
- fourteenth step of the code review fixes (findings 29, 30, and 32); not yet tried with voiceover itself
- version bump: 0.12.8 to 0.12.9 (patch - bug fixes)

### 2026-12-24 (v0.12.8, sidebar reloads and folder watcher 18:13)

- fixed: when two reloads of the sidebar overlapped, the older one could end last and show outdated rows, such as those of an earlier search
- the sidebar's counts and lists come from one read of the index, so they always fit together
- fixed: when macos couldn't watch the notes folder, changes by other apps never showed; the app now reads the folder and tries to watch it again whenever it becomes active
- the tests of the folder watcher have a time limit
- thirteenth step of the code review fixes (findings 22 and 23)
- version bump: 0.12.7 to 0.12.8 (patch - bug fixes)

### 2026-12-24 (v0.12.7, editor commands 18:11)

- fixed: cmd-s while a context or tag was being typed saved the word in the text; it now becomes a file tag first, also when the window closes and on quitting, but not with the autosave
- fixed: a note that couldn't be read left an empty tab without a reason, and choosing it again did nothing; the pane says why, and the next try works
- fixed: a relative link in the new note panel opened a file next to the note in the active tab; it starts in the notes folder now, where the new note will be
- fixed: a file link was cut at the first colon instead of the two colons before a search
- a file link to anything but a note no longer empties the tab
- fixed: return after a list item with the largest possible number ended the app
- twelfth step of the code review fixes (findings 18, 20, 21, and 25)
- version bump: 0.12.6 to 0.12.7 (patch - bug fixes)

### 2026-12-24 (v0.12.6, line endings, blocks, and links 18:09)

- fixed: in a note with windows line endings, a new title or tag line went before the property drawer, which then no longer counted as one, and a changed line lost its line ending; new lines now end like the note's own
- fixed: a block at the start of a note showed without its first line; only lines that set something for the whole note are hidden now, not blocks, transclusions, or captions and names of the element below
- fixed: @ and # typed in the description of a link offered names and took them out of the link
- eleventh step of the code review fixes (findings 15, 16, and 17)
- version bump: 0.12.5 to 0.12.6 (patch - bug fixes)

### 2026-12-24 (v0.12.5, index matches the files 18:06)

- fixed: after use the file, the lists and the search kept the title, items, and words of the text that was given up; the same when another app wrote exactly the unsaved text
- fixed: typing while a note was being saved could put words into the index that were not on disk yet
- fixed: an index with a missing table opened and stayed empty; it is rebuilt when it opens, and once if it breaks while the app runs
- fixed: a note containing a nul character lost everything after it in the search
- the index stores an id only when the file has one; before, a note without an id got another one with every rebuild
- the first tick or deletion of a note without an id now writes one into its file, as the first typed edit always did
- a test compares the running index with one built anew from the same files
- tenth step of the code review fixes (findings 10, 14, 19, 24, and 27)
- version bump: 0.12.4 to 0.12.5 (patch - bug fixes)

### 2026-12-24 (v0.12.4, edits at the right place 18:02)

- fixed: the first edit in the source view of a note whose property drawer had no id could change the new id instead of the selected text; the edit now comes first and the id after it
- fixed: ticking an item in the sidebar could tick another one when text above it had changed since the list was read
- a row knows the version of the file it shows; its item is followed through the app's own saves and ticks and through unsaved edits, and nothing is ticked when another app changed the file or the item itself was edited
- pasting a drawer with an id into a note without one no longer adds a second id
- ninth step of the code review fixes (findings 6 and 8); all p1 findings are done
- version bump: 0.12.3 to 0.12.4 (patch - bug fixes)

### 2026-12-24 (v0.12.3, new note while saving 17:59)

- fixed: text typed into the new note panel after saving had started was cleared with the draft and ended up in no note
- title, text, contexts, and tags can't be changed while the note is saved, which takes milliseconds on a local disk; after a failed save the draft can be edited again
- opening the panel again during a save keeps it open for the next note
- eighth step of the code review fixes (finding 7)
- version bump: 0.12.2 to 0.12.3 (patch - bug fix)

### 2026-12-24 (v0.12.2, trash 17:58)

- fixed: a note with the category trash, or a heading tagged @trash, was listed in the trash, could not be put back, and delete removed its file; only the file tag @trash deletes a note now
- a category or heading tag of that name is not listed as a context, so it can't be taken for the trash
- fixed: delete in the trash went by the row in the sidebar and could remove a note that another app had put back or replaced; the file is checked first, and a note with unsaved edits stays
- when the system refuses to delete, put back, or tick, a message says why
- the index has schema version 4 and rebuilds itself at the first launch
- seventh step of the code review fixes (findings 9 and 11)
- version bump: 0.12.1 to 0.12.2 (patch - bug fixes)

### 2026-12-24 (v0.12.1, changing the notes folder 17:56)

- fixed: while the notes folder changed, the sidebar still showed the old notes, but deleting or ticking one worked on the file of the same name in the new folder
- fixed: quitting during the change could skip unsaved notes of the old folder
- library, index, sidebar, and tabs now belong together and change at once; in between the sidebar is empty and its actions do nothing
- a note captured during the change goes to the new folder, and quitting waits until the change is done
- recovered text that can't be written also opens in a tab at launch
- sixth step of the code review fixes (finding 5)
- version bump: 0.12.0 to 0.12.1 (patch - bug fixes)

### 2026-12-24 (v0.12.0, failed saves 17:53)

- a note that can't be saved says so above its text, with the reason and a button to try again; before, nothing showed
- quitting and changing the notes folder ask when a note can't be saved, with cancel as the default button, and say whether the text is kept for later or would be lost; before, the app quit without a word
- a kept conflict doesn't ask, since it comes back at the next launch
- closing the tab of a note that can't be saved brings the tab back; ticking or deleting such a note counts as failed
- quitting waits until the recovery folder is written
- saving a note whose file was removed writes the file again at once, not only with the next save
- fifth step of the code review fixes (finding 3)
- version bump: 0.11.5 to 0.12.0 (minor - a new message and question)

### 2026-12-24 (v0.11.5, writing note files 17:47)

- fixed: of two quick ticks in a closed note only one was kept, although both reported success; every read and change of a note's file now waits for its turn
- fixed: a save could replace what another app wrote between the check and the write; the new and the old file now exchange their names, and a file that wasn't expected goes back and becomes a conflict
- fixed: a change of the same length and time stamp went unnoticed and was overwritten; the version of a file is now the digest of its content
- fixed: every save gave the file a new creation date, which the index uses for notes without a created property
- a conflict ends by itself when the other app takes its change back
- volumes that can't exchange file names, such as some network shares, keep a very short unprotected moment
- fourth step of the code review fixes (findings 4 and 13); the index stores the new versions at the first launch
- version bump: 0.11.4 to 0.11.5 (patch - bug fixes)

### 2026-12-24 (v0.11.4, unreadable files 17:42)

- fixed: a file that couldn't be read for a moment, or wasn't utf-8, counted as deleted; an open note without edits became unsaved, and the next launch could write its old text over the repaired file
- only a file that is gone removes a note; an unreadable file, or everything in a folder that can't be listed, stays as it was read last, in the sidebar too
- unsaved text of an earlier session waits until its file can be read again
- third step of the code review fixes (finding 12)
- version bump: 0.11.3 to 0.11.4 (patch - bug fix)

### 2026-12-24 (v0.11.3, recovery 17:40)

- fixed: a launch could write unsaved text of an earlier session over a different file at the same path, without any edit
- fixed: opening and closing a note deleted unsaved text that hadn't been recovered yet
- fixed: quitting with an unsettled conflict lost the edits, since they could only be replayed on a file text that no longer existed
- the recovery folder now holds the complete unsaved text of a note and the digest of the file it started from, instead of a list of edits; such a text can always be restored
- at launch a text whose file changed opens in a tab with the conflict banner, and nothing is written until the user decides
- files without a readable text go to recovery/unreadable; journals of earlier versions are still read
- second step of the code review fixes (findings 1 and 2, and the conflicts of finding 3)
- version bump: 0.11.2 to 0.11.3 (patch - bug fixes)

### 2026-12-24 (v0.11.2, build script exit status 17:37)

- build.sh exits with 2 for an unknown option instead of printing its usage and reporting success; a mistyped --test looked like a passed test run
- the coverage gate fails with 2 when the report has no usable line counts; it took 0 of 0 lines for full coverage
- scripts/test-scripts.sh checks the exit status of both scripts, and build.sh --test runs it first
- first step of the code review fixes (finding 34), since every later step relies on the gate
- version bump: 0.11.1 to 0.11.2 (patch - bug fix in the build tools)

### 2026-12-24 (v0.11.1, plan for the code review fixes 17:45)

- all 34 findings of the code review hold: 32 were confirmed by running or inspecting them, two by reading the code only
- docs/code review implementation plan.md orders the fixes in 15 steps, data loss first, with one commit per step; only the small build script fix comes earlier, since every step relies on the test gate
- three findings moved up to p1, since they can lose or misplace a file: unreadable files treated as deleted, disk versions from time stamp and size, and the trash taken from a category; four moved down to p3
- no build ships before steps 2 to 9 are done, because a launch can overwrite a note
- version bump: none (documentation only)

### 2026-12-24 (v0.11.1, scripts folder renamed 15:21)

- scripts is now Scripts, so it matches the other folders of the project, such as Docs and Internote; build.sh and the instructions follow
- version bump: 0.11.0 to 0.11.1 (patch - no change in the app)

### 2026-12-24 (v0.11.0, title above the text 15:06)

- the title has a place of its own above the contexts and tags, the same in the editor and the new note panel; before, the first line of a new note became its title and disappeared from the text on saving
- in the editor the title can be changed there too, which changes the title line of the source and the tab at once; it took the source view before
- return goes from the title to the text, shift-tab and the up arrow at the start of the text go back; pasting several lines into the title puts the rest into the text
- @ and # work in the title as in the text, and title and text share one undo history
- the sidebar, the panel and the list of names show an underscore in contexts and tags as a space; the source and the names themselves keep it
- a new note without a title keeps its whole text and gets no title line; lists and tabs show its first line, tabs showed the file name before
- version bump: 0.10.1 to 0.11.0 (minor - a new feature)

### 2026-12-24 (v0.10.1, larger new note and tag panels 14:49)

- the new note panel is twice as wide and twice as high, 1120 by 640 points instead of 560 by 320, for more room to write; on a smaller screen it still shrinks to fit
- the panel with the contexts and tags is half as high again, 47 points instead of 31 for one row; the names have more room around them, and the text size stays
- version bump: 0.10.0 to 0.10.1 (patch - a small change within the current app phase)

### 2026-12-24 (v0.10.0, contexts and tags as org file tags 14:38)

- the source holds contexts and tags only in ways org knows: both are entries in filetags, a context with a leading @, such as :@recipes:german:; names in the text weren't seen by emacs, and a note could have them twice
- contexts don't use category, since org allows one per file and a note can have several; an existing category and heading tags still count
- typing @ and # works as before, but a finished name leaves the text and joins the file tags; escape keeps it as ordinary text, and undo brings it back
- a panel above the text lists the contexts and tags, in the editor outside the source view and in the new note panel; the x takes one out
- names use the characters org allows in tags: a hyphen becomes an underscore, since emacs can't search for a tag with a hyphen
- @ and # words in titles and text no longer count and are no longer hidden from titles; the trash is the file tag @trash
- a setting to show the names in the text or in a panel was tried and dropped before release: with file tags there is nothing left in the text to show
- the app doesn't convert existing notes; those in the user's folder were converted once by hand, after a backup
- the index has schema version 3 and rebuilds itself at the first launch
- version bump: 0.9.0 to 0.10.0 (minor - a new way to keep contexts and tags)

### 2026-12-24 (v0.9.0, trash context 13:39)

- deleting a note puts it into the special context @trash instead of removing its file: the note gets @trash at the end of its title line, so the files stay the source of truth
- notes in the trash are listed only there, not in all notes, the inbox, other contexts, tags, open todos, their counts or a search in them
- delete in the trash moves the file to the trash of macos; put back in the context menu takes a note out of the trash
- fixed: the sidebar kept showing a deleted note and its tab when the note was open, which it usually is, since selecting it opens it; the engine reports nothing for an open note whose file is gone, and closing it later wrote the file again
- the tab of a deleted note closes, and the focus stays in the sidebar, so pressing delete again never deletes text in the next tab
- selecting a note keeps the focus in the sidebar too, also when the note is open already or opens the first tab; opening it in a new tab still puts the focus in its text
- version bump: 0.8.1 to 0.9.0 (minor - a new feature that changes what delete does)

### 2026-12-24 (v0.8.1, place of the new note shortcuts 13:25)

- settings, general, shortcuts in new note: hide, top or bottom; bottom stays the default, and a change shows at once
- the message of a failed save has a row of its own under the text, so it also shows while the shortcuts are hidden, and no longer competes with them for the panel's width
- version bump: 0.8.0 to 0.8.1 (patch - a small addition within the current app phase)

### 2026-12-24 (v0.8.0, new note panel follows typography 13:15)

- the new note panel looks like the editor: it takes every typography setting, including spacing, alignment and text size, and styles headings, lists and emphasis; it had its own larger font at 20 points and ignored the rest
- command period switches the panel between the note and its source, with the source settings; a draft has no header yet, so only the look changes, and a saved draft goes back to the normal view
- checkboxes in the panel can be clicked, and links open
- fixed, in the editor too: with the caret at the very end of a note, the hidden emphasis markers showed on the first line instead of the last
- no further version bump: 0.8.0 isn't committed yet

### 2026-12-24 (v0.8.0, contexts and tags in the text 13:05)

- contexts and tags are typed in the note itself, @name and #name, any number of each; category, filetags and heading tags in existing files still count, but new notes no longer get the category and filetags lines
- typing @ or # opens a list of existing names under the caret, in the editor outside the source view and in the new note panel; it also creates new names
- the new note panel lost its context and tag fields, and the default context setting and the remembered last context are gone: one way to set them everywhere
- contexts and tags ignore case, umlauts included, and show the capitalized spelling when notes differ
- titles are shown without their contexts and tags in tabs, the sidebar, open todos and new file names; the file keeps the title as typed
- the inbox holds notes without any context; the contexts section shows once a context exists
- the index has schema version 2 and rebuilds itself at the first launch
- fixed before release: the closed list emptied its rows without telling its table, which crashed the test host when the table was laid out once more; rows and table now change together
- trade-off: emacs doesn't see #name in the text as an org tag
- agents.md no longer says that undo uses intertext's history, which stopped being true when appkit took over editing
- version bump: 0.7.3 to 0.8.0 (minor - a new feature)

### 2026-12-24 (v0.7.3, no focus ring on the sidebar button 12:31)

- fixed: with keyboard navigation on in the system settings, closing the sidebar while its list had the focus put the focus on the sidebar button, whose ring stayed after the sidebar reopened
- the sidebar button and the close buttons of the tabs no longer take the focus; command b and command w do the same from the keyboard
- closing the sidebar gives its focus to the note, and without tabs the focus starts in the sidebar's list
- version bump: 0.7.2 to 0.7.3 (patch - bug fix)

### 2026-12-24 (v0.7.2, sidebar shortcut is command b 12:25)

- show sidebar is on command b instead of control b, which was a typo in the request; control b moves the caret back one character again
- no further version bump: 0.7.2 isn't committed yet

### 2026-12-24 (v0.7.2, sidebar shortcut 12:23)

- view, show sidebar (control b) opens and closes the sidebar, which only the title bar button did before; the item reads hide sidebar while the sidebar shows
- the item goes to the window controller instead of straight to the split view controller, which isn't in the responder chain while the window itself has the focus
- control b no longer moves the caret back one character in text, as macos and emacs do; the arrow key still does
- version bump: 0.7.1 to 0.7.2 (patch - a small addition within the current app phase)

### 2026-12-24 (v0.7.1, light blue app icon 12:16)

- the app icon is now interdict's own, the black calligraphic capital i, on light blue (#bedcf2) instead of eggshell white; it replaces the n from earlier today, which didn't look good
- the background color alone tells the two apps apart
- no further version bump: 0.7.1 isn't committed yet

### 2026-12-24 (v0.7.1, app icon 12:11)

- the app has an icon: interdict's eggshell white rounded square with a black calligraphic capital n instead of the i, so the two apps look like siblings
- scripts/make-icon.swift, adapted from interdict's, renders every size into the new asset catalog; the n is as tall as interdict's i and just fits the width limit of 80 percent of the square
- the icon uses a font bundled with macos; before public distribution, check its license or redraw the letter, as noted for interdict
- version bump: 0.7.0 to 0.7.1 (patch - an icon, not an app phase)

### 2026-12-24 (v0.7.0, slopctl templates and section fences 12:05)

- slopctl update added the github-workflow skill and its section in agents.md, updated the recent-updates skill to 1.1, and put fence lines around the template sections in agents.md, so slopctl can refresh each section on its own
- fixed: the mission statement, technology stack, and best practices sections had no fence lines, so slopctl skipped them on every update; the fences now go around the existing text, which is unchanged
- the three sections are marked as reviewed with slopctl resolve, because their templates hold only placeholders
- session protocol stays outside the fences, since no template covers it
- no version bump: no code changed

### 2026-12-20 (v0.7.0, intertext 0.20.0 pushed 23:41)

- intertext phase o (italic, underline, strikethrough, 0.20.0) is committed and pushed; internote builds against intertext develop at bdff4c6 again, no longer the local checkout

### 2026-12-20 (v0.7.0, italics and hidden emphasis markers 23:38)

- found: org emphasis showed without italics, because intertext's text styles had no italic, underline, or strikethrough; added them in intertext 0.20.0 (phase o), not committed yet
- the notes theme turns them on for emphasis, underline, and strikethrough; families without an italic face lean instead
- decision: inline emphasis markers are hidden, as emacs hides them with org-hide-emphasis-markers, and show dimmed on the paragraph the caret is in, so the caret never steps over invisible characters there
- internote builds against the local intertext checkout (project.yml path ../intertext) until intertext 0.20.0 is pushed; then it goes back to the github develop branch
- tests: 4987 of 4987 app lines covered

### 2026-12-20 (v0.7.0, no break spaces in checkboxes 23:26)

- found: the checkbox in the gruenkohl note wasn't recognized because a no break space (u+00a0) followed the brackets; german keyboards type brackets with option, and option space types a no break space; org and emacs don't take it as list markup either, so the parser is right
- the editor turns a no break space typed in list markup into a space, and the capture panel normalizes the markup of every line it saves; no break spaces elsewhere, as in 2 kg, stay
- tests: 4895 of 4895 app lines covered

### 2026-12-20 (v0.7.0, source paragraph and character spacing 23:11)

- the source pane has paragraph spacing and character spacing; paragraph spacing goes to blank lines, since every source line is its own paragraph, and character spacing is tracking as for notes
- fixed: the source pane's labels were cut off; its wider menus and preview overflowed the fixed 640 point pane width, so the labels were squeezed; menus are now 185 points and the preview 250, and source lines in the preview scroll sideways instead of wrapping
- tests: 4862 of 4862 app lines covered

### 2026-12-20 (v0.7.0, source view and source font 23:04)

- decision: the title changes in the note's source, not in the normal view; view, show source (command period) switches the active tab between the note and its whole source with properties and keywords, and back
- the source is edited like the note: the same replacements reach intertext; the caret keeps its place across the switch; a note's first edit shows its new id in the source right away
- settings has a second typography pane, source, with a monospaced font menu, text size and line spacing; the font menu lists sf mono and every installed fixed pitch family; triplicate a code is the default where installed, else sf mono
- tests: 4804 of 4804 app lines covered

### 2026-12-20 (v0.7.0, tab close button and double click 22:49)

- fixed: the close button of a tab did nothing; the tab's click gesture recognizer took the click first and selecting the tab rebuilt the tabs, removing the button mid click; tabs now select in their own mouse down
- a double-click on a note in the sidebar opens it in a new tab; the first click has already shown the note in the active tab, which gets its previous note back; a double-click on an entry opens or closes it
- tests: a hit test confirms clicks on tab controls under the transparent system title bar reach them; 4568 of 4568 app lines covered

### 2026-12-20 (v0.7.0, title bar measured from rex 22:40)

- the title bar is now drawn by the app instead of a toolbar, which is fixed at 38 points and dims its content in inactive windows; only the window buttons are the system's, moved to rex's places
- every size, position and color was measured from the rex screenshot at the pixel level and checked against renders of the window: bar, hairline, window buttons, the rectangle stack symbol at 14 points, the capsule track and tabs, the shadow, the program style badge, and the 13 point titles
- found: off screen renders store srgb values in png files tagged with the display profile, so comparisons use raw pixels for renders and srgb for screenshots
- removed: the new note button, matching rex; new note stays in the file menu
- tests: 4535 of 4535 app lines covered

### 2026-12-20 (v0.7.0, rex title bar, tab restore, window frame 22:25)

- the title bar matches rex: a light title bar, one rounded track for the tabs with the active one a white pill with a soft shadow, icons in bordered badges, titles that fade out, close buttons only under the pointer, and the stacked window symbol as the sidebar toggle
- fixed: command click never opened a new tab, because the outline view sends its action on mouse up and only mouse down was checked
- the app no longer starts with an empty tab: without tabs the pane shows a placeholder; the open tabs and the active one are saved and reopened at launch, skipping notes that are gone
- the main window remembers its size and position across launches through the preferences, not frame autosave, so tests never touch the user defaults
- tests: 4446 of 4446 app lines covered

### 2026-12-20 (v0.7.0, note tabs and rex title bar 22:13)

- decision: several notes can be open at once, one tab each; every tab has its own editor with its own caret, undo history and conflict banner, and a note is open in at most one tab
- the title bar follows rex: one compact row across the window with the window buttons, the sidebar toggle, rounded tabs with the active one raised, and new note; the window title is hidden
- clicking a note opens it in the active tab, command click and open in new tab open a new one; new tab, close tab, close window and next and previous tab have menu items and shortcuts; a note removed from disk closes its tab; the active tab's note is revealed in the sidebar
- removed: the sidebar no longer closes the editor when the selected note disappears; tabs follow removals themselves
- checked by rendering the window frame with two tabs in a throwaway test
- tests: 4262 of 4262 app lines covered

### 2026-12-20 (v0.7.0, sidebar search field 22:02)

- decision: the search field moved from the toolbar to the top of the sidebar; typing filters the tree, every entry narrowed to the notes whose text matches with prefix matching
- find shows a collapsed sidebar and focuses the field; the sidebar has the sidebar material behind the field and the tree
- tests: 3867 of 3867 app lines covered

### 2026-12-20 (v0.7.0, sidebar fonts 22:00)

- open items in the sidebar used the checkbox title font, 13 points, while the other rows use the sidebar font, 11 points at the small sidebar size
- open items are now a checkbox without a title and a label; every row title takes its font from the sidebar size in system settings, since the outline view adjusted only some cells itself

### 2026-12-20 (v0.7.0, mail style sidebar 21:58)

- sidebar rows follow the apple mail sidebar: accent colored outline symbols, counts in gray pills at the trailing edge and hidden at zero, small bold gray section headings
- checked by rendering the sidebar to an image in a throwaway test; the title bar still spans the whole window as decided before, unlike mail where the sidebar runs to the top

### 2026-12-20 (v0.7.0, two column main window 21:42)

- decision: the main window has two columns, the sidebar and the editor; the note list is gone and the title bar and toolbar span the whole window
- the sidebar is a tree: library, contexts and tags, each entry with its count and its notes behind a disclosure triangle; open todos holds the notes with their open items as checkboxes
- search narrows every entry, opens the entries with matches and counts them; open entries and the selection survive reloads by key
- removed: noteListViewController, noteCellView, noteRowText, noteListRow and noteTableView; the excerpt and details line of list rows went with them
- tests: 281 tests, 3775 of 3775 app lines covered

### 2026-12-20 (v0.7.0, phase b6 source editor 21:15)

- user test: several new lines and return at the start of a line still failed; the presentation editor did too little of what a text editor does
- decision: the editor holds the note source from the body on and edits it natively, replacing the rendered presentation and command routing from the plan; the plan, agents.md and the b6 checklist are updated
- every text change goes to intertext as the same source replacement through notesLibrary.replace; changes from disk, conflicts and ticks replace the differing text as one undoable edit
- styling maps the presentation back onto the source; markup stays visible but dimmed; the property drawer and keyword lines at the top stay hidden
- one undo manager per open note; return continues lists; shift-return inserts a plain newline
- removed: noteRenderer, editorLayout, renderedBlock and the display-only empty line
- tests: real key events for typing, return, backspace, undo and dead keys; 284 tests, 3798 of 3798 app lines covered

### 2026-12-20 (v0.7.0, phase b6 editor fixes 20:55)

- user test of the editor: undo did nothing, dead keys failed, the caret kept jumping to the top left, and return seemed to do nothing
- cause: every list reload after an autosave or index update reselected the note row, and the editor closed and reopened the note about once a second, which reset the caret, lost the undo history and broke compositions. the editor now ignores a request for the note it already shows, and the list reports no selection while it reloads
- cause: blank lines are not presentation blocks, so return in a paragraph left the caret on the next block. the editor now shows a display-only empty line at the caret until the next change or caret move
- found: the capture panel wrote shift-return as u+2028 into the note file; capture drafts now turn line and paragraph separators into newlines. the first test note still holds a u+2028 and stray typing from the bugs and was left untouched
- tests: real key events in a window for typing, return, backspace, undo and dead keys; 298 tests, 4003 of 4003 app lines covered

### 2026-12-20 (v0.7.0, phase b6 editor 20:50)

- intertext phase n (typography properties, 0.19.0) is done and pushed; internote builds against intertext develop at c1393df
- ported interdict's typography: settings, the typography pane with a sample note preview, a font provider for the reserved system families, the plan's theme rules, and the attribute mapping
- the editor shows the selected note's presentation in a textkit 2 text view with list markers, checkbox attachments, todo keywords, and right-aligned tags, and runs every edit through intertext: typing, deleting, return and backspace that know lists and headings, paste, copy of source text, intertext undo and redo, and input method composition
- checkboxes are links the text view handles itself; clicking one ticks it with its parents and counters
- id: and file: links open notes, other links their default app; changes from emacs reload the note; the conflict banner sits above the text
- decision: analysis runs synchronously on the main actor, since an incremental update takes about a millisecond, so shown text and caret mapping never disagree
- found and fixed: inserting a note's id before a select command put the caret in the wrong place; a new view's caret sat inside the property drawer; a test that clicked a text view spun the test host at full cpu in nstextview's mouse tracking loop, so checkboxes became links and no test sends mouse events
- tests: 289 tests, 3948 of 3948 app lines covered; a keystroke in a 100 kib note takes under 16 ms in the debug test build; undo restores the exact bytes; opening and closing a note leaves its file unchanged
- version bump: 0.6.0 to 0.7.0 (MINOR - phase b6)

### 2026-12-20 (v0.6.0, phase b5 acceptance 19:50)

- the maintainer ran the signed debug build of phase b5 and found it fine for now

### 2026-12-20 (v0.6.0, phase b5 main window 19:40)

- the main window is a split view: a source-list sidebar with library entries, contexts, and tags with counts; the note list with title, excerpt, and details; and a note pane that shows the selected title until the editor arrives in b6
- the toolbar searches within the sidebar selection and starts a new note in the selected context; find focuses the search field
- open todos lists the open items under their notes with working checkboxes; ticking one writes only the checkbox and its parents and counters, or flips a todo heading to done, and the item leaves the list once the index follows
- closed notes are edited only while the file is at the version the index read; otherwise the index catches up and the tick is refused
- delete moves the selected note to the trash; the watcher then removes it from the library and the index
- reloads coalesce over 100 ms, because a folder scan reports every note
- tests: 235 tests, 2628 of 2628 app lines covered
- version bump: 0.5.0 to 0.6.0 (MINOR - phase b5)

### 2026-12-20 (v0.5.0, phase b4 acceptance 19:10)

- the maintainer captured a note on the signed debug build (20261220T190409-this-is-my-first-note.org in the notes folder) and approved the commit

### 2026-12-20 (v0.5.0, phase b4 capture panel 19:05)

- added the capture panel: a nonactivating floating panel on the screen under the pointer, on every space and over full-screen apps, so focus returns to the previous app when it closes
- the first line with text becomes the title, the rest the body; a context combo box and a tag token field complete from the index; ⌘↩ saves, ⌘L toggles a checklist line, escape keeps the draft
- the global capture shortcut and file › new note open the panel; new notes get the plan's org shape and a timestamped, ascii-folded file name, written without ever replacing a file and indexed at once
- decision: the context starts as the settings default, else the last saved context, unless the caller names one
- decision: the reading font is the system serif at 20 pt until the typography settings are ported
- tests: 201 tests, 2056 of 2056 app lines covered; the live environment's clock, id generator, and shortcut registry are tested directly now that the test host runs without the delegate
- version bump: 0.4.1 to 0.5.0 (MINOR - phase b4)

### 2026-12-20 (v0.4.1, test host without the app delegate 19:10)

- main.swift installs no app delegate when xctest launches the app as the test host, so test runs never open the real notes folder, index, or recovery journals
- rationale: the test host shares the app's bundle id and defaults, so it started the live app on the maintainer's notes; the maintainer approved this one test-only branch
- the test that expected the host's delegate to be an appdelegate now expects none
- version bump: 0.4.0 to 0.4.1 (PATCH - test isolation, no behavior change in the app)

### 2026-12-20 (v0.4.0, phase b3 acceptance 19:00)

- on the signed debug build, deleting the index and relaunching rebuilt an identical, valid index (schema version 1); the maintainer's notes folder has no org files yet, so the rows were empty
- an automated test covers the same check with notes: indexing a folder, deleting the database, and indexing again gives the same rows, counts, open items, and search results
- open point: the test host is the app itself, so each test run starts the live app on the real notes folder and writes the real index; it only reads notes, but replays any real recovery journals

### 2026-12-20 (v0.4.0, phase b3 sqlite index and search 18:50)

- intertext phases l (checkboxes and statistics cookies, 0.17.0) and m (file tags and plain text, 0.18.0) are done and pushed; internote builds against intertext develop at e0a2c0c
- added the sqlite index in store/: sqliteconnection with a statement cache, transactions, and errors with code and message; the plan's schema in wal mode with user_version 1; noteindexstore as an actor with one transaction per note, skipping unchanged disk versions
- queries for all notes, inbox, a context, a tag, and open todos, newest first; sidebar counts; open todo items by note; search with quoted prefix terms, bm25 weights 0, 5, 1, 2, and marked snippets, within the sidebar filter, limit 200
- noterecord extraction from the intertext document: title, context, tags, todos, body text, and created date from :CREATED: or the file
- noteindexer feeds the store from library events in order and reconciles after the first scan; the library now emits indexed after every save and reindexes before reloaded; a folder switch starts the index empty; the app runs without an index if it can't be opened
- found and fixed: flush after shutdown waited forever; a crash storm in tests came from mixing xcodebuild settings, which left a stale test bundle (recorded in agents.md)
- tests: 148 tests, 1635 of 1635 app lines covered; kartof finds kartoffeln, muller finds müller, and every list query over 1000 notes takes under 50 ms
- version bump: 0.3.0 to 0.4.0 (MINOR - phase b3)

### 2026-12-20 (v0.3.0, phase b2 acceptance 19:15)

- the maintainer ran the signed debug build of phase b2 and approved the commit
- seeing an emacs edit in the note's text and recovering after a kill mid-edit need the editor; until b6 they are covered only by the automated tests, which use real files and fsevents

### 2026-12-20 (v0.3.0, phase b2 intertext host 19:00)

- added notesLibrary, the intertext host for one notes folder: folder scan, fsevents watcher, saves checked against the disk version, conflicts, id insertion before the first edit, and recovery journals, with notefiles, recoverystore, and filewatcher in library/
- the app starts a library once a folder is known, saves every note on ⌘s, on closing the main window, and before quitting, and switches libraries when the folder changes in settings; the main window subtitle counts the notes until b5
- added the conflict banner component for b6
- decisions: the id is inserted before the first edit instead of on opening, so opening and closing a note leaves it byte for byte unchanged; recovery journals are throttled to once per second instead of debounced, so continuous typing is journaled; failed journals are kept
- found and fixed with tests: paths under /private/var lost their prefix only while the file existed, which broke removals there, and a waiting save spun on the main actor when two saves of one note overlapped
- intertext did not compile under xcode's build system; fixed in intertext 0.16.1 with the maintainer's approval
- tests: 1035 of 1035 app lines covered; 1000 notes index well under 2 s in the debug test build
- version bump: 0.2.0 to 0.3.0 (MINOR - phase b2)

### 2026-12-20 (v0.2.0, phase b1 acceptance 18:00)

- manual acceptance on the signed debug build passed: the first start shows only the welcome window, choosing a folder opens the main window, and the folder, capture shortcut, and default context survive a relaunch
- ./build.sh and ./build.sh --test pass; phase b1 is done

### 2026-12-20 (v0.2.0, regenerated signing profile 17:45)

- the internote macos profile was regenerated with the 2025 developer id certificate and installed as 9d8ac1e6-9a07-447f-acb7-8687bc5e3ca5; the old profile beb252c5 was removed from the profiles folder
- ./build.sh now produces a debug app signed with developer id application, team 8j2g689fcz, and the hardened runtime
- acceptance on the signed debug build: with no folder chosen, launching opens only the welcome window; choosing a folder and settings surviving a relaunch still need a manual check, because they go through the open panel
- version bump: none (signing setup only)

### 2026-12-20 (v0.2.0, phase b1 project skeleton and settings 17:30)

- added the xcodegen project (project.yml), build.sh, exportoptions.plist, the coverage gate, and version, all adapted from interdict without sparkle, entitlements, or an info.plist file
- appkit shell: main.swift, appdelegate, a code-built main menu (new note, find, notes window, settings), and an empty main window
- first start shows only a welcome window that cannot be closed until a notes folder is chosen; the folder is stored as bookmark data, refreshed when stale, and the welcome window returns when the bookmark no longer resolves
- settings window with a general pane: notes folder with change button, capture shortcut recorder (default control option n), and default capture context
- added system/ for protocol adapters and interface/welcome/ for the first-start window; new note and find open the main window until b4 and b5
- tests: 464 of 464 app lines covered, swift format lint clean, ./build.sh --test passes
- acceptance on the signed debug build is pending: the internote macos profile holds the 2024 developer id certificate, which is not in the keychain, so ./build.sh fails until the profile is regenerated with the 2025 certificate
- version bump: 0.1.0 to 0.2.0 (MINOR - first app phase)

### 2026-12-20 (v0.1.0, intertext host caption and ci postponed 16:40)

- the plan's architecture diagram caption says intertext host instead of the old name squid host
- the ci workflow is postponed until there is something to present; ./build.sh --test is the only gate until then
- rationale: the rename left one stale name behind, and ci secrets and workflows are not worth setting up before the app shows anything
- version bump: none (documentation only)

### 2026-12-20 (v0.1.0, xcodegen build workflow 16:25)

- the app is built with xcodegen: project.yml is the only place for targets, schemes, packages, and build settings, and the generated internote.xcodeproj is never edited
- xcodegen generate runs after every change to project.yml, version, or the source file layout; build.sh and ci regenerate before every xcodebuild call
- rationale: make the generation workflow explicit, as in interdict, so the generated project never drifts from project.yml
- version bump: none (no code yet)

### 2026-12-20 (v0.1.0, license, branch, and signing profile 16:15)

- internote is mit licensed; license copied from interdict, holder without a year
- all work happens on the new develop branch, never on main
- the developer id provisioning profile internote macos is installed locally under its uuid and never committed
- added .gitignore as in interdict, for build output, the generated xcode project, finder metadata, local claude settings, and provisioning profiles
- rationale: settles the open points from the initial setup before the first commit
- version bump: none (no code yet)

### 2026-12-20 (v0.1.0, project instructions from the implementation plan)

- filled the agents.md placeholders (mission, technology stack, development guidelines, security, testing, documentation) from docs/internote — implementation plan.md
- internote follows interdict's project conventions where the plan is silent; the org files stay the only source of truth and sqlite is a derived index
- license left undecided in agents.md until the maintainer chooses one
- rationale: give every session the plan's decisions without rereading the whole plan
- version bump: none (documentation only, no code yet)

### 2025-10-05 (v0.1.0, initial setup)

- initial AGENTS.md setup
- established core coding standards and conventions
- defined repository structure and governance principles
