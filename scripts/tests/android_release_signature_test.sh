#!/usr/bin/env bash
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
export PATH="$tmp:$PATH"
export APKSIGNER="$tmp/apksigner"
export TUNNER_ANDROID_CERT_SHA256
TUNNER_ANDROID_CERT_SHA256=$(printf 'a%.0s' {1..64})
export TEST_DIGEST="$TUNNER_ANDROID_CERT_SHA256"
printf fixture > "$tmp/app.apk"
printf fixture > "$tmp/app.aab"
cat > "$tmp/apksigner" <<'EOF'
#!/usr/bin/env bash
printf '%s certificate SHA-256 digest: %s\n' "$SIGNER_FORMAT" "$TEST_DIGEST"
EOF
cat > "$tmp/keytool" <<'EOF'
#!/usr/bin/env bash
printf ' SHA256: %s\n' "$TEST_DIGEST"
EOF
cat > "$tmp/jarsigner" <<'EOF'
#!/usr/bin/env bash
echo 'jar verified.'
EOF
chmod +x "$tmp/apksigner" "$tmp/keytool" "$tmp/jarsigner"
for SIGNER_FORMAT in 'Signer #1' 'V2 Signer:'; do
  export SIGNER_FORMAT
  bash scripts/verify_android_release.sh "$tmp/app.apk" "$tmp/app.aab"
done
export TEST_DIGEST=$(printf 'b%.0s' {1..64})
if bash scripts/verify_android_release.sh "$tmp/app.apk" "$tmp/app.aab"; then
  echo "Mismatched certificates must fail" >&2
  exit 1
fi
