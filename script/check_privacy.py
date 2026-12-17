#!/usr/bin/env python3
"""Offline publication checks. Never print the contents or names of rejected files."""
import argparse
import hashlib
import os
from pathlib import Path
import re
import stat
import subprocess
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
# Public release inventory. Explicit additions prevent accidental publication of new local files.
# Pin the reviewed figures by name and content. New or modified binaries fail closed.
FIGURES = {
    "docs/images/credits.en.svg": "391f6ee9528257c6dd7f6995a17924e258bc560262324221bf49753b04524b98",
    "docs/images/credits.ko.svg": "f49010edfeefdb114a7160c35741bda8e2c5151f87c38072c1815589d41ac06f",
    "docs/images/review.png": "61bb7945ec7c76d9c2378fac7645e64b985a5b3be1b5a930ce4b746c668079d1",
    "docs/images/workflow.en.svg": "7abe496a631d4dc2cc9dbd6e69abe7705bba95e2749c8dfad90fb9f555618179",
    "docs/images/workflow.ko.svg": "97d76a6db284172cf10f8aa271fc7f3ac86e229b5b68c8d2f123d2034445018b",
    "docs/images/workspace.png": "a07ea76d8294e32ded241da7cb591ff75d69ac8922d62e984b721b1795c1c924",
}

FILES = frozenset("""
.codex/environments/environment.toml
.githooks/pre-push
.gitignore
.swift-format
AGENTS.md
CLAUDE.md
Package.swift
README.ko.md
README.md
Sources/Inkframe/AgentDraft.swift
Sources/Inkframe/Artwork.swift
Sources/Inkframe/Batch.swift
Sources/Inkframe/BatchInspector.swift
Sources/Inkframe/Credit.swift
Sources/Inkframe/DraftReceiver.swift
Sources/Inkframe/Inkframe.swift
Sources/Inkframe/OutputSize.swift
Sources/Inkframe/Preferences.swift
Sources/Inkframe/ProjectLibrary.swift
Sources/Inkframe/ProjectTemplates.swift
Sources/Inkframe/ProjectViews.swift
Sources/Inkframe/PublicWorkspace.swift
Sources/Inkframe/ReferenceUpload.swift
Sources/Inkframe/RequestInspector.swift
Sources/Inkframe/Studio.swift
Sources/Inkframe/StudioCore.swift
Sources/Inkframe/TypeEditor.swift
Sources/Inkframe/WorkProfile.swift
Tests/InkframeTests/AgentDraftTests.swift
Tests/InkframeTests/BatchTests.swift
Tests/InkframeTests/CreditStatusTests.swift
Tests/InkframeTests/OutputTests.swift
Tests/InkframeTests/ProjectTests.swift
Tests/InkframeTests/StudioTests.swift
Tests/InkframeTests/WorkProfileTests.swift
Tests/test_privacy.py
Tests/test_skills.py
script/build_and_run.sh
script/check_privacy.py
script/icon.swift
script/link_skills.py
skills/inkframe-public/SKILL.md
skills/inkframe-public/agents/openai.yaml
skills/inkframe-public/scripts/inkframe
""".split()) | frozenset(FIGURES)

PATHS = re.compile(rb"(?:/(?:Users|home)/[^\s/]+/|[a-z]:[\\/]Users[\\/]|file:///(?:private/)?(?:tmp|var)/)", re.I)
RULES = {
    "local path": PATHS,
    "email": re.compile(rb"[\w.+-]+@(?!users\.noreply\.github\.com\b)[\w.-]+\.[a-z]{2,}", re.I),
    "key or token": re.compile(rb"(?:sk-|gh[pousr]_|github_pat_|xox[baprs]-|AKIA)[a-zA-Z0-9_-]{16,}|-----BEGIN [A-Z ]*PRIVATE KEY-----"),
    "credential assignment": re.compile(rb"""(?i)\b(?:api[_-]?key|password|token|secret)\s*[:=]\s*['"][^'"\s]{12,}['"]"""),
    "phone number": re.compile(rb"(?<!\d)(?:\+82[- ]?10|010)[- ]?\d{3,4}[- ]?\d{4}(?!\d)"),
}


