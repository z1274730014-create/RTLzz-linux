#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-build-linux}"

cd "$ROOT"
rm -rf "$BUILD_DIR"

bash "$ROOT/scripts/test_linux.sh" --build-dir "$BUILD_DIR"

echo "Strict Linux CLI CI passed."
