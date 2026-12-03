#!/usr/bin/env bash
set -euo pipefail

# Compiles bin/tunner_mcp_server.dart into a native AOT CLI bundle.
#
# Dart SDK 3.11.5 note:
#   `dart compile exe` fails in packages whose pubspec.lock includes build hooks
#   (e.g. transitive `objective_c` from Flutter plugins):
#     "'dart compile' does not support build hooks, use 'dart build' instead."
#   `dart build cli` is the supported AOT CLI command on Dart 3.11.5 and emits:
#     <output_dir>/bundle/bin/tunner_mcp_server
#   Because `dart build cli` does not yet accept `-D` flags in 3.11.5, this
#   script atomically stamps `McpBuildInfo.defaultBuildHash` before building and
#   restores the source file unconditionally on EXIT.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
OUTPUT_DIR="${1:-$ROOT_DIR/build/mcp_cli}"
BUILD_INFO_FILE="$ROOT_DIR/packages/tunner_mcp/lib/src/protocol/mcp_build_info.dart"

if [[ -n "${DART_BIN:-}" ]]; then
  DART_CMD="$DART_BIN"
elif command -v dart >/dev/null 2>&1; then
  DART_CMD="$(command -v dart)"
elif command -v flutter >/dev/null 2>&1; then
  DART_CMD="$(dirname "$(command -v flutter)")/dart"
elif [[ -x "/home/nicomania11/desarrollo/flutter/bin/dart" ]]; then
  DART_CMD="/home/nicomania11/desarrollo/flutter/bin/dart"
else
  echo "[ERROR][build_mcp_cli] Could not locate 'dart' executable." >&2
  exit 1
fi

RAW_HASH="${TUNNER_BUILD_HASH:-$(git -C "$ROOT_DIR" rev-parse --short HEAD 2>/dev/null || echo 'dev-local')}"
BUILD_HASH="$(printf '%s' "$RAW_HASH" | tr -cd '[:alnum:]._-')"
if [[ -z "$BUILD_HASH" ]]; then
  BUILD_HASH="dev-local"
fi

BACKUP_FILE="$(mktemp)"
cp "$BUILD_INFO_FILE" "$BACKUP_FILE"

cleanup() {
  if [[ -f "$BACKUP_FILE" ]]; then
    cp "$BACKUP_FILE" "$BUILD_INFO_FILE"
    rm -f "$BACKUP_FILE"
  fi
}
trap cleanup EXIT

TMP_STAMPED="$(mktemp)"
awk -v hash="$BUILD_HASH" '
  /static const String defaultBuildHash = / {
    print "  static const String defaultBuildHash = \x27" hash "\x27;"
    next
  }
  { print }
' "$BACKUP_FILE" > "$TMP_STAMPED"
mv "$TMP_STAMPED" "$BUILD_INFO_FILE"

mkdir -p "$OUTPUT_DIR"
echo "[tunner_mcp_cli] Building AOT binary with dart build cli (buildHash=$BUILD_HASH)..."
(
  cd "$ROOT_DIR"
  "$DART_CMD" build cli --target=bin/tunner_mcp_server.dart -o "$OUTPUT_DIR"
)

BINARY_PATH="$OUTPUT_DIR/bundle/bin/tunner_mcp_server"
if [[ ! -x "$BINARY_PATH" ]]; then
  echo "[ERROR][build_mcp_cli] Expected AOT binary not found at: $BINARY_PATH" >&2
  exit 1
fi

printf '%s\n' "$BUILD_HASH" > "$OUTPUT_DIR/BUILD_HASH"
echo "[tunner_mcp_cli] Build succeeded: $BINARY_PATH (buildHash=$BUILD_HASH)"
