#!/usr/bin/env bash
set -euo pipefail

# Wrapper for building MCP CLI using the official project build script.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
OUTPUT_DIR="${1:-$ROOT_DIR/build/mcp_cli}"

exec "$ROOT_DIR/scripts/build_mcp_cli.sh" "$OUTPUT_DIR"
