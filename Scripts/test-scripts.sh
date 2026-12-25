#!/usr/bin/env bash
# Checks the exit status of build.sh and coverage-gate.sh, which decide whether a change passed, and the publisher of GitHub releases.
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

# A stand-in for xcrun prints the report the coverage gate reads.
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

expect 2 "make-appcast.sh without arguments" "${ROOT}/Scripts/make-appcast.sh"
expect 0 "the tests of the release publisher" python3 -B "${ROOT}/.github/scripts/test_release.py"

exit "$FAILED"
