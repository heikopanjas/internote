# Features implementation plan

This plan turns the open items of the note "Features & Ideas" (context `@Internote`) into steps that can be done one at a time. Section numbers such as §7.1 are the note's. The order was agreed on 2026-12-27.

## Steps

| Step | Subject | Note | Status |
| --- | --- | --- | --- |
| **A** | **Reading** | | |
| 1 | Line length | §7.1 | Done, 0.17.0 |
| 2 | Hanging indents and clear list levels | §7.1 | Done, 0.18.0 |
| 3 | Heading spacing | §7.1 | Done, 0.19.0 |
| **B** | **Formatting and shortcuts** | | |
| 4 | ⇧⌘B for the sidebar | §3 | Done, 0.20.0 |
| 5 | Bold, italic, and more from the keyboard | §2 | Done, 0.20.0 |
| **C** | **Structured query** | | |
| 6 | Query language | §5 | Done, 0.20.1 |
| 7 | Queries on the index | §5 | Done, 0.20.2 |
| 8 | Query popup, ⇧⌘F | §3, §5 | Done, 0.21.0 |
| **D** | **Folding and structuring** | | |
| 9 | Outline of a note, and moving up and down | §4 | Done, 0.22.0 |
| 10 | Changing the level | §4 | Done, 0.23.0 |
| 11 | Folding prototype | §4 | Done: it works |
| 12 | Folding | §4 | Done, 0.24.0 |
| **E** | **AI settings** | | |
| 13 | API keys in the keychain | §1 | Done, 0.24.1; sync to a second Mac to be checked in step 15 |
| 14 | Providers and models | §1 | Done, 0.24.2; with a real key to be checked in step 15 |
| 15 | AI tab | §1 | Done, 0.25.0; works with real keys; the second Mac to be checked by the maintainer |
| **F** | **AI query** | | |
| 16 | Request and streamed answer | §6 | Done, 0.25.1 |
| 17 | What is sent along | §6 | Done, 0.25.2; the popup that shows it is step 18 |
| 18 | AI popup, ⇧⌘I | §3, §6 | Done, 0.26.0; checked with both providers |
| **G** | **Links in AI queries** | | |
| 19 | Tool calls and the agent | | Done, 0.26.5 |
| 20 | Reading links | | Done, 0.26.6 |
| 21 | Asking in the popup | | Done, 0.27.0; checked with both providers |
| 22 | Websites that are always allowed | | Done, 0.28.0; any page there since 0.28.1 |
| **H** | **Tables** | | |
| 23 | Tables in Intertext | §7.3 | Done, Intertext 0.21.0 |
| 24 | Drawing | §7.3 | Done, 0.29.0 |
| 25 | Selecting, typing, and AI answers | §7.3 | Done, 0.29.0; to be tried by the maintainer |
| **I** | **Access for AI models** | | |
| 26 | Properties and access | §8 | Done, 0.29.3 |
| 27 | AI queries respect it | §8 | Done, 0.30.0; to be tried by the maintainer with real models |
| 28 | Badge and menu | §8 | Done, 0.31.0; to be tried by the maintainer |
| **J** | **Internote's own keywords** | | |
| 29 | Sharing as a keyword | §8 | Done, 0.32.0 |
| 30 | The modification date | | Dropped by the maintainer on the day it was built, 0.33.1 |
| **K** | **Note properties** | | |
| 31 | Popup for a note's properties, ⇧⌘P | | Done, 0.35.0; more room and the sidebar's font since 0.35.1 |
| 32 | Settings for properties, and where the sharing shows | | Done, 0.36.0; to be tried by the maintainer |
| 33 | Where contexts and tags show | | Done, 0.37.0; part of step 34 since 0.38.0 |
| 34 | A place for every property | | Done, 0.38.0; the sharing in the line of the others since 0.38.1 |
| **L** | **Reading as a whole** | | |
| 35 | Typography presets | §7.4 | Done, 0.39.0 |
| 36 | Paper tones and contrast | §7.4 | Done, 0.40.0; two more tones since 0.40.2 |
| 37 | Pages for print | §7.4 | Done, 0.41.0 |
| 38 | Print and export as PDF | §7.4 | Done, 0.41.0; to be tried by the maintainer |
| **M** | **Finding the way** | | |
| 39 | Back and forward | | Done, 0.42.0; to be tried by the maintainer |
| 40 | Help window | | Done, 0.43.0; to be tried by the maintainer |
| 41 | The pages of the manual | | Done, 0.43.0; to be read by the maintainer |
| 42 | Practice note | | Done, 0.44.0; to be tried by the maintainer |
| **N** | **Lists and links** | | |
| 43 | List items and checkboxes from the keyboard | | Done, 0.45.0; to be tried by the maintainer |
| 44 | Following links to headings | | Done, 0.46.0; to be tried by the maintainer |
| 45 | Drawers below headings | | Done, 0.47.0; to be tried by the maintainer |
| 46 | Link field, ⌘L | | Done, 0.48.0; to be tried by the maintainer |

