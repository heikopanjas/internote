"""Publishes the tested app as a GitHub release and retires only this branch's older prereleases.

With `check-feed` it compares the Sparkle feed with the app that GitHub serves for it, before the feed is deployed.
"""

import hashlib
import json
import os
import plistlib
import re
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path
from urllib.parse import quote


APP = "Internote"
VERSION = r"[0-9]+\.[0-9]+\.[0-9]+"
# GitHub refuses release notes over 125,000 characters.
NOTES_LIMIT = 100_000


def gh(*args):
    return subprocess.check_output(["gh", *args], text=True)


def package(root, version, run):
    """The one zip in `root`, once the app in it is the version and the build that was tested."""
    if not re.fullmatch(VERSION, version):
        raise ValueError(f"VERSION must contain a semantic version like 1.2.3, not {version!r}")
    files = sorted(path.name for path in root.glob("*.zip"))
    if files != [f"{APP}-{version}.zip"]:
        raise ValueError(f"Expected only {APP}-{version}.zip, found {files}")
    archive = root / files[0]
    with zipfile.ZipFile(archive) as content:
        info = plistlib.loads(content.read(f"{APP}.app/Contents/Info.plist"))
    found = (info["CFBundleShortVersionString"], info["CFBundleVersion"])
    if found != (version, str(run)):
        raise ValueError(f"Expected version {version} build {run} in {archive.name}, found {found}")
    return str(archive)


def digest(archive):
    """The digest of a file as GitHub gives it for an asset."""
    return "sha256:" + hashlib.sha256(Path(archive).read_bytes()).hexdigest()


def channel(branch):
    """The tag suffix of a branch and how many of its releases to keep; 0 keeps all."""
    if branch == "main":
        return "", 0
    if branch == "develop":
        return "-develop", 5
    if branch.startswith("feature/"):
        slug = re.sub("[^a-z0-9-]+", "-", branch[8:].lower())[:80].strip("-")
        return f"-feature-{slug or 'branch'}", 1
    raise ValueError(f"Unsupported release branch: {branch}")


def marker(branch):
    # Two branch names can have the same slug, so the notes name the branch itself.
    return f"<!-- internote branch={quote(branch, safe='')} -->"


def notes(branch, sha, changes):
    hint = "" if branch == "main" else (
        "\nThis test build is signed but not notarized: macOS opens it only after you allow it in "
        "System Settings > Privacy & Security.\n")
    text = f"""{marker(branch)}
Built from `{branch.replace('`', '%60')}` at `{sha}`. Needs macOS 15 or later on Apple Silicon.
{hint}
{changes.strip()}
"""
    return text if len(text) <= NOTES_LIMIT else text[:NOTES_LIMIT].rsplit("\n", 1)[0] + "\n- and more\n"


def tag_commit(repo, tag):
    refs = json.loads(gh("api", f"repos/{repo}/git/matching-refs/tags/{tag}"))
    target = next((ref["object"] for ref in refs if ref["ref"] == f"refs/tags/{tag}"), None)
    while target and target["type"] == "tag":
        target = json.loads(gh("api", f"repos/{repo}/git/tags/{target['sha']}"))["object"]
    return target["sha"] if target else None


def number(version):
    return tuple(map(int, version.split(".")))


def stable_flags(version, releases):
    """Latest stays on the highest version, also when an older build finishes last."""
    for name, release in releases.items():
        if not release["draft"] and not release["prerelease"] and re.fullmatch(rf"v{VERSION}", name):
            if number(name[1:]) > number(version):
                return ["--latest=false"]
    return ["--latest"]


def managed(release, branch, prerelease):
    return (not release["draft"] and release["prerelease"] == prerelease
            and (release["body"] or "").startswith(marker(branch)))


