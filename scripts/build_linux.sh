#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-build-linux}"
CONFIGURATION="${CONFIGURATION:-Release}"
REQUIRE_LIBCLANG="${REQUIRE_LIBCLANG:-ON}"
GENERATOR="${GENERATOR:-}"

usage() {
  cat <<'EOF'
Usage: bash scripts/build_linux.sh [options]

Options:
  -b, --build-dir DIR       Build directory (default: build-linux)
  -c, --config NAME         CMake build type (default: Release)
  -g, --generator NAME      CMake generator. Defaults to Ninja when available.
      --llvm-dir DIR        LLVM CMake package directory or LLVM prefix.
      --unit-only           Allow configuring without libclang. CLI target is skipped.
  -h, --help                Show this help.

Environment:
  BUILD_DIR                 Same as --build-dir.
  CONFIGURATION             Same as --config.
  GENERATOR                 Same as --generator.
  LLVM_DIR                  Passed to CMake when set.
  EXTRA_CMAKE_ARGS          Extra arguments appended to the configure command.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -b|--build-dir)
      BUILD_DIR="$2"
      shift 2
      ;;
    -c|--config)
      CONFIGURATION="$2"
      shift 2
      ;;
    -g|--generator)
      GENERATOR="$2"
      shift 2
      ;;
    --llvm-dir)
      LLVM_DIR="$2"
      shift 2
      ;;
    --unit-only)
      REQUIRE_LIBCLANG="OFF"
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

if [[ -z "$GENERATOR" ]] && command -v ninja >/dev/null 2>&1; then
  GENERATOR="Ninja"
fi

cmake_args=(
  -S "$ROOT"
  -B "$BUILD_DIR"
  -DCMAKE_BUILD_TYPE="$CONFIGURATION"
  -DPREDICATE_EXPAND_REQUIRE_LIBCLANG="$REQUIRE_LIBCLANG"
)

if [[ -n "$GENERATOR" ]]; then
  cmake_args+=(-G "$GENERATOR")
fi

if [[ -n "${LLVM_DIR:-}" ]]; then
  cmake_args+=(-DLLVM_DIR="$LLVM_DIR")
fi

if [[ -n "${EXTRA_CMAKE_ARGS:-}" ]]; then
  # shellcheck disable=SC2206
  extra_args=(${EXTRA_CMAKE_ARGS})
  cmake_args+=("${extra_args[@]}")
fi

cmake "${cmake_args[@]}"
cmake --build "$BUILD_DIR" --parallel

exe=""
for candidate in \
  "$BUILD_DIR/predicate-expand" \
  "$BUILD_DIR/$CONFIGURATION/predicate-expand" \
  "$BUILD_DIR/predicate-expand.exe" \
  "$BUILD_DIR/$CONFIGURATION/predicate-expand.exe"; do
  if [[ -x "$candidate" ]]; then
    exe="$candidate"
    break
  fi
done

if [[ "$REQUIRE_LIBCLANG" == "ON" && -z "$exe" ]]; then
  echo "Build completed but predicate-expand was not produced. Check libclang detection." >&2
  exit 1
fi

if [[ -n "$exe" ]]; then
  echo "Built CLI: $exe"
else
  echo "Built unit-only targets in $BUILD_DIR"
fi
