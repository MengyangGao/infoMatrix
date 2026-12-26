#!/usr/bin/env python3
"""Validate release artifacts; optionally upload them to a reviewable GitHub draft."""

import argparse
import json
from pathlib import Path
import re
import subprocess
from release_manifest import PREFIX, digest
from version import ROOT, values

REQUIRED = {
    "macos": "InfoMatrix-macos.zip",
    "windows": "InfoMatrix-windows-x64.zip",
    "linux": "InfoMatrix-linux-x64.tar.gz",
}


def collect(directory, platforms, version, *, revision=None):
    manifests = {}
    files = []
    for path in sorted(directory.rglob("*.manifest.json")):
        record = json.loads(path.read_text())
        platform = record["platform"]
        if platform not in platforms:
            continue
        if platform in manifests or record["version"] != version:
            raise ValueError("Duplicate platform or inconsistent release version")
        if path.is_symlink() or path.name != PREFIX[platform] + ".manifest.json":
            raise ValueError("Unexpected manifest filename")
        if revision and record.get("revision") != revision:
            raise ValueError(f"Unexpected source revision for {platform}")
        if manifests:
            previous = next(iter(manifests.values()))
            if (record["build_number"], record["revision"]) != (
                previous["build_number"], previous["revision"]
            ):
                raise ValueError("Mixed build numbers or Git revisions")
        lines = []
        names = []
        for artifact in record["artifacts"]:
            name = artifact["name"]
            if Path(name).name != name or "\\" in name:
                raise ValueError("Unsafe release artifact name")
            if not re.fullmatch(re.escape(PREFIX[platform]) + r"[-.][a-zA-Z0-9.-]+", name):
                raise ValueError(f"Unexpected {platform} artifact name: {name}")
            file = path.parent / name
            if (
                file.is_symlink()
                or not file.is_file()
                or file.stat().st_size == 0
                or file.stat().st_size != artifact["bytes"]
                or digest(file) != artifact["sha256"]
            ):
                raise ValueError(f"Missing or changed artifact: {name}")
            files.append(file)
            names.append(name)
            lines.append(f"{artifact['sha256']}  {name}\n")
        expected = REQUIRED.get(platform)
        if expected and expected not in names:
            raise ValueError(f"Missing required artifact: {expected}")
        if platform == "android" and not any(name.endswith(".apk") for name in names):
            raise ValueError("Missing Android APK")
        if platform == "ios" and not any(
            name.endswith((".ipa", "-simulator.zip")) for name in names
        ):
            raise ValueError("Missing iOS artifact")
        sums = path.parent / (PREFIX[platform] + ".SHA256SUMS")
        if sums.is_symlink() or sums.read_text() != "".join(lines):
            raise ValueError(f"Checksum manifest does not agree: {sums}")
        files += [sums, path]
        manifests[platform] = record
    if set(manifests) != set(platforms):
        raise ValueError(
            "Missing platforms: " + ", ".join(sorted(set(platforms) - set(manifests)))
        )
    if len({file.name for file in files}) != len(files):
        raise ValueError("Duplicate release filenames")
    return manifests, files


def cask_update(manifests, version, output):
    mac = manifests.get("macos", {})
    if mac.get("notarized") is not True or "-" in version:
        return None
    archive = next(a for a in mac["artifacts"] if a["name"] == "InfoMatrix-macos.zip")
    text = (ROOT / "Casks/infomatrix.rb").read_text()
    text = re.sub(r'^  version "[^"]+"', f'  version "{version}"', text, flags=re.M)
    text = re.sub(
        r'^  sha256 "[^"]+"', f'  sha256 "{archive["sha256"]}"', text, flags=re.M
    )
    output.write_text(text)
    return output


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--directory", type=Path, default=ROOT / "dist/releases")
    parser.add_argument("--platforms", nargs="+", choices=PREFIX, default=list(PREFIX))
    parser.add_argument(
        "--draft",
        action="store_true",
        help="Create/update a GitHub draft; never modify a published release",
    )
    args = parser.parse_args()
    version, _, _ = values()
    revision = None
    if args.draft:
        revision = subprocess.check_output(
            ["git", "rev-parse", "HEAD"], cwd=ROOT, text=True
        ).strip()
    manifests, files = collect(args.directory, args.platforms, version, revision=revision)
    cask = cask_update(manifests, version, args.directory / "InfoMatrix-homebrew.rb")
    if cask:
        files.append(cask)
    notes = args.directory / "release-notes.md"
    lines = [
        f"InfoMatrix {version}",
        "",
        "RSS subscriptions, saved pages and editable notes, backed by local SQLite.",
        "",
        "| Platform | Signing / package status |",
        "| --- | --- |",
    ]
    lines += [f"| {p} | {record['signing']} |" for p, record in manifests.items()]
    lines += [
        "",
        "The iOS simulator archive and Android development-signed preview are test artifacts. Store distribution requires the owner’s signing and provisioning setup.",
    ]
    if not cask:
        lines += [
            "",
            "No Homebrew update was generated: a stable, notarized macOS package is required.",
        ]
    else:
        lines += [
            "",
            "The attached Homebrew cask is ready for a separate reviewed update after this release is published.",
        ]
    notes.write_text("\n".join(lines) + "\n")
    print(f"Validated {len(files)} files for {version}: " + ", ".join(manifests))
    if not args.draft:
        return
    tag = "v" + version
    if (
        subprocess.check_output(
            ["git", "describe", "--tags", "--exact-match"], cwd=ROOT, text=True
        ).strip()
        != tag
    ):
        raise ValueError("A draft release must be built from the exact VERSION tag")
    result = subprocess.run(
        ["gh", "release", "view", tag, "--json", "isDraft"],
        cwd=ROOT,
        capture_output=True,
        text=True,
    )
    if result.returncode == 0:
        if not json.loads(result.stdout)["isDraft"]:
            raise ValueError("Refusing to overwrite a published release")
        subprocess.run(
            ["gh", "release", "upload", tag, "--clobber", *map(str, files)],
            cwd=ROOT,
            check=True,
        )
        subprocess.run(
            ["gh", "release", "edit", tag, "--notes-file", str(notes)],
            cwd=ROOT,
            check=True,
        )
    else:
        command = [
            "gh",
            "release",
            "create",
            tag,
            "--verify-tag",
            "--draft",
            "--title",
            tag,
            "--notes-file",
            str(notes),
            *map(str, files),
        ]
        if "-" in version:
            command.append("--prerelease")
        subprocess.run(command, cwd=ROOT, check=True)


if __name__ == "__main__":
    main()
