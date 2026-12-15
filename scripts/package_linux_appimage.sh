#!/usr/bin/env bash
set -euo pipefail

bundle="$(realpath "${1:?Flutter Linux bundle required}")"
output="$(realpath -m "${2:?Output AppImage required}")"
[[ -x "$bundle/tunner" ]] || { echo "Missing Linux executable" >&2; exit 1; }
root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf -- "$tmp"' EXIT

tool="$tmp/appimagetool"
runtime="$tmp/runtime"
if [[ -n "${APPIMAGE_TOOL_FILE:-}" ]]; then
  cp "$APPIMAGE_TOOL_FILE" "$tool"
else
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --tlsv1.2 --retry 3 https://github.com/AppImage/appimagetool/releases/download/1.9.1/appimagetool-x86_64.AppImage -o "$tool"
fi
if [[ -n "${APPIMAGE_RUNTIME_FILE:-}" ]]; then
  cp "$APPIMAGE_RUNTIME_FILE" "$runtime"
else
  curl --fail --silent --show-error --location --proto '=https' --proto-redir '=https' --tlsv1.2 --retry 3 https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64 -o "$runtime"
fi
echo "ed4ce84f0d9caff66f50bcca6ff6f35aae54ce8135408b3fa33abfc3cb384eb0  $tool" | sha256sum -c -
echo "2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d  $runtime" | sha256sum -c -
chmod +x "$tool"
(cd "$tmp" && "$tool" --appimage-extract > /dev/null)

appdir="$tmp/Tunner.AppDir"
mkdir -p "$appdir/usr/lib/tunner" "$(dirname "$output")"
cp -a "$bundle/." "$appdir/usr/lib/tunner/"
cp "$root/android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png" "$appdir/tunner.png"
cat > "$appdir/tunner.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=Tunner
Comment=Offline music studio
Exec=tunner
Icon=tunner
Categories=AudioVideo;Audio;Music;
DESKTOP
cat > "$appdir/AppRun" <<'RUN'
#!/usr/bin/env bash
set -euo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$here/usr/lib/tunner/tunner" "$@"
RUN
chmod +x "$appdir/AppRun"
ARCH=x86_64 "$tmp/squashfs-root/AppRun" --no-appstream --runtime-file "$runtime" "$appdir" "$output"
[[ -s "$output" ]] || { echo "AppImage not created" >&2; exit 1; }
