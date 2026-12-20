# Recent Updates & Decisions

This file is the append-only log of project decisions and notable changes, maintained by coding agents following the `recent-updates` skill. Everything below the marker line is user-owned history: slopctl never overwrites it during init or merge.

<!-- {changelog} -->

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
