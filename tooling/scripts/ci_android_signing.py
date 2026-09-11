#!/usr/bin/env python3
"""Configure signing on an ephemeral CI runner without logging credential values."""

import base64
import os
from pathlib import Path
from version import ROOT


def property_value(value):
    output = []
    for char in value:
        if char == "\\":
            output.append("\\\\")
        elif char in " :=#!":
            output.append("\\" + char)
        elif ord(char) < 32 or ord(char) > 126:
            data = char.encode("utf-16-be")
            output += ["\\u" + data[i : i + 2].hex() for i in range(0, len(data), 2)]
        else:
            output.append(char)
    return "".join(output)


def main():
    if os.environ.get("GITHUB_ACTIONS") != "true":
        raise SystemExit("This helper is only for an ephemeral GitHub Actions runner.")
    required = ["KEYSTORE_B64", "KEYSTORE_PASSWORD", "KEY_ALIAS", "KEY_PASSWORD"]
    present = [bool(os.environ.get(key)) for key in required]
    if any(present) and not all(present):
        raise SystemExit(
            "Android signing material is incomplete; provide all four signing secrets."
        )
    with open(os.environ["GITHUB_ENV"], "a") as env:
        if not any(present):
            env.write("INFOMATRIX_ANDROID_ALLOW_DEBUG_SIGNING=1\n")
            print(
                "No release keystore configured; artifacts will be labelled development previews."
            )
            return
        keystore = Path(os.environ["RUNNER_TEMP"]) / "infomatrix-release.jks"
        keystore.write_bytes(
            base64.b64decode(os.environ["KEYSTORE_B64"], validate=True)
        )
        keystore.chmod(0o600)
        properties = ROOT / "apps/flutter/android/key.properties"
        if properties.exists():
            raise SystemExit("Refusing to replace existing signing properties")
        values = {
            "storeFile": str(keystore),
            "storePassword": os.environ["KEYSTORE_PASSWORD"],
            "keyAlias": os.environ["KEY_ALIAS"],
            "keyPassword": os.environ["KEY_PASSWORD"],
        }
        properties.write_text(
            "".join(f"{key}={property_value(value)}\n" for key, value in values.items())
        )
        properties.chmod(0o600)
        env.write("INFOMATRIX_REQUIRE_SIGNED_RELEASE=1\n")


if __name__ == "__main__":
    main()
