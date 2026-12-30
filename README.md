# Internote

A native macOS note-taking app that saves every note as a plain [org](https://orgmode.org) file.

Press ⌃⌥N in any app, type, press ⌘↩, and the note is a file in a folder you chose. Emacs can open and change the same files at any time. Internote keeps nothing in a database that it couldn't rebuild from them.

> **Status:** early development. Features and settings may still change before 1.0.

## Features

- **Quick capture.** A floating panel opens over the app you are in, full-screen apps included, and gives the focus back when you save. A note you didn't finish is still there the next time, also after you quit Internote. You can change the shortcut in the settings.
- **Contexts and tags.** Type `@Home` or `#shopping` in a note. The name leaves the text and becomes an org file tag. A note can have as many as you like.
- **No markup in the way.** Headings, *emphasis*, and links look like what they are, without org's stars, slashes, brackets, and property drawers. Show the source to see them.
- **Tables.** Org tables show with aligned columns and wrapped text. Change them in the source view.
- **Folding.** Fold headings to see the outline of a long note. The file stays as it is.
- **Checklists.** Org checkboxes can be ticked in the note, and counters such as `[1/3]` follow.
- **Full-text search.** Results appear while you type.
- **Structured queries.** Combine contexts, tags, words, and phrases, such as `@Home and (#shopping or milk) not "oat milk"`.
- **Tabs, with a way back.** Each note keeps its own caret, scroll position, and undo history. Press ⌘L to link to a note, one of its headings, or a website. After following a link, go back to where you were, as in a browser. Hold ⌘ to open a link in a new tab.
- **Properties.** One click shows a note's dates, file, and length, and whether it may be shared. For each of them, and for contexts and tags, you choose in Settings > Properties whether it shows there, around the note's title, or in both places.
- **AI queries, if you want them.** Ask Claude or OpenAI about a selection, a note, or all notes with a context or tag, with your own API key. The answer can become a note. It can also read linked notes and web pages, and asks you before each one, except for public notes and websites you always allow. Nothing leaves your Mac until you ask, and the popup shows first what goes along.
- **You decide which notes may be shared.** Mark a note as public, protected, or private in its properties, or with a right-click in the sidebar. If you like, the sidebar shows a lock beside marked notes. For now this counts for AI queries, the only thing that sends notes anywhere. Protected notes are sent only after you agree, private ones never. Private notes also ask before you print them or export them as a PDF. Notes without a mark count as protected, which you can change in Settings > AI.
- **Typography.** Text keeps a comfortable line length in the middle of the window. Pick one of four complete looks, such as Book or Compact, or choose the font, size, and spacing for your notes, from a list or with values of your own, the look of bullets and checkboxes, and a separate monospaced font for the source view.
- **Paper.** Read on white, eggshell, ivory, sepia, blue, or gray paper, for the whole window or only parts of it, with softer or stronger text. Internote always has a light look.
- **Print and PDF.** Notes look as good on paper as on the screen, with page breaks that keep headings with their text. Choose **Export as PDF…** in the File menu to save a note as a PDF.
- **Deleting is safe.** A deleted note moves to Trash in the sidebar, and **Put Back** restores it. Its file stays in your folder with the tag `@Trash`, so other apps still see it. Delete it again in Trash, and the file moves to the Trash of your Mac.
- **A manual in the app.** Press ⌘? for a page about each feature. It works offline and always fits your version. **Help > Create Practice Note** gives you a note to try things out in. You can also [read it here](Docs/Manual/index.org).
- **Safe with other editors.** If another app changes a note while you edit it, Internote asks which version to keep. Text you hadn't saved comes back after a crash.

## Install

You need macOS 15 or later and a Mac with Apple Silicon.

1. Download the zip from the [latest release](https://github.com/heikopanjas/internote/releases/latest) and unpack it.
2. Move Internote to your Applications folder and open it.
3. Choose a folder for your notes. A folder that already holds org files works too.

Releases are notarized by Apple. Internote updates itself through [Sparkle](https://sparkle-project.org): choose **Check for Updates…** in the app menu, or turn on automatic checks in Settings > About.

The prereleases on the [releases page](https://github.com/heikopanjas/internote/releases) are test builds. They are signed but not notarized, so macOS asks you to allow them in System Settings > Privacy & Security.

## Shortcuts

| Shortcut | Action |
| --- | --- |
| ⌃⌥N | New note, from any app |
| ⌘↩ | Save the new note |
| ⌘F | Search |
| ⌘P | Print the note |
| ⇧⌘P | Open or close the popup with the note's properties |
| ⇧⌘F | Open or close the popup for structured queries |
| ⇧⌘I | Open or close the popup for AI queries |
| ⌘↩, ⌘D | In the popup for AI queries: allow or refuse a link the model wants to read, or send protected notes or leave them out |
| ⇧⌘↩ | There, always allow the website of the link |
| ⌘T, ⌘W | New tab, close tab |
| ⌘[, ⌘] | Back, forward (on some keyboards other keys, which the View menu shows) |
| ⇧⌘B | Show or hide the sidebar |
| ⌘B, ⌘I, ⌘U | Bold, italic, underline |
| ⇧⌘X, ⇧⌘C | Strikethrough, code |
| ⌥⌘L, ⇧⌘L | Turn lines into list items or checklist items, and back |
| ⌘L | Insert a link to a note, a heading, or a website |
| ⌥↑, ⌥↓ | Move the heading or list item at the caret, with everything below it |
| ⌥←, ⌥→ | Move it out or in by a level |
| Tab, ⇧Tab | On a heading: open or fold its next level, or everything below it |
| ⌘. | Switch between the note and its org source |
| ⌘? | Open the manual |

## What a note looks like on disk

```org
:PROPERTIES:
:ID:       3b6f0c2e-9a41-4d7b-8c15-2e7f4a9b6d10
:CREATED:  [2026-12-20 Sun 15:27]
:END:
#+TITLE: Weekend shopping
#+FILETAGS: :@Home:shopping:
#+INTERNOTE_SHARING: private

- [ ] Milk
- [X] Bread
```

This file would be named `20261220T152700-weekend-shopping.org`. Changing the title later doesn't rename it, so links to it keep working.

The property drawer holds only what Emacs users know. Lines that start with `#+INTERNOTE_` are Internote's own, and Org ignores them. `#+INTERNOTE_SHARING` is there once you mark a note as `public`, `protected`, or `private`. It counts for everything that sends notes out of Internote, which today is only AI queries. Other programs that can read the folder can still read the note.

Opening and closing a note without a change leaves its file as it is, byte for byte. The first edit of a note without an `:ID:` adds one.

## Build

You need Xcode 26 and [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`). `build.sh` generates the Xcode project from `project.yml` before every build.

```sh
./build.sh --test      # lint, tests, and the 100% line coverage gate
./build.sh             # signed Debug build
./build.sh --release   # signed release, packaged as a zip
```

The tests need no certificate. The other two sign with the maintainer's Developer ID certificate and provisioning profile. To build the app yourself, put your own team, bundle ID, and profile into `project.yml` and `build.sh`, and for a release into `exportOptions.plist` too.

Internote is the first app built on [Intertext](https://github.com/heikopanjas/intertext), which parses the org files. The [software specification](Docs/Internote%20software%20specification.md) explains how the app works inside, [AGENTS.md](AGENTS.md) has the rules for working on it, and [UPDATES.md](UPDATES.md) lists what changed and why.

## License

[MIT](LICENSE)
