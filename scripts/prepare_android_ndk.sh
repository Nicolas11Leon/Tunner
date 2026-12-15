#!/usr/bin/env bash
set -euo pipefail

# This preparation runs on the Linux Android CI runner.
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
version="$(awk -F= '$1 == "tunner.ndkVersion" {print $2}' "$root/android/gradle.properties")"
[[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Invalid NDK revision" >&2; exit 1; }
sdk="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
[[ "$sdk" == /* && "$sdk" != "/" ]] || { echo "Android SDK root is required" >&2; exit 1; }
manager="${SDKMANAGER:-$sdk/cmdline-tools/latest/bin/sdkmanager}"
[[ -x "$manager" ]] || { echo "sdkmanager not found: $manager" >&2; exit 1; }
ndk="$sdk/ndk/$version"

valid_ndk() {
  [[ -f "$ndk/source.properties" && -x "$ndk/toolchains/llvm/prebuilt/linux-x86_64/bin/clang" ]] &&
    awk -F= -v version="$version" '$1 ~ /^Pkg.Revision[[:space:]]*$/ {gsub(/[[:space:]]/, "", $2); if ($2 == version) found=1} END {exit !found}' "$ndk/source.properties"
}

for attempt in 1 2 3; do
  if valid_ndk; then
    echo "NDK $version is ready"
    exit 0
  fi
  # An interrupted SDK installation can leave this version partially extracted.
  if [[ -d "$ndk" ]]; then
    echo "Removing incomplete NDK $version"
    rm -rf -- "$ndk"
  fi
  echo "Installing NDK $version (attempt $attempt/3)"
  "$manager" --sdk_root="$sdk" "ndk;$version" || true
  if valid_ndk; then
    echo "NDK $version is ready"
    exit 0
  fi
  if (( attempt < 3 )); then sleep "${NDK_RETRY_DELAY:-10}"; fi
done
echo "Could not install a complete NDK $version" >&2
exit 1
