#!/usr/bin/env bash
# Passes the output of xcodebuild on without its lines about stale files, each with the blank line after it.
# Tests and Debug builds go to different folders, and each build names every file of the other one, which would hide real warnings.
exec awk '
    /^warning: Stale file .* is located outside of the allowed root paths\.$/ || /^note: Removed stale file / { hidden = 1; next }
    hidden && /^$/ { hidden = 0; next }
    { hidden = 0; print; fflush() }
'
