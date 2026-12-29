#!/usr/bin/env bash
# Writes the signed Sparkle feed that offers a release, and checks it. The feed names the release's zip on GitHub, so publish that first.
# Beside the feed it writes archive.sha256, the digest of the zip it signed, which release.py compares with the published file.
# Usage: Scripts/make-appcast.sh <Internote-X.Y.Z.zip> <release notes .md> <appcast.xml to write>
# Signs with the key in SPARKLE_ED_PRIVATE_KEY, or else with the one in the login keychain.
set -euo pipefail

if [ "$#" -ne 3 ]; then
    echo "Usage: $(basename "$0") <Internote-X.Y.Z.zip> <release notes .md> <appcast.xml to write>" >&2
    exit 2
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TOOL="${ROOT}/.build/SourcePackages/artifacts/sparkle/Sparkle/bin/generate_appcast"
ARCHIVE="$1"
NOTES="$2"
FEED="$3"
NAME="$(basename "$ARCHIVE" .zip)"
VERSION="${NAME#Internote-}"
RELEASE="https://github.com/heikopanjas/internote/releases/download/v${VERSION}/"

for file in "$TOOL" "$ARCHIVE" "$NOTES"; do
    if [ ! -f "$file" ]; then
        echo "Error: not found: ${file}" >&2
        exit 2
    fi
done

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir "${WORK}/updates"
# Sparkle takes the notes from the file with the archive's name.
cp "$ARCHIVE" "${WORK}/updates/${NAME}.zip"
cp "$NOTES" "${WORK}/updates/${NAME}.md"
unzip -q -o "$ARCHIVE" Internote.app/Contents/Info.plist -d "$WORK"
INFO="${WORK}/Internote.app/Contents/Info.plist"
OPTIONS=(--download-url-prefix "$RELEASE" --embed-release-notes --maximum-deltas 0 -o "${WORK}/appcast.xml" "${WORK}/updates")

if [ -n "${SPARKLE_ED_PRIVATE_KEY:-}" ]; then
    # The key goes through standard input only, never into an argument or a file.
    printf '%s' "$SPARKLE_ED_PRIVATE_KEY" | "$TOOL" --ed-key-file - "${OPTIONS[@]}"
else
    "$TOOL" --account com.panjas.internote "${OPTIONS[@]}"
fi

# Sparkle only warns when the key doesn't belong to the app and leaves the signature out, which no installed copy would accept.
python3 -I - "${WORK}/appcast.xml" "$INFO" "${RELEASE}${NAME}.zip" <<'PY'
import plistlib
import sys
import xml.etree.ElementTree as ET

path, info_path, url = sys.argv[1:]
sparkle = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
with open(info_path, "rb") as file:
    info = plistlib.load(file)
with open(path, encoding="utf-8") as file:
    text = file.read()
feed = ET.fromstring(text)
items = feed.findall(".//item")
if len(items) != 1:
    sys.exit(f"Error: expected one update in the feed, found {len(items)}")
item, enclosure = items[0], items[0].find("enclosure")
expected = {
    "version": info["CFBundleVersion"],
    "shortVersionString": info["CFBundleShortVersionString"],
    "minimumSystemVersion": info["LSMinimumSystemVersion"],
    "hardwareRequirements": "arm64",
}
problems = [f"{name} is {item.findtext(sparkle + name)}, not {value}" for name, value in expected.items() if item.findtext(sparkle + name) != value]
if feed.findtext(f"channel/{sparkle}bundleIdentifier") != info["CFBundleIdentifier"]:
    problems.append(f"the feed is not for {info['CFBundleIdentifier']}")
if enclosure is None or enclosure.get("url") != url:
    problems.append(f"the update is not at {url}")
elif not enclosure.get(sparkle + "edSignature"):
    problems.append("the update is not signed; does the key belong to the app?")
if "<!-- sparkle-signatures:" not in text or "edSignature:" not in text:
    problems.append("the feed is not signed")
if problems:
    sys.exit("Error: " + "; ".join(problems))
PY
mkdir -p "$(dirname "$FEED")"
# Of the copy that was signed, whatever happened to the archive since.
shasum -a 256 "${WORK}/updates/${NAME}.zip" | cut -d " " -f 1 >"$(dirname "$FEED")/archive.sha256"
mv "${WORK}/appcast.xml" "$FEED"
echo "==> Feed for ${VERSION}: ${FEED}"