Parts can't be swapped freely: step 5 needs ⌘B from step 4, step 18 reuses the popup of step 8, and F needs E. Within a part, the steps build on each other.

## Every step

- [ ] Settle the step's open decision first, if it has one
- [ ] Write the tests with the code; load the skills `AGENTS.md` names
- [ ] `./build.sh --test` passes: lint, String Catalog, 100% line coverage, a keystroke in a 100 KiB note under 16 ms
- [ ] Look at the result as a rendered image or in the Debug build
- [ ] Update `Docs/Internote software specification.md`, `UPDATES.md`, `README.md` where a feature or shortcut changes, the status above, and `VERSION` (MINOR for a feature, PATCH for a fix)
- [ ] The maintainer tries the Debug build, then asks for the commit

Two rules hold throughout: files change only through edits of the user, and what is only drawn never reaches a file.

## Decisions

Each has a default, which applies unless the maintainer says otherwise before the step starts.

| # | Before step | Question | Default |
| --- | --- | --- | --- |
| 1 | 1 | Can the line length be changed? | Decided: one menu in Settings › Typography with Narrow, Normal, Wide, Full Width, and Custom with a slider |
| 2 | 5 | Which other formats get a shortcut? | Decided: underline ⌘U, strikethrough ⇧⌘X, code ⇧⌘C |
| 3 | 10 | ⌥← and ⌥→ move the caret by a word on every Mac. Should they change the level instead on headings and list items? | Decided: yes, as the note asks; ⌃← and ⌃→ are often taken by macOS for spaces |
| 4 | 10 | Does changing a heading's level take its subtree along? | Decided: yes |
| 5 | 12 | Are folded headings remembered? | Decided: while the note is open in its tab. Never in the file |
| 6 | 13 | Does "shared key chain" mean only synced through iCloud, or also shared with Interdict? | Decided: synced only, with keys of Internote's own |
| 7 | 18 | What can be done with an answer? | Decided: read it, copy it, insert it at the caret, or save it as a new note |
| 8 | 21 | Is the user asked before a model reads a link? | Decided: before each one, notes and web pages alike |
| 9 | 20 | Which links may a model follow? | Decided: those in the message and its notes, and those in what it has read; an address it made up only on websites that are always allowed |
| 10 | 22 | What does an allowed website cover? | Decided: its pages and those of its subdomains, never notes |
| 11 | 26 | How does a note say whether it may go to a model? | Decided: the property `ACCESS` in its drawer with `public`, `protected`, or `private`, shown as locks instead of the colors of the note |
| 12 | 26 | What counts for notes without it? | Decided: `protected`, which can be changed for all of them in Settings › AI |
| 13 | 27 | Is a public note read through a link without a question? | Decided: yes, when the note itself says so |
| 14 | 29 | Where do values go that Emacs and Org don't know? | Decided: into `#+INTERNOTE_…` lines, never into the property drawer. `:CREATED:` is the one exception, since Emacs users agree on it. So `ACCESS` became `#+INTERNOTE_SHARING`, a name for more than AI |
| 15 | 30 | Is the modification date in the note too? | Decided: no. Every program that saves a file sets its date, but only Internote would set a line in the note |
| 16 | 31 | What is left of the lock beside the title, and what does the popup show? | Decided: the lock goes, also in the New Note panel, which gets the button and the popup too. The popup shows the sharing, the dates, the file, and the size |
| 17 | 32 | Where does the sharing show? | Decided: in any of the popup, the sidebar, and the upper right of the note, at first only the popup. In the sidebar only for notes with one of their own, which can be changed in the context menu there |
| 18 | 34 | Where does each property show? | Decided: in the popup, in the note header, or in both. The dates, the file, and the size are one quiet line in the header; the lock in the sidebar has a checkbox of its own |
| 19 | 35 | Which typography presets are there? | Decided: Standard, Book, Modern, and Compact. Bullets and checkboxes stay as chosen |
| 20 | 36 | How far does a paper tone reach? | Decided: one tone for the whole window, or one each for page, title bar, and sidebar |
| 21 | 36 | What about dark mode? | Decided: it isn't supported. The app is always light, and the lighter text in dark mode is dropped |
| 22 | 37 | What is on a printed page besides the text? | Decided: title and header line on the first page, without the sharing, a small title on the others, and the page number |
| 23 | 38 | May a private note be printed? | Decided: yes, after a question each time |
| 24 | 39 | Is there a way back from a link? | Decided: yes, before the manual. Each tab has a history of every note it showed, with two arrows before the tabs |
| 25 | 40 | Where does the manual show? | Decided: in a Help window of its own, only to read. Its org files ship in the app and never get into the notes folder |
| 26 | 42 | Can people try things out? | Decided: yes, with a practice note that is only made when someone asks for it |
| 27 | 43 | Which keys make lists? | Decided: ⌥⌘L a list item and ⇧⌘L a checkbox. ⌘I stays italic and ⇧⌘I the AI query |
| 28 | 46 | How are links written? | Decided: by ID; to a note without one by its file name, so that file isn't changed |
| 29 | 46 | When does a heading get an ID? | Decided: when something links to it, not when it is created |
| 30 | 44 | What if a link's target is gone? | Decided: a short message says so, and the note opens at its top as far as the link still names one |

