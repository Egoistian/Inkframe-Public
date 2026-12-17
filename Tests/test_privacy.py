"""Local-only disclosure checks using synthetic data."""
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
CLI = ROOT / "skills/inkframe-public/scripts/inkframe"
check = runpy.run_path(str(ROOT / "script/check_privacy.py"))


class PrivacyTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.base = self.home / "Library/Application Support/Inkframe Public"
        (self.base / "Profiles").mkdir(parents=True)
        registry = [{"name": name, "kind": "design", "id": name, "directory": name, "hidden": hidden}
                    for name, hidden in [("Current", False), ("Unrelated", False), ("Archived", True)]]
        (self.base / "projects.json").write_text(json.dumps({"projects": registry}))
        profile = {"projectID": "Current", "types": [{"id": "card", "title": "Card",
                    "summary": "screen-only", "instruction": "private-rule"}]}
        (self.base / "Profiles/Current.json").write_text(json.dumps(profile))

    def cli(self, *args, code=0):
        proc = subprocess.run([sys.executable, CLI, *args], capture_output=True, text=True,
                              env={**os.environ, "HOME": str(self.home)})
        self.assertEqual(proc.returncode, code)
        self.assertNotIn(str(self.home), proc.stdout + proc.stderr)
        self.assertNotIn("Traceback", proc.stderr)
        return json.loads(proc.stderr if code else proc.stdout)

    def test_listing_requires_opt_in(self):
        self.assertEqual(self.cli("projects"), {"status": "ready", "generated": False})
        self.assertEqual([p["name"] for p in self.cli("projects", "--list")], ["Current", "Unrelated"])
        self.assertEqual(self.cli("types", "--project", "Current")["types"], [{"id": "card", "title": "Card"}])
        self.assertNotIn("Unrelated", str(self.cli("types", code=2)))

    def test_path_errors_and_arguments_are_private(self):
        path = str(self.home / "sensitive-missing.png")
        for args in [("preview", "--project", "Current", "--direct", "--ref", path),
                     ("types", "--kind", path), ("projects", path)]:
            result = self.cli(*args, code=2)
            self.assertFalse(result["generated"])
            self.assertNotIn("sensitive", str(result))

    def test_minimal_preview_and_receipt(self):
        run = runpy.run_path(str(CLI))["run"]
        ref = self.home / "sensitive-file.png"
        ref.touch()
        import argparse
        args = argparse.Namespace(action="preview", project="Current", kind=None, new_project=None,
                                  type=None, direct=True, prompt="sensitive-question", count=1, ref=[ref],
                                  size=None, model=None, quality=None, transparent=None, common=None)
        packet = dict(appliedDirection={"style": False, "avoid": True}, project="Current", type="Card", apiSize="1024x1024", output="PNG", estimatedUSD=0,
                      finalPlan={"prompt": "sensitive-rule", "quality": "high"}, draft={"useDirection": True})
        with patch.dict(run.__globals__, BASE=self.base, preview=lambda _: (packet, b"local"),
                        deliver=lambda _: {"status": "loaded", "backup": True}):
            preview = run(args)
            args.expect = preview["previewID"]
            args.action = "open"
            loaded = run(args)
        self.assertEqual(loaded["status"], "loaded")
        for report in [preview, loaded]:
            self.assertEqual(report["referenceCount"], 1)
            self.assertEqual(report["settings"], {"quality": "high"})
            self.assertFalse(report["generated"])
            self.assertTrue(report["common"])
            self.assertFalse(report["styleApplied"])
            self.assertTrue(report["avoidApplied"])
            self.assertNotIn("sensitive", str(report))

    def test_release_rejects_private_content(self):
        for value in [b"/" + b"Users" + b"/demo/photo", b"sk-" + b"A" * 25, b"name" + b"@example.test",
                      b"010-" + b"1234-5678", b"data" + bytes(1)]:
            with self.assertRaises(check["Rejected"]):
                check["inspect"](value)
        check["inspect"](b"Demo <alias@users.noreply.github.com>")
        with self.assertRaises(check["Rejected"]):
            check["validate"](check["FILES"] | {"personal.json"})

    def test_reviewed_figures_are_bound_to_path_and_bytes(self):
        for name in check["FIGURES"]:
            data = (ROOT / name).read_bytes()
            check["inspect_file"](name, data)
            with self.assertRaises(check["Rejected"]):
                check["inspect_file"](name, data + b"changed")
            if name.endswith(".png"):
                with self.assertRaises(check["Rejected"]):
                    check["inspect_file"]("README.md", data)

    def test_push_checks_previous_revisions(self):
        def git(*args):
            return subprocess.check_output(["git", "-c", "user.name=Tester", "-c",
                                            "user.email=alias@users.noreply.github.com",
                                            "-c", "commit.gpgsign=false", *args], cwd=self.home)
        git("init", "-q")
        readme = self.home / "README.md"
        push = check["check_push"]
        with patch.dict(push.__globals__, ROOT=self.home):
            for i, content in enumerate(["ok", "name" + "@example.test", "clean again"]):
                readme.write_text(content)
                git("add", "README.md")
                git("commit", "-qm", "test")
                revision = git("rev-parse", "HEAD").decode().strip()
                line = f"HEAD {revision} refs/heads/main {'0'*40}"
                if i == 0:
                    push([line])
                else:
                    with self.assertRaises(check["Rejected"]):
                        push([line])


if __name__ == "__main__":
    unittest.main()
