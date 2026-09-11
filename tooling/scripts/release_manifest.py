#!/usr/bin/env python3
"""Write hashes and explicit signing metadata for one platform's local artifacts."""

import argparse
import hashlib
import json
import os
from pathlib import Path
import subprocess
from version import ROOT, values

EXTENSIONS = {".zip", ".dmg", ".deb", ".apk", ".aab", ".msix", ".ipa"}
PREFIX = {
    "macos": "InfoMatrix-macos",
    "ios": "InfoMatrix-iOS",
    "windows": "InfoMatrix-windows-x64",
    "linux": "InfoMatrix-linux-x64",
    "android": "InfoMatrix-android",
}


def digest(path):
    value = hashlib.sha256()
    with path.open("rb") as stream:
        for block in iter(lambda: stream.read(1024 * 1024), b""):
            value.update(block)
    return value.hexdigest()


def source_digest():
    files = (
        subprocess.check_output(
            ["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"],
            cwd=ROOT,
        )
        .decode()
        .split("\0")
    )
    value = hashlib.sha256()
    for name in sorted(set(files)):
        if not name or not name.startswith(
            (
                "core/",
                "apps/",
                "tooling/scripts/",
                "VERSION",
                "rust-toolchain.toml",
                "packages/npm/",
            )
        ):
            continue
        if "/Tests/" in name or "/test/" in name or "/tests/" in name:
            continue
        file = ROOT / name
        if file.is_file():
            value.update(name.encode() + b"\0" + bytes.fromhex(digest(file)))
    return value.hexdigest()


def write_manifest(platform, directory, signing):
    version, _, build = values()
    files = sorted(
        p
        for p in directory.iterdir()
        if (p.suffix in EXTENSIONS or p.name.endswith(".tar.gz")) and p.is_file()
    )
    if not files:
        raise ValueError(f"No release artifacts in {directory}")
    artifacts = [
        {"name": p.name, "sha256": digest(p), "bytes": p.stat().st_size} for p in files
    ]
    prefix = PREFIX[platform]
    (directory / (prefix + ".SHA256SUMS")).write_text(
        "".join(f"{p['sha256']}  {p['name']}\n" for p in artifacts)
    )
    report = {
        "version": version,
        "platform": platform,
        "build_number": os.environ.get("INFOMATRIX_BUILD_NUMBER", str(build)),
        "signing": signing,
        "notarized": signing == "notarized",
        "revision": subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True
        ).strip(),
        "source_dirty": bool(
            subprocess.check_output(["git", "status", "--porcelain"], cwd=ROOT)
        ),
        "source_sha256": source_digest(),
        "artifacts": artifacts,
    }
    output = directory / (prefix + ".manifest.json")
    output.write_text(json.dumps(report, indent=2) + "\n")
    print(output)
    return report


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("platform", choices=PREFIX)
    parser.add_argument("directory", type=Path)
    parser.add_argument(
        "--signing",
        required=True,
        choices=["unsigned", "development", "adhoc", "signed", "notarized"],
    )
    args = parser.parse_args()
    write_manifest(args.platform, args.directory, args.signing)
