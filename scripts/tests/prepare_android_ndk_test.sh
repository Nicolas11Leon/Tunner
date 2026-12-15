#!/usr/bin/env bash
set -euo pipefail
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT
export ANDROID_SDK_ROOT="$tmp/sdk" SDKMANAGER="$tmp/sdkmanager" NDK_RETRY_DELAY=0
export MOCK_COUNT="$tmp/count" MOCK_MODE=repair
version="$(awk -F= '$1 == "tunner.ndkVersion" {print $2}' "$root/android/gradle.properties")"
export MOCK_VERSION="$version"
cat > "$SDKMANAGER" <<'MOCK'
#!/usr/bin/env bash
set -euo pipefail
count=0
if [[ -f "$MOCK_COUNT" ]]; then read -r count < "$MOCK_COUNT"; fi
count=$((count + 1))
echo "$count" > "$MOCK_COUNT"
dir="$ANDROID_SDK_ROOT/ndk/$MOCK_VERSION"
mkdir -p "$dir"
if [[ "$MOCK_MODE" == fail || "$count" == 1 ]]; then exit 1; fi
echo "Pkg.Revision = $MOCK_VERSION" > "$dir/source.properties"
mkdir -p "$dir/toolchains/llvm/prebuilt/linux-x86_64/bin"
touch "$dir/toolchains/llvm/prebuilt/linux-x86_64/bin/clang"
chmod +x "$dir/toolchains/llvm/prebuilt/linux-x86_64/bin/clang"
MOCK
chmod +x "$SDKMANAGER"
mkdir -p "$ANDROID_SDK_ROOT/ndk/$version"
bash "$root/scripts/prepare_android_ndk.sh"
[[ "$(cat "$MOCK_COUNT")" == 2 ]]
bash "$root/scripts/prepare_android_ndk.sh"
[[ "$(cat "$MOCK_COUNT")" == 2 ]]
rm -rf -- "$ANDROID_SDK_ROOT/ndk/$version"
export MOCK_MODE=fail
if bash "$root/scripts/prepare_android_ndk.sh"; then
  echo "Expected installation to fail" >&2
  exit 1
fi
[[ "$(cat "$MOCK_COUNT")" == 5 ]]
