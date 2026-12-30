"""Checks package-versions.py with small repositories instead of the real packages."""

import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).resolve().parent / "package-versions.py"


class PackageVersionsTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.record = self.root / "tested.json"
        self.revisions = {name: self.commit(name, "one") for name in ("intertext", "Sparkle")}
        self.resolve(self.revisions)

    def checkout(self, name):
        return self.root / ".build/SourcePackages/checkouts" / name

    def git(self, folder, *arguments):
        environment = {**os.environ, "GIT_CONFIG_GLOBAL": os.devnull, "GIT_CONFIG_NOSYSTEM": "1"}
        identity = ["-c", "user.name=Test", "-c", "user.email=test@example.com"]
        return subprocess.run(["git", "-C", str(folder), *identity, *arguments], check=True, capture_output=True, text=True, env=environment).stdout.strip()

    def commit(self, name, text):
        """Another commit in the checkout of a package, as after its branch moved on."""
        folder = self.checkout(name)
        if not folder.exists():
            folder.mkdir(parents=True)
            self.git(folder, "init", "--quiet")
        (folder / "a.swift").write_text(text)
        self.git(folder, "add", ".")
        self.git(folder, "commit", "--quiet", "--message", text)
        return self.git(folder, "rev-parse", "HEAD")

    def resolve(self, revisions, local=()):
        """Writes what Xcode and SwiftPM say about the packages; `local` ones come from a folder and have no pin."""
        states = {name: {"revision": revision, **({"branch": "develop"} if name == "intertext" else {"version": "1.0.0"})} for name, revision in revisions.items()}
        pins = [{"identity": name.lower(), "location": f"https://example.com/{name}", "state": state} for name, state in states.items()]
        entries = [{"packageRef": {"identity": name.lower()}, "subpath": name} for name in [*revisions, *local]]
        for path, content in [
            ("Internote.xcodeproj/project.xcworkspace/xcshareddata/swiftpm/Package.resolved", {"pins": pins}),
            (".build/SourcePackages/workspace-state.json", {"object": {"dependencies": entries}}),
        ]:
            file = self.root / path
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(json.dumps(content))

    def run_script(self, *arguments):
        return subprocess.run([sys.executable, "-B", str(SCRIPT), *arguments], capture_output=True, text=True, env={**os.environ, "PACKAGES_ROOT": str(self.root)})

    def expect(self, status, *arguments, says=""):
        result = self.run_script(*arguments)
        self.assertEqual(result.returncode, status, result.stdout + result.stderr)
        self.assertIn(says, result.stdout + result.stderr)

    def test_the_same_packages_pass(self):
        self.expect(0, "record", str(self.record), says=f"intertext develop ({self.revisions['intertext'][:7]})")
        self.assertEqual([package["identity"] for package in json.loads(self.record.read_text())], ["intertext", "sparkle"])
        self.expect(0, "check", str(self.record), says="sparkle 1.0.0")

    def test_a_branch_that_moved_on_is_noticed(self):
        self.expect(0, "record", str(self.record))
        self.resolve({**self.revisions, "intertext": self.commit("intertext", "two")})
        self.expect(1, "check", str(self.record), says=f"intertext: tested {self.revisions['intertext']}")

    def test_the_pins_alone_prove_nothing(self):
        self.expect(0, "record", str(self.record))
        self.commit("intertext", "two")
        for mode in ("check", "record"):
            self.expect(1, mode, str(self.record), says="is checked out")

    def test_changed_sources_are_noticed(self):
        self.expect(0, "record", str(self.record))
        (self.checkout("Sparkle") / "a.swift").write_text("other")
        self.expect(1, "check", str(self.record), says="was changed")

    def test_other_packages_are_noticed(self):
        self.expect(0, "record", str(self.record))
        self.resolve({"intertext": self.revisions["intertext"]})
        self.expect(1, "check", str(self.record), says=f"sparkle: tested {self.revisions['Sparkle']}, built None")

    def test_packages_that_cant_be_named_are_refused(self):
        self.resolve({"Sparkle": self.revisions["Sparkle"]}, local=["intertext"])
        self.expect(1, "record", str(self.record), says="checked out are ['intertext', 'sparkle']")
        self.resolve({})
        self.expect(1, "record", str(self.record), says="no resolved packages")
        self.assertFalse(self.record.exists())

    def test_missing_files_are_errors(self):
        self.expect(1, "check", str(self.record), says="missing")
        (self.root / ".build/SourcePackages/workspace-state.json").unlink()
        self.expect(1, "record", str(self.record), says="missing")
        self.expect(2, "check")
        self.expect(2, "list", str(self.record))


if __name__ == "__main__":
    unittest.main()
