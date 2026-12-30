#!/usr/bin/env bash
# Checks the exit status of build.sh and of the gates, which decide whether a change passed, the check of the packages, the publisher of
# GitHub releases, and the size of AGENTS.md.
# build.sh --test runs it first.
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
FAILED=0

# expect <status> <what> <command...>
expect() {
    local expected="$1" what="$2" status=0
    shift 2
    "$@" >"${WORK}/output" 2>&1 || status=$?
    if [ "$status" -ne "$expected" ]; then
        echo "Error: ${what}: exit status ${status} instead of ${expected}" >&2
        sed 's/^/    /' "${WORK}/output" >&2
        FAILED=1
    fi
}

# A stand-in for xcrun prints the report a gate reads.
mkdir -p "${WORK}/bin" "${WORK}/Results.xcresult"
printf '#!/bin/sh\ncat "%s"\n' "${WORK}/report.json" >"${WORK}/bin/xcrun"
chmod +x "${WORK}/bin/xcrun"

# expect_coverage <status> <what> <the target's JSON fields>
expect_coverage() {
    printf '{"targets":[{"name":"Internote.app"%s}]}' "$3" >"${WORK}/report.json"
    expect "$1" "coverage gate with $2" env PATH="${WORK}/bin:${PATH}" "${ROOT}/Scripts/coverage-gate.sh" "${WORK}/Results.xcresult"
}

expect 0 "build.sh --help" "${ROOT}/build.sh" --help
expect 2 "build.sh with a mistyped option" "${ROOT}/build.sh" --tset
expect 2 "build.sh with a mistyped option after a valid one" "${ROOT}/build.sh" --test --cleen
expect 1 "build.sh --notarize without --release" "${ROOT}/build.sh" --notarize
expect 1 "build.sh --release without the list of tested packages it was told about" env TESTED_PACKAGES="${WORK}/none.json" "${ROOT}/build.sh" --release
expect 1 "build.sh with a build number that is no number" env BUILD_NUMBER=1a "${ROOT}/build.sh" --release
expect 2 "coverage gate without a result bundle" "${ROOT}/Scripts/coverage-gate.sh"
expect 2 "coverage gate with a missing result bundle" "${ROOT}/Scripts/coverage-gate.sh" "${WORK}/None.xcresult"
expect_coverage 0 "full coverage" ',"coveredLines":10,"executableLines":10'
expect_coverage 1 "partial coverage" ',"coveredLines":9,"executableLines":10'
expect_coverage 2 "no executable lines" ',"coveredLines":0,"executableLines":0'
expect_coverage 2 "no line counts" ''
expect_coverage 2 "a line count that is no number" ',"coveredLines":"10","executableLines":"10"'
printf '{"targets":[]}' >"${WORK}/report.json"
expect 2 "coverage gate without the app target" env PATH="${WORK}/bin:${PATH}" "${ROOT}/Scripts/coverage-gate.sh" "${WORK}/Results.xcresult"

# expect_layout <status> <what> <the log's JSON>
expect_layout() {
    printf '%s' "$3" >"${WORK}/report.json"
    expect "$1" "layout gate with $2" env PATH="${WORK}/bin:${PATH}" "${ROOT}/Scripts/layout-gate.sh" "${WORK}/Results.xcresult"
}

CONFLICT='{"title":"Test","subsections":[{"messages":[{"title":"Conflicting constraints detected: <NSLayoutConstraint:0x1 NSGridView:0x2.top >= NSTextField:0x3.top>"}]}]}'
expect 2 "layout gate without a result bundle" "${ROOT}/Scripts/layout-gate.sh"
expect 2 "layout gate with a missing result bundle" "${ROOT}/Scripts/layout-gate.sh" "${WORK}/None.xcresult"
expect_layout 0 "no conflict" '{"title":"Test","subsections":[{"messages":[{"title":"Another warning"}]}]}'
expect_layout 1 "a conflict" "$CONFLICT"
grep -qF "1 times between NSGridView, NSTextField" "${WORK}/output" || { echo "Error: the layout gate doesn't name the views" >&2; FAILED=1; }
expect_layout 2 "a log that is none" '[]'

# Only the lines about stale files go, each with its blank line; other warnings, errors, and blank lines stay.
printf '%s\n' "warning: Stale file '/a/b.o' is located outside of the allowed root paths." "" "note: Removed stale file '/a/c'" "" "/a/d.swift:1:2: warning: Stale file" "" \
    "error: x" "warning: Stale file '/a/e' is located outside of the allowed root paths." "last" >"${WORK}/build.log"
printf '%s\n' "/a/d.swift:1:2: warning: Stale file" "" "error: x" "last" >"${WORK}/expected.log"
"${ROOT}/Scripts/hide-stale-files.sh" <"${WORK}/build.log" >"${WORK}/shown.log"
expect 0 "hide-stale-files.sh" diff "${WORK}/expected.log" "${WORK}/shown.log"

expect 2 "make-appcast.sh without arguments" "${ROOT}/Scripts/make-appcast.sh"
expect 0 "the tests of the package versions" python3 -B "${ROOT}/Scripts/test_package_versions.py"
expect 0 "the tests of the release publisher" python3 -B "${ROOT}/.github/scripts/test_release.py"

# Codex reads 32 KiB of instructions at most (project_doc_max_bytes) and leaves out the rest without a word.
AGENTS_SIZE="$(wc -c <"${ROOT}/AGENTS.md" | tr -d ' ')"
if [ "$AGENTS_SIZE" -gt 32768 ]; then
    echo "Error: AGENTS.md has ${AGENTS_SIZE} bytes, and Codex reads only 32768: move what describes the app into Docs/Internote software specification.md" >&2
    FAILED=1
fi

exit "$FAILED"
