#!/usr/bin/env bash
set -euo pipefail

apk="${1:?APK required}"
aab="${2:?AAB required}"
expected="$(printf '%s' "${TUNNER_ANDROID_CERT_SHA256:?Expected certificate SHA256 required}" | tr -d ':[:space:]' | tr '[:lower:]' '[:upper:]')"
[[ "$expected" =~ ^[0-9A-F]{64}$ ]] || { echo "Invalid certificate fingerprint" >&2; exit 1; }
sdk="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
signer="${APKSIGNER:-}"
if [[ -z "$signer" ]]; then
  signer="$(find "$sdk/build-tools" -name apksigner -type f | sort -V | tail -1)"
fi
[[ -x "$signer" && -s "$apk" && -s "$aab" ]] || { echo "Missing signing tools or artifacts" >&2; exit 1; }
apk_cert="$("$signer" verify --print-certs "$apk" | sed -nE 's/^(Signer #[0-9]+ |V[0-9.]+ Signer: )certificate SHA-256 digest: //p' | tr -d ':[:space:]' | tr '[:lower:]' '[:upper:]')"
jarsigner -J-Duser.language=en -verify "$aab" | grep -q 'jar verified\.'
aab_cert="$(keytool -J-Duser.language=en -printcert -jarfile "$aab" | awk '/SHA256:/ {print $2; exit}' | tr -d ':[:space:]' | tr '[:lower:]' '[:upper:]')"
[[ "$apk_cert" == "$expected" && "$aab_cert" == "$expected" ]] || {
  echo "Android signing certificate does not match the configured fingerprint" >&2; exit 1;
}
echo "Android APK and AAB signatures verified"
