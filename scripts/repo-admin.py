#!/usr/bin/env python3
"""Inspect and maintain the Praxis marketplace from a terminal."""

import json
import os
from pathlib import Path
import re
import stat
import sys
from tempfile import NamedTemporaryFile

ROOT = Path(__file__).resolve().parent.parent
MARKETPLACE = ROOT / ".claude-plugin" / "marketplace.json"
PLUGIN_NAME = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*")


def read_marketplace():
    source = MARKETPLACE.read_text(encoding="utf-8")
    marketplace = json.loads(source)
    if not isinstance(marketplace, dict) or not isinstance(marketplace.get("plugins"), list):
        raise ValueError("Marketplace must contain a plugins array.")
    for entry in marketplace["plugins"]:
        if not isinstance(entry, dict) or not isinstance(entry.get("name"), str) or "source" not in entry:
            raise ValueError("Every marketplace entry must have a name and source.")
    if not isinstance(marketplace.get("name"), str) or not marketplace["name"]:
        raise ValueError("Marketplace must have a name.")
    return source, marketplace


def local_source(marketplace, entry):
    source = entry["source"]
    if not isinstance(source, str):
        return None
    if source == "." or source.startswith("./"):
        return Path(source)
    metadata = marketplace.get("metadata") or {}
    if isinstance(metadata, dict) and isinstance(metadata.get("pluginRoot"), str) and "/" not in source:
        return Path(metadata["pluginRoot"]) / source
    return None


def show_status(marketplace):
    name = marketplace["name"]
    skills = sorted(p.parent.name for p in (ROOT / "skills").glob("*/SKILL.md") if p.is_file())
    sources = {}
    used_names = set()
    for entry in marketplace["plugins"]:
        sources.setdefault(local_source(marketplace, entry), []).append(entry["name"])
        used_names.add(entry["name"])

    bundles = ", ".join(f"{plugin}@{name}" for plugin in sources.get(Path("."), []))
    print(f"\nMarketplace: {name}")
    print(f"Root bundle: {bundles or 'none'}")
    print("Standalone skill entries:")
    if not skills:
        print("  No skill files found.")
    missing = []
    for skill in skills:
        standalone = sources.get(Path("skills") / skill, [])
        if standalone:
            status = ", ".join(f"{plugin}@{name}" for plugin in standalone)
        elif skill in used_names:
            status = f"missing (entry name {skill}@{name} is already in use)"
        elif not PLUGIN_NAME.fullmatch(skill):
            status = "missing (directory name must be lowercase kebab-case to add it)"
        else:
            status = "missing"
            missing.append(skill)
        print(f"  {skill:<24} {status}")

    for path, plugins in sources.items():
        if path is not None and path.parent == Path("skills") and path.name not in skills:
            print(f"  Stale entry: {', '.join(plugins)} points to {path} without SKILL.md")
    return missing


def marketplace_description(skill):
    lines = (ROOT / "skills" / skill / "SKILL.md").read_text(encoding="utf-8").splitlines()
    if lines and lines[0] == "---":
        for line in lines[1:]:
            if line in {"---", "..."}:
                break
            if line.startswith("description:"):
                value = line.partition(":")[2].strip()
                # Reuse plain, single-line text. Prompt for more complex YAML.
                if value and value[0] not in "\"'|>[{&*!#%@`" and " #" not in value:
                    return value
                break
    while True:
        description = input(f"Marketplace description for {skill}: ").strip()
        if description:
            return description
        print("Enter a short description for the marketplace listing.")


def add_entries(marketplace, original, skills):
    for skill in skills:
        marketplace["plugins"].append({
            "name": skill,
            "source": f"./skills/{skill}",
            "description": marketplace_description(skill),
        })
    updated = json.dumps(marketplace, ensure_ascii=False, indent=2) + "\n"
    temporary_path = None
    try:
        with NamedTemporaryFile(
            mode="w", encoding="utf-8", dir=MARKETPLACE.parent, delete=False
        ) as temporary:
            temporary_path = Path(temporary.name)
            temporary.write(updated)
        temporary_path.chmod(stat.S_IMODE(MARKETPLACE.stat().st_mode))
        if MARKETPLACE.read_text(encoding="utf-8") != original:
            raise ValueError("Marketplace changed while the menu was open. No entries were written.")
        os.replace(temporary_path, MARKETPLACE)
    finally:
        if temporary_path is not None:
            temporary_path.unlink(missing_ok=True)
    print(f"Added: {', '.join(skills)}")


def main():
    try:
        while True:
            original, marketplace = read_marketplace()
            missing = show_status(marketplace)
            print("\n[r] Refresh   [q] Quit")
            if missing:
                print("[a] Add all missing standalone entries")
                for number, skill in enumerate(missing, 1):
                    print(f"[{number}] Add {skill}")
            choice = input("Choice: ").strip().lower()
            if choice == "q":
                return 0
            if choice == "r":
                continue
            selections = {str(number): [skill] for number, skill in enumerate(missing, 1)}
            if missing:
                selections["a"] = missing
            if choice in selections:
                add_entries(marketplace, original, selections[choice])
            else:
                print("Choose one of the listed options.")
    except (EOFError, KeyboardInterrupt):
        print()
        return 0
    except (OSError, ValueError) as error:
        print(f"Repository administration failed: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