---

## A. Reading

### Step 1: Line length

Text runs the full width of the window. It gets a column of about 90 characters, centered; the first try with 70 was too narrow for the maintainer.

- [x] `LineLength` in `Text/` with its characters per line: Narrow 75, Normal 90, Wide 110, Full Width, or 40 to 160 with a slider; stored by `Preferences`, a menu in the Typography pane
- [x] Column width from the font in use: the average width of ordinary text × characters, so it follows font, size, and character spacing
- [x] `MarkupTextView` centers the column through `textContainerInset` whenever its width changes, never below today's margins
- [x] `NoteHeaderView` takes its inset from the text, so title and chips stay above the column
- [x] Editor and capture panel use it; the source view keeps the full width

**Done when** the column keeps its width and center while the window is resized, the title lines up with the text at every size, a narrow window looks as today, and the scroll position stays while resizing.

### Step 2: Hanging indents and clear list levels

A wrapped line starts under the bullet, and nested lists move in by only two narrow spaces.

- [x] `NoteStyler.styleParagraphs` sets `headIndent` to the drawn width of the item's start: indentation, bullet or checkbox or number, and the space after it
- [x] Measure what is drawn, not the source: hidden bullets have no width, checkboxes that of their symbol
- [x] Each level moves in by a fixed step (24 points at the medium size). The spaces of the source are drawn as empty attachments of the right width, so the caret can still stand there; spaces with `.kern` were stretched in justified text, and TextKit ignores tab stops in lines it hyphenates
- [x] Hard-wrapped lines of an item line up with its text
- [x] Bullets, numbers, checkboxes in all sizes, and As Typed

**Done when** wrapped lines line up with the item's text on three levels in every bullet and checkbox style, `10.` lines up like `9.` does with its own text, and typing spaces before an item still nests it.

