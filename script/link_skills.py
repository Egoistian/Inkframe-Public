#!/usr/bin/env python3
"""Link the same skill to Codex and Claude Code without replacing an existing skill."""
import argparse
from pathlib import Path

source = Path(__file__).resolve().parents[1] / "skills/inkframe-public"
roots = {"codex": ".agents", "claude": ".claude"}
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--remove", action="store_true", help="Only remove links pointing to this checkout")
parser.add_argument("--client", choices=roots)
args = parser.parse_args()
links = [Path.home() / directory / "skills" / source.name for client, directory in roots.items()
         if not args.client or args.client == client]


def owned(link):
    return link.is_symlink() and link.readlink() == source


def display(link):
    return "~/" + str(link.relative_to(Path.home()))


try:
    if not args.remove:
        for link in links:
            if (link.exists() or link.is_symlink()) and not owned(link):
                parser.error(f"Already in use, leaving both locations untouched: {display(link)}")
    for link in links:
        if args.remove:
            if owned(link):
                link.unlink()
                print(f"Removed {display(link)}")
        else:
            if not owned(link):
                link.parent.mkdir(parents=True, exist_ok=True)
                link.symlink_to(source, target_is_directory=True)
            print(f"Linked {display(link)}")
except OSError:
    parser.exit(2, "Cannot update the skill links. Check local directory permissions.\n")
