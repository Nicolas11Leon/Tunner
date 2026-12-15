#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp="$(mktemp -d)"
export GNUPGHOME="$tmp/keyring"
mkdir -m 700 "$GNUPGHOME" "$tmp/assets"
cleanup() {
  gpgconf --kill gpg-agent 2>/dev/null || true
  rm -rf -- "$tmp"
}
trap cleanup EXIT
gpg --batch --pinentry-mode loopback --passphrase '' \
  --quick-generate-key 'Tunner CI fixture <ci@example.invalid>' ed25519 sign 0 2>/dev/null
export TUNNER_GPG_FINGERPRINT
TUNNER_GPG_FINGERPRINT="$(gpg --batch --with-colons --list-secret-keys | awk -F: '$1=="fpr" {print $10; exit}')"
export TUNNER_GPG_PRIVATE_KEY
TUNNER_GPG_PRIVATE_KEY="$(gpg --batch --armor --export-secret-keys "$TUNNER_GPG_FINGERPRINT")"
printf 'deb fixture' > "$tmp/assets/Tunner-linux-x64.deb"
printf 'appimage fixture' > "$tmp/assets/Tunner-linux-x64.AppImage"
bash "$root/scripts/sign_linux_release.sh" "$tmp/assets"
gpg --batch --verify "$tmp/assets/Tunner-linux-x64.deb.asc" "$tmp/assets/Tunner-linux-x64.deb" 2>/dev/null
printf 'modified' >> "$tmp/assets/Tunner-linux-x64.deb"
if gpg --batch --verify "$tmp/assets/Tunner-linux-x64.deb.asc" "$tmp/assets/Tunner-linux-x64.deb" 2>/dev/null; then
  echo "Tampering was not detected" >&2; exit 1
fi
if TUNNER_GPG_FINGERPRINT=invalid bash "$root/scripts/sign_linux_release.sh" "$tmp/assets"; then
  echo "Invalid fingerprint accepted" >&2; exit 1
fi