### Step 3: Heading spacing

- [x] First check what is there: TextKit adds no space at the top of a note, and a blank line plus the heading's margin made 49 points instead of 26
- [x] A heading right after another one stays closer, at half the space
- [x] One rhythm: spaces as multiples of the line height in use, larger above a heading than below it
- [x] A blank line before a heading counts toward its space instead of adding to it
- [x] No extra space above the first line of a note
- [x] Update the theme table in `Internote — implementation plan.md`

**Done when** notes with and without blank lines around headings look alike, and the space above a heading is visibly larger than below at every text size and paragraph spacing.

## B. Formatting and shortcuts

### Step 4: ⇧⌘B for the sidebar

- [x] `MainMenu`: Show Sidebar gets ⇧⌘B; ⌘B is free
- [x] README and the shortcut's tests

**Done when** ⇧⌘B opens and closes the sidebar and ⌘B does nothing yet. Can be committed together with step 5.

### Step 5: Bold, italic, and more from the keyboard

- [x] A Format menu with Bold ⌘B, Italic ⌘I, and the formats of decision 2, sent up the responder chain; the item is checked while the caret is in that format
- [x] `EmphasisEdit`, pure functions like `HiddenText`: the replacement that adds or removes a format for a range
- [x] Without a selection it applies to the word at the caret; between words it is on for what is typed next, until it is turned off or the caret moves
- [x] Two formats on the same words, `/*both*/`, which Intertext read wrong until 0.20.1
- [x] Org allows markers only at word boundaries: spaces at a selection's ends stay outside, and part of a word grows to the whole word
- [x] A selection over several paragraphs or list items marks each on its own, without bullets, checkboxes, and stars
- [x] Overlapping formats, a second press to remove one, and a selection that is only partly formatted
- [x] Editor, capture panel, and source view; one step to undo

**Done when** every format can be put on and taken off again with the exact bytes from before, and Emacs shows the same formatting.

## C. Structured query

### Step 6: Query language

`@Home and (#shopping or milk) not "oat milk"`

- [x] `Query` in `Model/`: a tree of context, tag, word, phrase, AND, OR, and NOT
- [x] Parser: operators in capitals or not, words side by side mean AND, NOT binds before AND before OR, parentheses group
- [x] Names compare by `Mention.key(_:)`, so umlauts and hyphens work as in the sidebar
- [x] A word finds every word that starts with it, as in the sidebar; text in quotes, German ones too, must match exactly
- [x] Errors say what is wrong and where, such as a missing parenthesis; an unfinished query is no error while it is typed

**Done when** tests cover precedence, nesting, quotes, operators as ordinary words in quotes, and every error.

### Step 7: Queries on the index

FTS5 has these operators for words, but contexts and tags are in tables of their own. So each part becomes its own condition, combined in SQL.

- [x] Contexts and tags as in `NoteFilter+SQL`; words, with a `*` for their beginning, and phrases as `n.rowid IN (SELECT rowid FROM notes_fts WHERE notes_fts MATCH ?)`, all values bound
- [x] `NoteIndexStore.notes(matching: Query)` with the Trash left out, the most relevant first when there are words, else the newest
- [x] A snippet with the match marked, as in search

**Done when** results equal a plain search of the same notes in a test with every operator, and a query over 5,000 notes takes less than 50 ms.

### Step 8: Query popup, ⇧⌘F

- [x] A popup that hangs from its title bar button, for queries now and AI later: a field on top, content below, Escape and a second ⇧⌘F close it
- [x] The title bar's `rectangle.stack` button and a menu item open it too
- [x] Results as typed, with title, contexts, and snippet; arrows select, Return opens, ⌘Return opens a new tab
- [x] `@` and `#` offer names from the picker's list and complete them in place; today's picker takes a name out of the text, so it needs a second way to finish
- [x] The error or the number of results below the field; the last query is there when the popup opens again

**Done when** a query can be written, corrected, and its note opened without the mouse, and VoiceOver reads the results.

