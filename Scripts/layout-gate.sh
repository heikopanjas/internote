#!/usr/bin/env bash
# Fails when AppKit had to break layout constraints during the tests. It only logs that, and something is then in another place than it should be.
# Usage: Scripts/layout-gate.sh [--report] <result bundle .xcresult>   With --report it names them as warnings of the GitHub run and passes.
set -euo pipefail

REPORT=false
if [ "${1:-}" = "--report" ]; then
    REPORT=true
    shift
fi
if [ "$#" -ne 1 ]; then
    echo "Usage: $(basename "$0") [--report] <result bundle .xcresult>" >&2
    exit 2
fi
if [ ! -d "$1" ]; then
    echo "Error: result bundle not found: $1" >&2
    exit 2
fi

LOG="$(mktemp)"
trap 'rm -f "$LOG"' EXIT
xcrun xcresulttool get log --path "$1" --type action >"$LOG"

python3 -I -c '
import collections
import json
import re
import sys

is_report = sys.argv[1] == "true"
with open(sys.argv[2], encoding="utf-8") as file:
    log = json.load(file)
if not isinstance(log, dict) or "title" not in log:
    print("Error: the result bundle has no log of the tests", file=sys.stderr)
    sys.exit(2)

kinds = collections.Counter()
nodes = [log]
while nodes:
    node = nodes.pop()
    if isinstance(node, dict):
        title = str(node.get("title", ""))
        if title.startswith("Conflicting constraints detected"):
            views = re.findall(r"(?<![\w-])([\w.]+):0x[0-9a-f]+", title)
            kinds[", ".join(sorted(set(view for view in views if view != "NSLayoutConstraint")))] += 1
        nodes.extend(node.values())
    elif isinstance(node, list):
        nodes.extend(node)

print(f"Layout: {sum(kinds.values())} broken constraints")
for views, count in kinds.most_common():
    line = f"{count} times between {views}"
    print(f"::warning title=Broken layout constraints::{line}" if is_report else f"  {line}", file=sys.stdout if is_report else sys.stderr)
sys.exit(1 if kinds and not is_report else 0)
' "$REPORT" "$LOG"
