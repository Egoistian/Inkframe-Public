"""Offline tests for the two client links and the shared draft helper."""
import argparse
import json
import os
from pathlib import Path
import runpy
import subprocess
import sys
from tempfile import TemporaryDirectory
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
SKILL = ROOT / "skills/inkframe-public"
CLI = SKILL / "scripts/inkframe"


class SkillTests(unittest.TestCase):
    def setUp(self):
        self.temp = TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.home = Path(self.temp.name)
        self.links = [self.home / client / "skills/inkframe-public" for client in (".agents", ".claude")]
        self.bridge = runpy.run_path(str(CLI))

    def link(self, *args, status=0):
        result = subprocess.run(
            [sys.executable, ROOT / "script/link_skills.py", *args],
            env={**os.environ, "HOME": str(self.home)}, capture_output=True, text=True,
        )
        self.assertEqual(result.returncode, status, result.stderr)

    def test_both_clients_resolve_the_same_helper(self):
        self.link()
        self.link()
        for link in self.links:
            self.assertEqual((link / "scripts/inkframe").resolve(), CLI)
            self.assertTrue((link / "SKILL.md").is_file())
        self.link("--remove")
        self.assertTrue(all(not link.is_symlink() for link in self.links))

    def test_conflict_does_not_replace_or_partially_link(self):
        self.links[1].mkdir(parents=True)
        self.link(status=2)
        self.link("--remove")
        self.assertFalse(self.links[0].is_symlink())
        self.assertTrue(self.links[1].is_dir())
        self.assertFalse(self.links[1].is_symlink())

    def test_closest_folder_and_explicit_project(self):
        choose = self.bridge["choose"]
        projects = [{"name": "A", "sourcePath": str(self.home)},
                    {"name": "B", "sourcePath": str(self.home / "sub")}]
        args = argparse.Namespace(project=None, folder=self.home / "sub/test")
        self.assertEqual(choose(projects, args)["name"], "B")
        with self.assertRaises(ValueError):
            choose(projects + [projects[1]], args)
        args.project = "a"
        self.assertEqual(choose(projects, args)["name"], "A")

    def test_blank_workspace_needs_no_name(self):
        choose = self.bridge["choose"]
        workspace = {"name": "Studio"}
        args = argparse.Namespace(project=None, folder=None)
        self.assertIs(choose([workspace], args), workspace)
        with self.assertRaises(ValueError):
            choose([workspace, {"name": "Work"}], args)
        args.project = "Missing"
        with self.assertRaises(ValueError):
            choose([workspace], args)
        args.project = None
        args.folder = self.home
        with self.assertRaises(ValueError):
            choose([workspace], args)

    def test_changed_preview_is_never_delivered(self):
        project = dict(id="demo", name="Demo", hidden=False, directory="")
        (self.home / "projects.json").write_text(json.dumps(dict(projects=[project])))
        (self.home / "Profiles").mkdir()
        (self.home / "Profiles/General.json").write_text(json.dumps(dict(projectID="demo", types=[])))
        args = argparse.Namespace(action="open", project="Demo", kind=None, new_project=None, direct=True, type=None, prompt="test",
                                  ref=[], size=None, model=None, quality=None, transparent=None, common=None,
                                  count=1, expect="stale")
        packet = dict(project="Demo", type="direct", output="PNG", estimatedUSD=0, finalPlan={},
                      draft={"useDirection": False}, apiSize="1024x1024")
        run = self.bridge["run"]
        with patch.dict(run.__globals__, BASE=self.home, preview=lambda _: (packet, b"current"),
                        deliver=lambda _: self.fail("unexpected app handoff")):
            with self.assertRaisesRegex(ValueError, "preview changed"):
                run(args)


    def test_new_project_and_preview_must_match(self):
        preview = self.bridge["preview"]
        request = dict(projectID=None, count=1, newProject={"name": "Books", "kind": "앱"})
        packet = dict(project="Books", newProjectKind="앱", draft={"count": 1})
        with patch.dict(preview.__globals__, native=lambda *_: (packet, b"draft")):
            self.assertEqual(preview(request)[0], packet)
            for key, value in [("project", "Other"), ("newProjectKind", "게임"),
                               ("projectID", "existing"), ("createOnly", True)]:
                with patch.dict(packet, {key: value}):
                    with self.assertRaises(ValueError):
                        preview(request)

    def test_creation_is_opt_in_and_has_no_fallback(self):
        (self.home / "projects.json").write_text(json.dumps({"projects": []}))
        run = self.bridge["run"]
        args = argparse.Namespace(action="preview", project=None, new_project="A", kind=None)
        with patch.dict(run.__globals__, BASE=self.home,
                        deliver=lambda *a, **kw: self.fail("unexpected handoff")):
            with self.assertRaisesRegex(ValueError, "kind"):
                run(args)
            args.new_project = None
            args.kind = "app"
            with self.assertRaisesRegex(ValueError, "name"):
                run(args)

    def test_preview_rejects_a_changed_project_category(self):
        (self.home / "projects.json").write_text(json.dumps({"projects": []}))
        args = argparse.Namespace(action="preview", new_project="A", kind="design", direct=True,
                                  type=None, prompt="Blue", ref=[], size=None, model=None,
                                  quality=None, transparent=None, common=None, count=1)
        def native(command, request=None):
            if command == "--draft-templates":
                return {"앱": [], "디자인": []}, b""
            packet = dict(project="A", newProjectKind=request["newProject"]["kind"], type="direct",
                          apiSize="1024x1024", output="PNG", estimatedUSD=0, finalPlan={},
                          draft={"count": 1, "useDirection": True})
            return packet, json.dumps(packet).encode()

        run = self.bridge["run"]
        with patch.dict(run.__globals__, BASE=self.home, native=native,
                        deliver=lambda *a, **kw: self.fail("unexpected handoff")):
            result = run(args)
            self.assertFalse(result["generated"])
            args.expect = result["previewID"]
            args.action = "open"
            args.kind = "app"
            with self.assertRaisesRegex(ValueError, "preview changed"):
                run(args)


if __name__ == "__main__":
    unittest.main()