## D. Folding and structuring

### Step 9: Outline of a note, and moving up and down

Intertext has no commands for this. They start as pure functions in the app and can move there once another frontend needs them.

- [x] `Outline`: for a line, its heading or list item with everything below it, and the ones before and after on the same level
- [x] ⌥↑ and ⌥↓ swap it with its neighbor, as one replacement to undo; the caret stays in it
- [x] At the first and last place nothing happens; the numbers of a list stay in place
- [x] Elsewhere ⌥↑ and ⌥↓ move by paragraph as before
- [x] The last item of a file without a final newline

**Done when** a subtree with text, lists, and code blocks moves up and down again to the exact bytes from before.

### Step 10: Changing the level

- [x] ⌥← and ⌥→ (decision 3) take a star away or add one, with the subtree (decision 4); a heading stops at the first level
- [x] A list item moves in or out by the width of its parent's marker, with its children
- [x] Outside headings and list items the keys work as always

**Done when** Emacs reads the same structure after every change, and no change turns a heading into text.

### Step 11: Folding prototype

The riskiest step, so it is tried before it is built. TextKit 2 can leave paragraphs out (`textContentManager(_:shouldEnumerate:options:)`), and `MarkupTextView` is already the delegate.

- [x] A throwaway program: hide paragraphs, then check the caret, selection across a fold, scrolling, clicks, undo, and dead keys
- [x] Time folding a 100 KiB note
- [x] Write the result here and decide: this way, another, or not at all

**Done when** there is an answer, not a feature.

**Result (2026-12-27): this way.** Tried in a program of its own and then with the real editor. With `textContentManager(_:shouldEnumerate:options:)`, TextKit 2 leaves the paragraphs of a fold out of the layout; the text storage keeps them, so the file never notices.

| Question | Answer |
| --- | --- |
| Caret | ↑ and ↓ step over a fold. ←, →, a click at the end of the note, and ⌘↓ can end up inside one, where no caret shows: `setSelectedRanges` has to move it out, as it does for hidden markup |
| Selection, copying | A selection across a fold is drawn correctly and copies the hidden text too |
| Typing, dead keys, undo | Work beside a fold. The app has to move its folds along with every change before them |
| Deleting | Forward delete at the end of a folded heading joins it with its first hidden line, and Return there puts a line into the fold: both need a rule |
| Scrolling | Only the changed fold may be reported as edited, or the text jumps to the top. Laid out again and scrolled by the difference, the heading stays exactly in place |
| Time for 100 KiB, about 100 headings, debug build | One fold 5 ms, or 30 ms with its place kept; all folds 0.1 s; opening all 0.2 s. A key press takes as long as without folds |

Not tried: a real mouse, VoiceOver, and drag and drop across a fold.

### Step 12: Folding

- [x] Tab on a heading opens and closes its next level, ⇧Tab the whole subtree; elsewhere ⇧Tab still goes to the title, as today
- [x] A folded heading shows that it is, and a click there opens it
- [x] Whatever lands inside a fold opens it: a search result, a link, undo, a change from Emacs, moving the caret there
- [x] Copying and deleting a folded heading take its subtree along
- [x] Moving and changing the level (steps 9 and 10) keep the folds

**Done when** a long note can be folded, edited, and unfolded with its file unchanged but for the edits.

Return at the end of a folded heading starts a heading of the same level after it: any other line there would belong to the fold and be hidden at once.

Noted for later: a key press near the top of a note of 100 KiB takes 0.11 s in a debug build, with or without folds, and 6 ms further down.

## E. AI settings

Interdict has most of this. Its types are copied and adapted, as with typography.

### Step 13: API keys in the keychain

- [x] `Internote.entitlements` with `keychain-access-groups`; the provisioning profile allows `8J2G689FCZ.*`
- [x] `build.sh --test` builds without entitlements, or macOS won't start the ad-hoc signed test host
- [x] `KeychainStore`, `KeychainConfiguration`, and the `SecItemAPI` seam from Interdict, with `kSecAttrSynchronizable`, so keys sync through iCloud
- [x] A signed Debug build and a CI build start and can read and write a key

