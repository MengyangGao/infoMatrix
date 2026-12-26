from pathlib import Path
import json
import sys
import tempfile
import unittest

SCRIPTS = Path(__file__).resolve().parents[1] / "scripts"
sys.path.insert(0, str(SCRIPTS))
import prepare_release
import release_manifest
import version


class ReleaseContractTest(unittest.TestCase):
    def test_linux_portable_archive_is_checksummed(self):
        with tempfile.TemporaryDirectory() as temp:
            directory = Path(temp)
            (directory / "InfoMatrix-linux-x64.tar.gz").write_bytes(b"archive fixture")
            (directory / "InfoMatrix-linux-x64.deb").write_bytes(b"package fixture")
            release_manifest.write_manifest("linux", directory, "unsigned")
            manifests, files = prepare_release.collect(
                directory, ["linux"], version.values()[0]
            )
            self.assertEqual(len(manifests["linux"]["artifacts"]), 2)
            self.assertEqual(len(files), 4)

    def test_rejects_mixed_builds_and_invalid_size(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            for platform, name in prepare_release.REQUIRED.items():
                directory = root / platform
                directory.mkdir()
                (directory / name).write_bytes(b"package fixture")
                release_manifest.write_manifest(platform, directory, "unsigned")
            platforms = list(prepare_release.REQUIRED)
            path = root / "windows/InfoMatrix-windows-x64.manifest.json"
            record = json.loads(path.read_text())
            current = version.values()[0]
            prepare_release.collect(root, platforms, current, revision=record["revision"])
            with self.assertRaisesRegex(ValueError, "Unexpected source revision"):
                prepare_release.collect(root, platforms, current, revision="old-tag")
            for field in ("revision", "build_number"):
                path.write_text(json.dumps({**record, field: "different"}))
                with self.assertRaisesRegex(ValueError, "Mixed build"):
                    prepare_release.collect(root, platforms, current)
            record["artifacts"][0]["bytes"] += 1
            path.write_text(json.dumps(record))
            with self.assertRaisesRegex(ValueError, "changed artifact"):
                prepare_release.collect(root, platforms, current)

    def test_checked_in_versions_agree(self):
        import subprocess

        subprocess.run([sys.executable, str(SCRIPTS / "version.py")], check=True)

    def test_modified_or_missing_artifact_is_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            directory = Path(temp)
            file = directory / "InfoMatrix-macos.zip"
            file.write_bytes(b"unit-test fixture")
            record = release_manifest.write_manifest("macos", directory, "adhoc")
            manifests, files = prepare_release.collect(
                directory, ["macos"], version.values()[0]
            )
            self.assertEqual(manifests["macos"]["artifacts"], record["artifacts"])
            self.assertIsNone(
                prepare_release.cask_update(
                    manifests, version.values()[0], directory / "cask.rb"
                )
            )
            file.write_bytes(b"changed")
            with self.assertRaisesRegex(ValueError, "changed artifact"):
                prepare_release.collect(directory, ["macos"], version.values()[0])

    def test_cask_only_uses_a_stable_notarized_artifact(self):
        with tempfile.TemporaryDirectory() as temp:
            out = Path(temp) / "cask.rb"
            records = {
                "macos": {
                    "notarized": True,
                    "artifacts": [{"name": "InfoMatrix-macos.zip", "sha256": "a" * 64}],
                }
            }
            self.assertIsNone(prepare_release.cask_update(records, "1.0.0-rc.1", out))
            prepare_release.cask_update(records, "1.0.0", out)
            self.assertIn('version "1.0.0"', out.read_text())
            self.assertIn('sha256 "' + "a" * 64 + '"', out.read_text())

    def test_no_incomplete_cross_platform_release(self):
        with tempfile.TemporaryDirectory() as temp:
            with self.assertRaisesRegex(ValueError, "Missing platforms"):
                prepare_release.collect(Path(temp), ["macos", "windows"], "1.0.0")


if __name__ == "__main__":
    unittest.main()
