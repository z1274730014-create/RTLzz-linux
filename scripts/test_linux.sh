#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-build-linux}"
OUT_DIR_INPUT="${OUT_DIR:-}"
SKIP_BUILD=0
RUN_SMT=1

usage() {
  cat <<'EOF'
Usage: bash scripts/test_linux.sh [options]

Options:
  --build-dir DIR           Build directory (default: build-linux)
  --skip-build              Reuse an existing build directory.
  --no-smt                  Skip SMT smoke generation.
  -h, --help                Show this help.

This script runs:
  1. Linux CLI build
  2. unsafe lowering check
  3. ctest unit/e2e tests
  4. CLI smoke runs for text/json/stable_json/smt
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --build-dir)
      BUILD_DIR="$2"
      shift 2
      ;;
    --skip-build)
      SKIP_BUILD=1
      shift
      ;;
    --no-smt)
      RUN_SMT=0
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ "$BUILD_DIR" != /* ]]; then
  BUILD_DIR="$ROOT/$BUILD_DIR"
fi

if [[ -z "$OUT_DIR_INPUT" ]]; then
  OUT_DIR="$BUILD_DIR/smoke"
elif [[ "$OUT_DIR_INPUT" != /* ]]; then
  OUT_DIR="$ROOT/$OUT_DIR_INPUT"
else
  OUT_DIR="$OUT_DIR_INPUT"
fi

cd "$ROOT"

if [[ "$SKIP_BUILD" -eq 0 ]]; then
  bash "$ROOT/scripts/build_linux.sh" --build-dir "$BUILD_DIR"
fi

bash "$ROOT/scripts/check_no_unsafe_lowering.sh"
ctest --test-dir "$BUILD_DIR" --output-on-failure

mkdir -p "$OUT_DIR"
fixture="$ROOT/tests/fixtures/int_uint_corner.logic.cpp"

bash "$ROOT/scripts/run_case.sh" "$fixture" --build-dir "$BUILD_DIR" --format text -o "$OUT_DIR/int_uint_corner.txt"
bash "$ROOT/scripts/run_case.sh" "$fixture" --build-dir "$BUILD_DIR" --format json -o "$OUT_DIR/int_uint_corner.json"
bash "$ROOT/scripts/run_case.sh" "$fixture" --build-dir "$BUILD_DIR" --format stable_json -o "$OUT_DIR/int_uint_corner.stable_json"

if [[ "$RUN_SMT" -eq 1 ]]; then
  bash "$ROOT/scripts/run_case.sh" "$fixture" --build-dir "$BUILD_DIR" --format smt -o "$OUT_DIR/int_uint_corner.smt2"
fi

if command -v python3 >/dev/null 2>&1; then
  python3 - "$OUT_DIR/int_uint_corner.json" "$OUT_DIR/int_uint_corner.stable_json" <<'PY'
import json
import sys
for path in sys.argv[1:]:
    with open(path, "r", encoding="utf-8") as handle:
        data = json.load(handle)
    assert data["schema_version"] == "gpef-predicate-json-v1"
    assert "output_expressions" in data
PY
fi

echo "Linux CLI tests passed."
