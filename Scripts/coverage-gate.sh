#!/usr/bin/env bash
# Fails unless every executable line of the Internote app target is covered, or when the report says nothing about it.
# Usage: Scripts/coverage-gate.sh <result bundle .xcresult>
set -euo pipefail

if [ "$#" -ne 1 ]; then
    echo "Usage: $(basename "$0") <result bundle .xcresult>" >&2
    exit 2
fi

RESULT_BUNDLE="$1"
TARGET="Internote.app"

if [ ! -d "$RESULT_BUNDLE" ]; then
    echo "Error: result bundle not found: ${RESULT_BUNDLE}" >&2
    exit 2
fi

REPORT="$(xcrun xccov view --report --json "$RESULT_BUNDLE")"

python3 -I -c '
import json
import sys

target_name = sys.argv[1]
report = json.load(sys.stdin)
targets = [target for target in report.get("targets", []) if target.get("name") == target_name]
if len(targets) != 1:
    print(f"Error: coverage report has no target named {target_name}", file=sys.stderr)
    sys.exit(2)

target = targets[0]
covered = target.get("coveredLines")
executable = target.get("executableLines")
if not isinstance(covered, int) or not isinstance(executable, int) or executable <= 0:
    print(f"Error: coverage report has no usable line counts for {target_name}", file=sys.stderr)
    sys.exit(2)

print(f"{target_name}: {covered}/{executable} lines covered")
if covered == executable:
    sys.exit(0)

print("Files below 100% line coverage:", file=sys.stderr)
for file in sorted(target.get("files", []), key=lambda item: item.get("path", "")):
    missing = file.get("executableLines", 0) - file.get("coveredLines", 0)
    if missing > 0:
        uncovered = [function.get("name", "?") for function in file.get("functions", []) if function.get("coveredLines", 0) < function.get("executableLines", 0)]
        path = file.get("path", "?")
        names = ", ".join(uncovered)
        print(f"  {path}: {missing} uncovered line(s) in {names}", file=sys.stderr)
sys.exit(1)
' "$TARGET" <<<"$REPORT"