**Done when** a key saved on one Mac arrives on another, and no test touches the real keychain. The second Mac needs the maintainer.

Checked on 2026-12-27 with a small signed program of the same sources, entitlement, and profile: it saved, changed, read, and removed a dummy key in the real keychain, and the item was marked for syncing. The second Mac is checked once the AI tab can save a key, and the CI build with the next push.

### Step 14: Providers and models

- [x] `HTTPClient`, the Claude and OpenAI model lists (their messages come with step 16), `ModelCatalog`, and `EffortSupport` from Interdict
- [x] Look up the current models and effort levels before copying tables; don't rely on memory
- [x] Log provider, model, duration, and tokens (the last with step 16), never contents or titles

**Done when** both model lists load with a real key, and errors such as a wrong key or no network have a clear message.

Checked on 2026-12-27 against both real services with a fake key: both answered with 401, which is reported as a rejected key. The lists themselves need a real key, which the AI tab stores. Interdict should learn OpenAI's newer codes for spent credit too.

### Step 15: AI tab

- [x] An AI tab between Source and About, `APIKeyRow` for each provider, stored on Return
- [x] The provider in use, with a model and an effort menu; the models load when there is a key
- [x] A line on what is sent, and that it is sent only when asked for

**Done when** both providers can be set up, changed, and removed, and the tab says what is missing.

## F. AI query

### Step 16: Request and streamed answer

- [x] `AIQuery` holds message, attachments, provider, model, and effort, fixed when it is sent
- [x] Instructions for the answer: org format, in the language of the message, without a file header
- [x] Stream the answer, and let it be stopped; a stream that ends early is an error, and what arrived stays

**Done when** streams of both providers, written from their documentation, are read correctly in tests, cut-off ones included.

### Step 17: What is sent along

- [x] The selection, or else the current note with its unsaved edits
- [x] The notes of attached contexts and tags, without the Trash
- [x] A limit by size, with the newest notes first; the popup can say how many notes go along and what was left out
- [x] Nothing is sent before the user sees that list (step 18)

**Done when** tests show exactly what a request contains for each kind of attachment.

### Step 18: AI popup, ⇧⌘I

- [x] The popup of step 8 with a message field and the attachments as chips that can be removed
- [x] Opens with ⇧⌘I, the title bar's `sparkles.rectangle.stack` button, and a menu item; without a key it leads to the AI tab
- [x] The answer appears as it arrives, styled like a note
- [x] The actions of decision 7; inserting is one step to undo

**Done when** a question about a selection can be asked, answered, and the answer saved as a note without the mouse.

## G. Links in AI queries

Added on 2026-12-28, not from the note: a model can't open the links in what it gets, so Internote reads them for it.

### Step 19: Tool calls and the agent

- [x] One tool, `read_link`, in the requests and streams of both providers, only when there is a link
- [x] `AIAgent` asks, reads, and asks again; what the model wrote goes back unchanged
- [x] Limits: 12 requests for a question, and stopping ends it at once

**Done when** whole conversations of both providers, written from their documentation, are read correctly in tests, cut-off calls included.

### Step 20: Reading links

- [x] Only links that are written somewhere are opened, and none in the user's own network
- [x] Notes with their unsaved edits, never those in the Trash; web pages as text through libxml2
- [x] Limits: 10 links, 50,000 characters of a page, 200,000 characters together

**Done when** tests show that nothing is read unasked and that a made-up address is never opened.

### Step 21: Asking in the popup

- [x] A question for each link with its whole address: ⌘↩ allows, ⌘D refuses, Escape stops
- [x] The popup says beforehand that links will be asked about, and afterwards what became of them

**Done when** a question about a note with links can be answered without the mouse.

### Step 22: Websites that are always allowed

- [x] ⇧⌘↩ in the question allows a website and its subdomains for good
- [x] A list in Settings › AI to add and remove them
- [x] Pages that lead on to another website are asked about

