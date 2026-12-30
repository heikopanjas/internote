#!/usr/bin/env python3
"""Says which commits of its packages the app is built with, and whether they are the ones that were tested.

Intertext is followed on a branch, which can move on between two builds. So the job that tests records the commits, and the one that builds the
released app compares them after archiving: what the project resolved to, and what is really checked out.

Usage: Scripts/package-versions.py record <file>   Writes the packages to a file.
       Scripts/package-versions.py check <file>    Fails unless they are those in the file.
"""

import json
import os
from pathlib import Path
import subprocess
import sys

ROOT = Path(os.environ.get("PACKAGES_ROOT") or Path(__file__).resolve().parent.parent)
RESOLVED = ROOT / "Internote.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
PACKAGES = ROOT / ".build/SourcePackages"


def git(folder, *arguments):
    return subprocess.run(["git", "-C", str(folder), *arguments], check=True, capture_output=True, text=True).stdout.strip()


def read(path):
    if not path.is_file():
        raise ValueError(f"{path} is missing")
    return json.loads(path.read_text(encoding="utf-8"))


def packages():
    """The packages of the last build. Raises ValueError when their sources are not what the project resolved to."""
    pins = {pin["identity"]: pin for pin in read(RESOLVED)["pins"]}
    checkouts = {entry["packageRef"]["identity"]: entry for entry in read(PACKAGES / "workspace-state.json")["object"]["dependencies"]}
    if not pins:
        raise ValueError("The project has no resolved packages")
    if set(pins) != set(checkouts):
        # A package from a local folder has no pin: nobody could say later what was in it.
        raise ValueError(f"Resolved are {sorted(pins)}, but checked out are {sorted(checkouts)}")
    found = []
    for identity, pin in sorted(pins.items()):
        folder = PACKAGES / "checkouts" / checkouts[identity]["subpath"]
        revision = pin["state"]["revision"]
        head = git(folder, "rev-parse", "HEAD")
        if head != revision:
            raise ValueError(f"{identity} is resolved to {revision}, but {head} is checked out")
        if git(folder, "status", "--porcelain"):
            raise ValueError(f"The checkout of {identity} was changed")
        found.append({"identity": identity, "location": pin["location"], "version": pin["state"].get("version") or pin["state"].get("branch"), "revision": revision})
    return found


def main(arguments):
    if len(arguments) != 2 or arguments[0] not in ("record", "check"):
        print(__doc__, file=sys.stderr)
        return 2
    mode, file = arguments[0], Path(arguments[1])
    found = packages()
    if mode == "record":
        file.parent.mkdir(parents=True, exist_ok=True)
        file.write_text(json.dumps(found, indent=2) + "\n", encoding="utf-8")
    elif found != read(file):
        tested = {package["identity"]: package["revision"] for package in read(file)}
        built = {package["identity"]: package["revision"] for package in found}
        for identity in sorted(set(tested) | set(built)):
            if tested.get(identity) != built.get(identity):
                print(f"{identity}: tested {tested.get(identity)}, built {built.get(identity)}", file=sys.stderr)
        raise ValueError("The app isn't built with the packages that were tested")
    for package in found:
        print(f"{package['identity']} {package['version']} ({package['revision'][:7]})")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except (ValueError, KeyError, TypeError, OSError, subprocess.CalledProcessError) as error:
        print(f"Error: {error}", file=sys.stderr)
        sys.exit(1)
