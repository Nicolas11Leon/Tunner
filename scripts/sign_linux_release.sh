#!/usr/bin/env bash
set -euo pipefail

dir="$(realpath "${1:?Release assets directory required}")"
: "${TUNNER_GPG_PRIVATE_KEY:?GPG private key required}"
: "${TUNNER_GPG_FINGERPRINT:?GPG fingerprint required}"
fingerprint="$(printf '%s' "$TUNNER_GPG_FINGERPRINT" | tr -d ':[:space:]' | tr '[:lower:]' '[:upper:]')"
[[ "$fingerprint" =~ ^([0-9A-F]{40}|[0-9A-F]{64})$ ]] || { echo "Invalid GPG fingerprint" >&2; exit 1; }
[[ -s "$dir/Tunner-linux-x64.deb" && -s "$dir/Tunner-linux-x64.AppImage" ]] || {
  echo "Required Linux packages missing" >&2; exit 1;
}
export GNUPGHOME
GNUPGHOME="$(mktemp -d)"
chmod 700 "$GNUPGHOME"
cleanup() {
  gpgconf --kill gpg-agent 2>/dev/null || true
  rm -rf -- "$GNUPGHOME"
}
trap cleanup EXIT
printf '%s\n' "$TUNNER_GPG_PRIVATE_KEY" | gpg --batch --import
gpg --batch --list-secret-keys "$fingerprint" > /dev/null
gpg --batch --armor --export "$fingerprint" > "$dir/Tunner-release-signing-key.asc"
shopt -s nullglob
for artifact in "$dir"/*.deb "$dir"/*.AppImage; do
  gpg --batch --yes --pinentry-mode loopback --passphrase-fd 3 \
    --local-user "$fingerprint" --armor --detach-sign "$artifact" 3<<<"${TUNNER_GPG_PASSPHRASE:-}"
  gpg --batch --verify "$artifact.asc" "$artifact"
done