**Done when** a page on an allowed website is read without a question, and nothing else is.

## H. Tables

### Step 23: Tables in Intertext

- [x] Rows, rules, and cells with their own inlines, also in list items, as org-element reads them
- [x] Their words are part of a note's plain text, and links in them are indexed

### Step 24: Drawing

- [x] Columns share the width, long cells wrap, and a table that is too wide gets smaller text before words break
- [x] Alignment by cookies or numbers, a semibold header, lines above, below, and under the header
- [x] Tables follow the line length, the window's width, and the Typography settings

### Step 25: Selecting, typing, and AI answers

- [x] The caret takes a table as a whole; nothing breaks or replaces one by accident
- [x] A table that is typed stays text until the caret leaves it
- [x] Links in cells open; AI answers may have tables

**Done when** a note with a table reads well at every width, and working beside the table leaves its source alone.

## I. Access for AI models

### Step 26: Properties and access

- [x] `NoteProperties` reads and changes any property in a note's drawer, and leaves every other byte as it is
- [x] `ACCESS` with its three values; an unknown value counts as private, and of several the strictest
- [x] The setting for notes without it

### Step 27: AI queries respect it

- [x] Private notes never go along: as the open note, as a selection from it, through contexts and tags, or through a link
- [x] The popup asks before it sends protected notes, once for each question; ⌘↩ sends them, ⌘D leaves them out, Escape goes back
- [x] A note that changes while the popup is open is looked at again

### Step 28: Badge and menu

- [x] A lock at the upper right of the header: closed for private, open for public, and open with a warning for protected; dimmer where the setting decides (colors until 0.31.1)
- [x] Its menu, and File › Access, in the editor and the capture panel; each choice is one step to undo

**Done when** no way leads from a private note to a request, and every note shows which access it has.

## J. Internote's own keywords

### Step 29: Sharing as a keyword

- [x] `NoteKeywords` reads and changes `#+INTERNOTE_…` lines in a note's header, instead of `NoteProperties` for the drawer
- [x] `#+INTERNOTE_SHARING` instead of `:ACCESS:`, and the word sharing in the whole app; the values and rules stay
- [x] An AI answer can't bring such a line into a note

### Step 30: The modification date

Built and taken out again: a line `#+INTERNOTE_MODIFICATION_DATE` that every save wrote. It was wrong after every edit in Emacs without a hook there, and changed the header of a note with each edit, while the file's date is right by itself. `:CREATED:` stays, since a file's creation date can get lost when a program saves it as a new file.

**Done when** no private note leaves the app, and the drawer holds only `:ID:` and `:CREATED:`.

## K. Note properties

### Step 31: Popup for a note's properties

- [x] A button between the ones for the sidebar and for structured queries, in the main window, and one in the title bar of the New Note panel
- [x] The sharing is chosen in the popup instead of at the lock beside the title; each choice is one step to undo
- [x] Dates, file with Show in Finder, and words and characters, only to read

**Done when** the popup shows what the note's file says, and opening and closing it changes nothing.

### Step 32: Settings for properties

- [x] A tab Properties with the size of the text in the popup and the places where the sharing shows
- [x] The lock at the upper right of the note, as before step 31, if chosen
- [x] Locks in the sidebar for notes with a sharing of their own, if chosen, and a menu for it in the context menu, for closed notes too

**Done when** a change in the settings shows at once everywhere, and no place decides what may be sent.

### Step 33: Where contexts and tags show

- [x] A choice in the Properties tab: in the note header, in the popup, or in both, the same for the New Note panel
- [x] The chips of the header in the popup, in its text size, and taken out of the note there too

**Done when** a typed name always shows somewhere, whatever is chosen.

### Step 34: A place for every property

- [x] A menu for each property in the Properties tab, instead of the settings of steps 32 and 33, and a checkbox for the locks in the sidebar
- [x] The dates, the file, and the size in one line of the note header, also in the New Note panel as far as a draft has them

**Done when** every property shows where its menu says, and a keystroke in a long note takes no longer with the size in the header.

