#!/usr/bin/env bash
set -Eeuo pipefail
[[ "${GITHUB_ACTIONS:-}" == true && -n "${RUNNER_TEMP:-}" ]] || { echo 'This helper is only for an ephemeral GitHub Actions runner.' >&2; exit 2; }
KEYCHAIN_PATH="$RUNNER_TEMP/infomatrix-signing.keychain-db"
if [[ "${1:-}" == --cleanup ]]; then
  if [[ -f "$RUNNER_TEMP/infomatrix-keychains.json" ]]; then
    python3 - <<'PY'
import json,os,subprocess
paths=json.load(open(os.path.join(os.environ['RUNNER_TEMP'],'infomatrix-keychains.json')))
subprocess.run(['security','list-keychains','-d','user','-s',*paths],check=True)
PY
  fi
  [[ ! -f "$KEYCHAIN_PATH" ]] || security delete-keychain "$KEYCHAIN_PATH"
  if [[ -n "${INFOMATRIX_CI_PROFILE_PATH:-}" ]]; then rm -f "$INFOMATRIX_CI_PROFILE_PATH"; fi
  rm -f "$RUNNER_TEMP/infomatrix-signing.p12" "$RUNNER_TEMP/infomatrix.mobileprovision"
  exit 0
fi
if [[ -n "${APPLE_CERTS_P12_B64:-}" ]]; then
  [[ -n "${APPLE_CERTS_PASSWORD:-}" ]] || { echo 'The signing certificate password is missing.' >&2; exit 2; }
  KEYCHAIN_PASSWORD="${APPLE_KEYCHAIN_PASSWORD:-$(openssl rand -hex 32)}"
  python3 - <<'PY'
import base64,json,os,pathlib,shlex,subprocess
root=pathlib.Path(os.environ['RUNNER_TEMP'])
path=root/'infomatrix-signing.p12';path.write_bytes(base64.b64decode(os.environ['APPLE_CERTS_P12_B64'],validate=True));path.chmod(0o600)
paths=shlex.split(subprocess.check_output(['security','list-keychains','-d','user'],text=True))
(root/'infomatrix-keychains.json').write_text(json.dumps(paths))
PY
  security create-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN_PATH"
  security set-keychain-settings -lut 21600 "$KEYCHAIN_PATH"
  security unlock-keychain -p "$KEYCHAIN_PASSWORD" "$KEYCHAIN_PATH"
  security import "$RUNNER_TEMP/infomatrix-signing.p12" -k "$KEYCHAIN_PATH" -P "$APPLE_CERTS_PASSWORD" -T /usr/bin/codesign -T /usr/bin/security -T /usr/bin/xcodebuild
  security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$KEYCHAIN_PASSWORD" "$KEYCHAIN_PATH" >/dev/null
  python3 - <<'PY'
import json,os,subprocess
root=os.environ['RUNNER_TEMP'];paths=json.load(open(root+'/infomatrix-keychains.json'))
subprocess.run(['security','list-keychains','-d','user','-s',root+'/infomatrix-signing.keychain-db',*paths],check=True)
PY
fi
if [[ -n "${IOS_PROVISIONING_PROFILE_B64:-}" ]]; then
  python3 - <<'PY'
import base64,os,pathlib,plistlib,subprocess,uuid
root=pathlib.Path(os.environ['RUNNER_TEMP']);profile=root/'infomatrix.mobileprovision'
profile.write_bytes(base64.b64decode(os.environ['IOS_PROVISIONING_PROFILE_B64'],validate=True));profile.chmod(0o600)
data=plistlib.loads(subprocess.check_output(['security','cms','-D','-i',str(profile)]))
identifier=str(uuid.UUID(data['UUID'])).upper()
target=pathlib.Path.home()/'Library/MobileDevice/Provisioning Profiles'/f'{identifier}.mobileprovision'
target.parent.mkdir(parents=True,exist_ok=True);target.write_bytes(profile.read_bytes())
with open(os.environ['GITHUB_ENV'],'a') as env:env.write(f'INFOMATRIX_CI_PROFILE_PATH={target}\n')
PY
fi
