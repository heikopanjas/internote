#!/usr/bin/env bash
# Brings the String Catalog up to date with the strings the last test build found in the sources.
# Usage: Scripts/sync-strings.sh [--check]   With --check it changes nothing and fails when the catalog is out of date.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
CATALOG="${ROOT}/Internote/Resources/Localizable.xcstrings"
OBJECTS="${ROOT}/.build/Intermediates/Internote.build/Debug/Internote.build/Objects-normal/arm64"

# The build leaves the files of deleted and renamed sources behind, so only those of the current sources count.
STRINGS=()
while IFS= read -r source; do
    data="${OBJECTS}/$(basename "$source" .swift).stringsdata"
    if [ ! -f "$data" ]; then
        echo "Error: no strings of ${source#"${ROOT}/"}. Build the app first with ./build.sh or ./build.sh --test." >&2
        exit 2
    fi
    STRINGS+=(--stringsdata "$data")
done < <(find "${ROOT}/Internote" -name '*.swift')

if [ "${1:-}" != "--check" ]; then
    xcrun xcstringstool sync "$CATALOG" "${STRINGS[@]}"
    exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
cp "$CATALOG" "${WORK}/Localizable.xcstrings"
xcrun xcstringstool sync "${WORK}/Localizable.xcstrings" "${STRINGS[@]}"
if ! diff "$CATALOG" "${WORK}/Localizable.xcstrings" >&2; then
    echo "Error: the String Catalog is out of date. Run Scripts/sync-strings.sh and commit the result." >&2
    exit 1
fi