def publish(root, repo, branch, sha, run, version):
    suffix, keep = channel(branch)
    archive = package(root, version, run)
    body = notes(branch, sha, (root / "CHANGES.md").read_text(encoding="utf-8"))
    tag = f"v{version}{suffix}-{run}" if keep else f"v{version}"
    pages = json.loads(gh("api", f"repos/{repo}/releases?per_page=100", "--paginate", "--slurp"))
    releases = {release["tag_name"]: release for page in pages for release in page}
    previous = []
    if keep:
        # Up to 0.13.2 the parts of a tag were separated by dots, as in v0.13.2-develop.3.
        pattern = re.compile(rf"v{VERSION}{suffix.replace('-feature-', '-feature[.-]')}[.-]([0-9]+)")
        for name, release in releases.items():
            match = pattern.fullmatch(name)
            if match and managed(release, branch, True):
                previous.append((int(match[1]), name))
        previous.sort(reverse=True)
        # A slow build or a rerun must never displace a newer one.
        if len(previous) >= keep and previous[keep - 1][0] > run:
            print(f"Skipping {tag}: {keep} newer releases of this branch exist")
            return

    existing = tag_commit(repo, tag)
    if existing or tag in releases:
        current = releases.get(tag)
        if existing != sha or not current or not managed(current, branch, bool(keep)):
            raise RuntimeError(f"Refusing to overwrite {tag}. Bump VERSION or check the release.")
        if [asset["name"] for asset in current["assets"]] != [Path(archive).name]:
            raise RuntimeError(f"{tag} exists without its app. Check the release.")
        # The feed of a stable release describes this package, and a new build of the same commit has other bytes.
        if not keep and current["assets"][0].get("digest") != digest(archive):
            raise RuntimeError(f"{tag} is published with another build of the app, which this feed wouldn't fit. "
                               "Rerun only the failed jobs of the first run, or bump VERSION.")
        print(f"{tag} is already published for {sha}")
    else:
        flags = ["--prerelease", "--latest=false"] if keep else stable_flags(version, releases)
        print(gh("release", "create", tag, "--repo", repo, "--target", sha, "--title", f"internote-{tag}",
                 "--notes", body, *flags, archive))
        if keep:
            previous.append((run, tag))
            previous.sort(reverse=True)

    # Only after publishing worked. The tag is checked again in case it moved.
    for _, old in previous[keep:]:
        commit = tag_commit(repo, old)
        if not commit or f" at `{commit}`." not in releases[old]["body"]:
            raise RuntimeError(f"Refusing to delete the missing or changed tag {old}")
        print(f"Retiring {old}")
        gh("release", "delete", old, "--repo", repo, "--yes", "--cleanup-tag")


def check_feed(root, repo, version):
    """Stops unless the feed offers exactly the file that the release has."""
    name = f"{APP}-{version}.zip"
    release = json.loads(gh("api", f"repos/{repo}/releases/tags/v{version}"))
    asset = next((asset for asset in release["assets"] if asset["name"] == name), None)
    if not asset:
        raise RuntimeError(f"v{version} has no {name}")
    enclosures = ET.parse(root / "appcast.xml").findall(".//item/enclosure")
    offered = [(enclosure.get("url"), enclosure.get("length")) for enclosure in enclosures]
    signed = (root / "archive.sha256").read_text(encoding="utf-8").strip()
    if offered != [(asset["browser_download_url"], str(asset["size"]))] or asset.get("digest") != f"sha256:{signed}":
        raise RuntimeError(f"The feed was made for another file than the {name} of v{version}. The feed that is online stays.")
    print(f"The feed fits {name}")


if __name__ == "__main__":
    if sys.argv[1:] == ["check-feed"]:
        check_feed(Path("feed"), os.environ["GITHUB_REPOSITORY"], Path("VERSION").read_text().strip())
        sys.exit()
    publish(Path("package"), os.environ["GITHUB_REPOSITORY"], os.environ["GITHUB_REF_NAME"],
            os.environ["GITHUB_SHA"], int(os.environ["GITHUB_RUN_NUMBER"]), Path("VERSION").read_text().strip())
