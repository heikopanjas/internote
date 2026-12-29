"""Offline checks of the release publisher against a stand-in for gh."""

import json
import plistlib
import subprocess
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

import release


SHA = "a" * 40
OTHER = "b" * 40
REPO = "example/internote"


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        (self.root / "CHANGES.md").write_text("## Changes\n- a change\n", encoding="utf-8")
        self.releases = []
        self.tags = {}
        self.commands = []

    def gh(self, *args):
        if args[0] == "api":
            if "releases?" in args[1]:
                self.assertIn("--paginate", args)
                self.assertIn("--slurp", args)
                return json.dumps([self.releases[:1], self.releases[1:]])
            if "/releases/tags/" in args[1]:
                return json.dumps(next(item for item in self.releases if item["tag_name"] == args[1].split("/")[-1]))
            if "/git/tags/" in args[1]:
                return json.dumps({"object": {"type": "commit", "sha": SHA}})
            # GitHub answers with every tag that starts with the name.
            wanted = args[1].split("/")[-1]
            return json.dumps([{"ref": f"refs/tags/{tag}", "object": {"type": "tag" if sha == "annotated" else "commit", "sha": sha}}
                               for tag, sha in self.tags.items() if tag.startswith(wanted)])
        self.commands.append(args)
        tag = args[2]
        if args[1] == "create":
            self.tags[tag] = args[args.index("--target") + 1]
            archive = Path(args[-1])
            asset = dict(name=archive.name, size=archive.stat().st_size, digest=release.digest(archive),
                         browser_download_url=f"https://github.com/{REPO}/releases/download/{tag}/{archive.name}")
            self.releases.append(dict(tag_name=tag, prerelease="--prerelease" in args, draft=False,
                                      body=args[args.index("--notes") + 1], assets=[asset]))
        elif args[1] == "delete":
            self.assertIn("--cleanup-tag", args)
            del self.tags[tag]
            self.releases = [item for item in self.releases if item["tag_name"] != tag]
        else:
            self.fail(args)
        return tag

    def write_package(self, version, build, content=""):
        for old in self.root.glob("*.zip"):
            old.unlink()
        info = {"CFBundleShortVersionString": version, "CFBundleVersion": str(build)}
        with zipfile.ZipFile(self.root / f"Internote-{version}.zip", "w") as archive:
            # With a fixed date, so the same build has the same bytes.
            archive.writestr(zipfile.ZipInfo("Internote.app/Contents/Info.plist"), plistlib.dumps(info))
            archive.writestr(zipfile.ZipInfo("Internote.app/Contents/MacOS/Internote"), content)

    def write_feed(self, version="1.1.0", **changes):
        """The feed that make-appcast.sh writes for the package."""
        archive = self.root / f"Internote-{version}.zip"
        offer = dict(url=f"https://github.com/{REPO}/releases/download/v{version}/{archive.name}", length=archive.stat().st_size) | changes
        (self.root / "appcast.xml").write_text(
            f'<rss><channel><item><enclosure url="{offer["url"]}" length="{offer["length"]}"/></item></channel></rss>', encoding="utf-8")
        (self.root / "archive.sha256").write_text(release.digest(archive).removeprefix("sha256:") + "\n", encoding="utf-8")

    def check_feed(self, version="1.1.0"):
        with patch.object(release, "gh", self.gh), patch("builtins.print"):
            release.check_feed(self.root, REPO, version)

    def publish(self, branch, run=42, version="1.1.0", sha=SHA, gh=None, content=""):
        self.write_package(version, run, content)
        with patch.object(release, "gh", gh or self.gh), patch("builtins.print"):
            release.publish(self.root, REPO, branch, sha, run, version)

    def test_main_publishes_once_at_the_tested_commit(self):
        self.publish("main")
        # A rerun of the failed jobs has the same package.
        self.publish("main")
        self.assertEqual(self.tags, {"v1.1.0": SHA})
        command, = self.commands
        self.assertIn("--latest", command)
        self.assertFalse(self.releases[0]["prerelease"])
        self.assertIn("- a change", self.releases[0]["body"])
        self.assertNotIn("not notarized", self.releases[0]["body"])

    def test_another_build_of_a_published_version_stops_before_the_feed(self):
        self.publish("main")
        served = self.releases[0]["assets"][0]["digest"]
        for run, content in [(43, ""), (42, "built again")]:
            with self.assertRaisesRegex(RuntimeError, "another build"):
                self.publish("main", run, content=content)
        self.releases[0]["assets"][0]["digest"] = None
        with self.assertRaisesRegex(RuntimeError, "another build"):
            self.publish("main")
        self.releases[0]["assets"][0]["digest"] = served
        self.publish("main")
        self.assertEqual(len(self.commands), 1)

    def test_a_prerelease_has_no_feed_to_fit(self):
        self.publish("develop")
        self.publish("develop", content="built again")
        self.assertEqual(len(self.commands), 1)

    def test_the_feed_has_to_fit_the_published_app(self):
        self.publish("main")
        self.write_feed()
        self.check_feed()
        # After an interrupted deployment the same feed is checked again.
        self.check_feed()
        for changes in [dict(length=1), dict(url="https://example.com/Internote-1.1.0.zip")]:
            self.write_feed(**changes)
            with self.assertRaisesRegex(RuntimeError, "another file"):
                self.check_feed()
        # A build of the same length, whose feed looks the same.
        self.write_package("1.1.0", 42, "")
        size = (self.root / "Internote-1.1.0.zip").stat().st_size
        self.write_package("1.1.0", 24, "")
        self.assertEqual((self.root / "Internote-1.1.0.zip").stat().st_size, size)
        self.write_feed()
        with self.assertRaisesRegex(RuntimeError, "another file"):
            self.check_feed()
        self.releases[0]["assets"] = []
        with self.assertRaisesRegex(RuntimeError, "has no Internote-1.1.0.zip"):
            self.check_feed()

    def test_names_of_releases(self):
        for branch in ["main", "develop", "feature/Cache/size"]:
            self.publish(branch, 3, version="0.13.2")
        self.assertEqual([(command[2], command[command.index("--title") + 1]) for command in self.commands], [
            ("v0.13.2", "internote-v0.13.2"),
            ("v0.13.2-develop-3", "internote-v0.13.2-develop-3"),
            ("v0.13.2-feature-cache-size-3", "internote-v0.13.2-feature-cache-size-3"),
        ])

    def test_a_version_is_not_published_twice(self):
        self.publish("main")
        with self.assertRaisesRegex(RuntimeError, "Bump VERSION"):
            self.publish("main", 43, sha=OTHER)
        self.assertEqual(len(self.commands), 1)

    def test_an_orphaned_tag_and_an_incomplete_release_stop(self):
        self.tags["v1.1.0"] = SHA
        with self.assertRaises(RuntimeError):
            self.publish("main")
        del self.tags["v1.1.0"]
        self.publish("main")
        self.releases[0]["assets"] = []
        with self.assertRaisesRegex(RuntimeError, "without its app"):
            self.publish("main")

    def test_a_longer_tag_and_an_annotated_one(self):
        self.tags["v1.1.0-develop-9"] = OTHER
        self.publish("main")
        self.tags["v1.1.0"] = "annotated"
        self.publish("main")
        self.assertEqual(len(self.commands), 1)

    def test_a_late_older_version_is_not_the_latest(self):
        self.releases.append(dict(tag_name="v1.10.0", draft=False, prerelease=False, body="", assets=[]))
        self.publish("main", version="1.9.0")
        self.assertIn("--latest=false", self.commands[0])

    def test_features_keep_one_build_also_with_the_same_slug(self):
        self.publish("feature/Cache/size")
        for run in [43, 44, 44, 40]:
            self.publish("feature/cache-size", run)
        self.assertEqual(set(self.tags), {"v1.1.0-feature-cache-size-42", "v1.1.0-feature-cache-size-44"})
        self.assertIn("--latest=false", self.commands[0])
        self.assertIn("not notarized", self.releases[0]["body"])

    def test_develop_keeps_the_five_newest_across_versions(self):
        self.publish("main")
        self.publish("develop", 8, version="1.0.1")
        for run in [9, 10, 12, 13, 11]:
            self.publish("develop", run)
        self.assertEqual(set(self.tags), {"v1.1.0"} | {f"v1.1.0-develop-{run}" for run in range(9, 14)})

    def test_prereleases_with_dots_in_their_tags_are_retired_too(self):
        for branch, old, new in [("develop", "v1.0.0-develop.{}", "v1.1.0-develop-{}"), ("feature/a-b", "v1.0.0-feature.a-b.{}", "v1.1.0-feature-a-b-{}")]:
            keep = release.channel(branch)[1]
            for run in range(1, keep + 1):
                self.tags[old.format(run)] = SHA
                self.releases.append(dict(tag_name=old.format(run), prerelease=True, draft=False, body=release.notes(branch, SHA, ""), assets=[]))
            self.publish(branch, 9)
            self.assertNotIn(old.format(1), self.tags)
            self.assertIn(new.format(9), self.tags)
        self.assertEqual(len(self.tags), 6)

    def test_releases_of_others_survive(self):
        for run in [1, 2, 3]:
            tag = f"v1.1.0-feature-test-{run}"
            self.tags[tag] = SHA
            self.releases.append(dict(tag_name=tag, prerelease=True, draft=False, body=release.notes("feature/test", SHA, ""), assets=[]))
        self.releases[0]["body"] = None
        self.releases[1]["draft"] = True
        self.releases[2]["prerelease"] = False
        self.publish("feature/test")
        self.assertEqual([command[1] for command in self.commands], ["create"])

    def test_nothing_is_deleted_after_a_failed_publication(self):
        self.publish("feature/cache")

        def fail(*args):
            if args[:2] == ("release", "create"):
                raise subprocess.CalledProcessError(1, args)
            return self.gh(*args)

        with self.assertRaises(subprocess.CalledProcessError):
            self.publish("feature/cache", 43, gh=fail)
        self.assertEqual(self.tags, {"v1.1.0-feature-cache-42": SHA})

    def test_a_moved_tag_is_not_deleted(self):
        self.publish("feature/cache")
        self.tags["v1.1.0-feature-cache-42"] = OTHER
        with self.assertRaisesRegex(RuntimeError, "changed tag"):
            self.publish("feature/cache", 43)
        self.assertEqual(len(self.tags), 2)

    def test_other_branches_and_wrong_packages_are_refused(self):
        for branch in ["fix/test", "Main", "feature"]:
            with self.assertRaises(ValueError):
                self.publish(branch)
        self.write_package("1.1.0", 41)
        for run, version in [(42, "1.1.0"), (41, "1.2.0"), (41, "1.1")]:
            with self.assertRaises(ValueError):
                release.package(self.root, version, run)
        self.assertFalse(self.commands)

    def test_long_notes_are_cut(self):
        text = release.notes("main", SHA, "- a change\n" * 20_000)
        self.assertLess(len(text), 125_000)
        self.assertTrue(text.endswith("- a change\n- and more\n"))


if __name__ == "__main__":
    unittest.main()