class Rejected(Exception):
    pass


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT, stderr=subprocess.DEVNULL)


def inspect(data):
    for reason, pattern in RULES.items():
        if pattern.search(data):
            raise Rejected(reason)
    if b"\0" in data:
        raise Rejected("unexpected binary")
    data.decode("utf-8")


def inspect_file(name, data):
    if name in FIGURES:
        if hashlib.sha256(data).hexdigest() != FIGURES[name]:
            raise Rejected("unreviewed documentation figure")
        if name.endswith(".png"):
            return
    inspect(data)


def validate(names):
    if set(names) != FILES:
        raise Rejected("release inventory mismatch. Review git status and FILES locally")


def checkout():
    if (ROOT / ".git").exists():
        names = git("ls-files", "-z", "--cached", "--others", "--exclude-standard").decode().split("\0")[:-1]
        validate(names)
    files = {}
    for name in sorted(FILES):
        path = ROOT / name
        if path.resolve() != path or not path.is_file():
            raise Rejected("missing source or symbolic link")
        data = path.read_bytes()
        inspect_file(name, data)
        files[name] = (data, bool(path.stat().st_mode & 0o111))
    return files


def write_zip(path, files):
    # Archive the exact validated bytes, with no Finder attributes, local ownership or timestamps.
    with path.open("xb") as stream, zipfile.ZipFile(stream, "w") as archive:
        for name, (data, executable) in files.items():
            item = zipfile.ZipInfo("Inkframe-Public/" + name)
            item.create_system = 3
            item.external_attr = (stat.S_IFREG | (0o755 if executable else 0o644)) << 16
            archive.writestr(item, data, compress_type=zipfile.ZIP_DEFLATED)


def check_push(lines):
    # Check committed history, including files deleted before the first public push.
    checked = set()
    commits = set()
    for line in lines:
        _, oid, _, _ = line.split()
        if not re.fullmatch(r"[0-9a-f]{40}|[0-9a-f]{64}", oid):
            raise Rejected("invalid revision")
        if not oid.strip("0"):
            continue
        if git("cat-file", "-t", oid).strip() != b"commit":
            raise Rejected("only branches and lightweight commit tags are supported")
        commits.update(git("rev-list", oid).decode().splitlines())
    for revision in commits:
        inspect(git("cat-file", "commit", revision))
        for entry in git("ls-tree", "-rz", revision).split(b"\0")[:-1]:
            head, name = entry.split(b"\t", 1)
            mode, _, blob = head.split()
            if mode not in (b"100644", b"100755") or name.decode() not in FILES:
                raise Rejected("unexpected file or link in history")
            if (name, blob) not in checked:
                inspect_file(name.decode(), git("cat-file", "blob", blob))
                checked.add((name, blob))


def check_bundle(app):
    for path in app.rglob("*"):
        if path.is_symlink():
            raise Rejected("link in app bundle")
        if path.is_file():
            data = path.read_bytes()
            if PATHS.search(data) or os.fsencode(ROOT) in data or os.fsencode(Path.home()) + b"/" in data:
                raise Rejected("local build path in app bundle")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--zip", type=Path, help="Write a new source ZIP after validation")
    mode.add_argument("--bundle", type=Path, help="Check a signed app for local build paths")
    mode.add_argument("--push", action="store_true", help="Validate outgoing Git history on stdin")
    args = parser.parse_args()
    try:
        if args.push:
            check_push(sys.stdin)
        elif args.bundle:
            if not (args.bundle / "Contents/MacOS/InkframePublic").is_file():
                raise Rejected("missing app executable")
            check_bundle(args.bundle)
        else:
            files = checkout()
            if args.zip:
                write_zip(args.zip, files)
    except Rejected as error:
        sys.exit(f"Privacy check stopped: {error}.")
    except (OSError, RuntimeError, ValueError, subprocess.SubprocessError):
        sys.exit("Privacy check stopped. Check repository, permissions or existing output.")
    print("Privacy check passed.")


if __name__ == "__main__":
    main()