## L. Reading as a whole

### Step 35: Typography presets

- [x] `TypographyPreset` with four complete looks, tuned with a longer note
- [x] A Preset menu at the top of the Typography tab, which shows Custom for anything else

### Step 36: Paper tones and contrast

- [x] White, Eggshell, Ivory, Sepia, Blue, and Gray for the whole window, or for page, title bar, and sidebar on their own, in a tab Paper
- [x] Contrast: soft, normal, or strong
- [x] The app is always light, also when macOS is dark

### Step 37: Pages for print

- [x] A trial first: lines drawn one by one with TextKit 2 into a PDF
- [x] The note without its hidden markup, and page breaks that keep headings with their text

### Step 38: Print and export as PDF

- [x] File › Print… (⌘P) and File › Export as PDF…, with a question for private notes

**Done when** a note looks as good on paper as in the window.

## M. Finding the way

### Step 39: Back and forward

- [x] `BrowsingHistory`, which notes and the pages of the manual share, and a history for each tab
- [x] Two arrows before the tabs, and Back and Forward in the View menu
- [x] A note comes back with its caret, its place on the screen, and its folds, also from another tab
- [x] ⌘-click opens a link in a new tab

**Done when** no link leads to a place without a way back.

### Step 40: Help window

- [x] `Docs/Manual/` in the app, and a Help menu with Internote Help (⌘?)
- [x] A window only to read, with back, forward, contents, and a search in the page

### Step 41: The pages of the manual

- [x] A main page with links to a short page for each task
- [x] Tests that every link leads somewhere, and that every shortcut of the menus is in the manual

**Done when** the manual explains every feature, and works without a notes folder and without a network.

### Step 42: Practice note

- [x] Help › Create Practice Note, an ordinary note made on request

**Done when** everything the note tells people to try works in it.

## N. Lists and links

### Step 43: List items and checkboxes from the keyboard

- [x] `ListItemEdit`, for one line or several, there and back
- [x] ⌥⌘L and ⇧⌘L in notes, their source, and the New Note panel, and both in the Format menu

### Step 44: Following links to headings

- [x] `::*Heading`, `::#custom-id`, `::name`, a heading's own ID, and links within a note
- [x] Back and forward within a note, and a message for a target that is gone

### Step 45: Drawers below headings

- [x] Hidden in the note, kept in the file, and moved with their heading
- [x] No second heading with the same ID after pasting

### Step 46: Link field

- [x] ⌘L opens it at the caret; it finds notes, their headings, and takes web addresses
- [x] A heading gets an ID with the first link to it

**Done when** nobody has to type a link's brackets, ID, or file name.

---

## Later

Not scheduled yet. These are the other parts of §7; the first two would add the most.

- **§7.3** Quieter tags and counters in headings, quotes, code blocks; footnotes, images, and math. Together with **example blocks** (the maintainer, 2026-12-29), which existing org files have: Intertext doesn't know `#+BEGIN_EXAMPLE` and reads the text in it as org, so tables are drawn and links hidden there. It has to read them like source blocks, and they get the look of code blocks
- **Tables**: editing in a drawn one (Tab to the next cell, new rows), aligning the source, and formulas, which show as ordinary `#+TBLFM:` lines
- **§7.2** Quotes and dashes by language, drawn only; the language found per note; line breaks, OpenType features, optical sizes

- **AI queries**: an auto mode that reads links without asking, which belongs into `LinkReader.allows`; an access for whole contexts, and for single headings. PDF files behind links
- **Properties**: changing any property of a note in the popup, and structured queries that find notes by them, such as all private ones

Found on the way:

- **Typing in a heading of a very long note is slow**, 0.13 s for a letter with 100 KiB and 100 headings (debug build, 2026-12-29). Intertext reads much of the note again. In ordinary text it is 4 ms
- **Typing in one very long list is slow**, 0.12 s for a keystroke in an unbroken list of 100 KiB (debug build, 2026-12-27). Intertext replaces a list as a whole. Lists up to about 10 KiB, and notes with many lists, are fine
