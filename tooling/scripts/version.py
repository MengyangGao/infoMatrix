#!/usr/bin/env python3
"""Check or regenerate the version fields used by all application packages."""

import argparse
import json
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]


def values():
    version = (ROOT / "VERSION").read_text().strip()
    match = re.fullmatch(r"(\d+)\.(\d+)\.(\d+)(?:-[0-9A-Za-z.-]+)?", version)
    if not match:
        raise ValueError("VERSION must contain a semantic version")
    major, minor, patch = map(int, match.groups())
    if minor >= 1000 or patch >= 1000:
        raise ValueError(
            "Minor and patch must be below 1000 for Android version-code derivation"
        )
    build = max(1, major * 1_000_000 + minor * 1000 + patch)
    if build > 2_100_000_000:
        raise ValueError("Derived Android version code is too large")
    return version, ".".join(match.groups()), build


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--write", action="store_true")
    parser.add_argument("--build-number", action="store_true")
    args = parser.parse_args()
    version, base, build = values()
    if args.build_number:
        print(build)
        return
    replacements = {
        "core/Cargo.toml": [(r'^version = "[^"]+"', f'version = "{version}"')],
        "apps/flutter/pubspec.yaml": [
            (r"^version: .+", f"version: {version}+{build}"),
            (r"^  msix_version: .+", f"  msix_version: {base}.0"),
        ],
        "apps/apple/XcodeGen/project.yml": [
            (r"^    MARKETING_VERSION: .+", f'    MARKETING_VERSION: "{base}"'),
            (
                r"^    CURRENT_PROJECT_VERSION: .+",
                f'    CURRENT_PROJECT_VERSION: "{build}"',
            ),
        ],
    }
    mismatches = []
    for name, changes in replacements.items():
        path = ROOT / name
        old = path.read_text()
        new = old
        for pattern, replacement in changes:
            if not re.search(pattern, new, re.M):
                raise ValueError(f"Missing version field in {name}: {pattern}")
            new = re.sub(pattern, replacement, new, flags=re.M)
        if new != old:
            if args.write:
                path.write_text(new)
            else:
                mismatches.append(name)
    for name in ["packages/npm/package.json", "packages/npm/package-lock.json"]:
        path = ROOT / name
        data = json.loads(path.read_text())
        old_version = data["version"]
        data["version"] = version
        if name.endswith("package-lock.json"):
            old_root = data["packages"][""]["version"]
            data["packages"][""]["version"] = version
        else:
            old_root = version
        if (old_version, old_root) != (version, version):
            if args.write:
                path.write_text(json.dumps(data, indent=2) + "\n")
            else:
                mismatches.append(name)
    if mismatches:
        raise SystemExit(
            "Version mismatch: "
            + ", ".join(mismatches)
            + "\nRun python3 tooling/scripts/version.py --write, then refresh the Cargo lockfile."
        )
    print(f"Version {version}; package build {build}; all checked fields agree.")


if __name__ == "__main__":
    main()
