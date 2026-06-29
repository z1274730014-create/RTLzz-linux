#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-build-linux}"
TOP="hls_main"
FORMAT="text"
OUTPUT=""
UNROLL_LIMIT="4096"
USE_DEFAULT_CLANG_ARGS=1
CLANG_ARGS=()
SOURCE=""

usage() {
  cat <<'EOF'
Usage: bash scripts/run_case.sh SOURCE [options]

Options:
  --top NAME                Top function name (default: hls_main)
  --format NAME             text, json, stable_json, or smt (default: text)
  -o, --output FILE         Output file. Prints to stdout when omitted.
  --build-dir DIR           Build directory (default: build-linux)
  --unroll-limit N          Maximum static unroll count (default: 4096)
  --clang-arg ARG           Extra clang argument. Can be repeated.
  --no-default-clang-args   Do not add -std=c++20 and bundled VUL include dir.
  -h, --help                Show this help.

Default clang args:
  -std=c++20
  -I<repo>/third_party/vulsim/vullib
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --top)
      TOP="$2"
      shift 2
      ;;
    --format)
      FORMAT="$2"
      shift 2
      ;;
    -o|--output)
      OUTPUT="$2"
      shift 2
      ;;
    --build-dir)
      BUILD_DIR="$2"
      shift 2
      ;;
    --unroll-limit)
      UNROLL_LIMIT="$2"
      shift 2
      ;;
    --clang-arg)
      CLANG_ARGS+=("$2")
      shift 2
      ;;
    --no-default-clang-args)
      USE_DEFAULT_CLANG_ARGS=0
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    -*)
      echo "Unknown argument: $1" >&2
      usage >&2
      exit 2
      ;;
    *)
      if [[ -n "$SOURCE" ]]; then
        echo "Only one source file can be provided." >&2
        exit 2
      fi
      SOURCE="$1"
      shift
      ;;
  esac
done

if [[ -z "$SOURCE" ]]; then
  echo "Missing SOURCE." >&2
  usage >&2
  exit 2
fi

if [[ "$BUILD_DIR" != /* ]]; then
  BUILD_DIR="$ROOT/$BUILD_DIR"
fi

if [[ "$SOURCE" != /* && ! -e "$SOURCE" && -e "$ROOT/$SOURCE" ]]; then
  SOURCE="$ROOT/$SOURCE"
fi

exe=""
for candidate in \
  "$BUILD_DIR/predicate-expand" \
  "$BUILD_DIR/Release/predicate-expand" \
  "$BUILD_DIR/predicate-expand.exe" \
  "$BUILD_DIR/Release/predicate-expand.exe"; do
  if [[ -x "$candidate" ]]; then
    exe="$candidate"
    break
  fi
done

if [[ -z "$exe" ]]; then
  echo "predicate-expand was not found under $BUILD_DIR. Run bash scripts/build_linux.sh first." >&2
  exit 1
fi

cmd=("$exe" "$SOURCE" --top "$TOP" --format "$FORMAT" --unroll-limit "$UNROLL_LIMIT")

if [[ "$USE_DEFAULT_CLANG_ARGS" -eq 1 ]]; then
  cmd+=(--clang-arg "-std=c++20")
  cmd+=(--clang-arg "-I$ROOT/third_party/vulsim/vullib")
fi

for arg in "${CLANG_ARGS[@]}"; do
  cmd+=(--clang-arg "$arg")
done

if [[ -n "$OUTPUT" ]]; then
  mkdir -p "$(dirname "$OUTPUT")"
  cmd+=(-o "$OUTPUT")
fi

"${cmd[@]}"
