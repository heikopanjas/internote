#!/usr/bin/env bash
# Fails when AppKit had to break layout constraints during the tests. It only logs that, and something is then in another place than it should be.
# Usage: Scripts/layout-gate.sh <result bundle .xcresult>
set -euo pipefail

if [ "$#" -ne 1 ]; then
    echo "Usage: $(basename "$0") <result bundle .xcresult>" >&2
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

with open(sys.argv[1], encoding="utf-8") as file:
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
    print(f"  {count} times between {views}", file=sys.stderr)
sys.exit(1 if kinds else 0)
' "$LOG"
