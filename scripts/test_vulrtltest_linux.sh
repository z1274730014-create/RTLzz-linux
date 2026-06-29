#!/usr/bin/env bash
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BUILD_DIR="${BUILD_DIR:-build-linux}"
OUT_DIR="${OUT_DIR:-build-linux/vulrtltest}"
FORMAT="stable_json"
UNROLL_LIMIT="4096"
CORPUS=""

usage() {
  cat <<'EOF'
Usage: bash scripts/test_vulrtltest_linux.sh CORPUS [options]

Options:
  --build-dir DIR           Build directory (default: build-linux)
  --out-dir DIR             Result directory (default: build-linux/vulrtltest)
  --format NAME             text, json, stable_json, or smt (default: stable_json)
  --unroll-limit N          Maximum static unroll count (default: 4096)
  -h, --help                Show this help.

The corpus must contain the easy-fifo, easy-prodcon, medium-aes,
medium-cache, and hard-rv64core directories from vulrtltest.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --build-dir)
      BUILD_DIR="$2"
      shift 2
      ;;
    --out-dir)
      OUT_DIR="$2"
      shift 2
      ;;
    --format)
      FORMAT="$2"
      shift 2
      ;;
    --unroll-limit)
      UNROLL_LIMIT="$2"
      shift 2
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
      if [[ -n "$CORPUS" ]]; then
        echo "Only one corpus directory can be provided." >&2
        exit 2
      fi
      CORPUS="$1"
      shift
      ;;
  esac
done

if [[ -z "$CORPUS" || ! -d "$CORPUS" ]]; then
  echo "A valid vulrtltest corpus directory is required." >&2
  usage >&2
  exit 2
fi

case "$FORMAT" in
  text|json|stable_json|smt) ;;
  *)
    echo "Unsupported format: $FORMAT" >&2
    exit 2
    ;;
esac

CORPUS="$(cd "$CORPUS" && pwd)"
if [[ "$BUILD_DIR" != /* ]]; then
  BUILD_DIR="$ROOT/$BUILD_DIR"
fi
if [[ "$OUT_DIR" != /* ]]; then
  OUT_DIR="$ROOT/$OUT_DIR"
fi

cases=(
  "easy-fifo-fifo|easy-fifo/fifo.logic.cpp|LogicSubModule_FIFO_top_fifo"
  "easy-fifo-reader|easy-fifo/reader.logic.cpp|LogicSubModule_Reader_top_reader"
  "easy-prodcon-cons|easy-prodcon/cons.logic.cpp|LogicSubModule_Consumer_top_cons"
  "easy-prodcon-prod|easy-prodcon/prod.logic.cpp|LogicSubModule_Producer_top_prod"
  "medium-aes-top|medium-aes/top.logic.cpp|LogicSubModule_AES1_top"
  "medium-cache-top|medium-cache/top.logic.cpp|LogicSubModule_SimpleCache_top"
  "hard-rv64core-dec|hard-rv64core/dec.logic.cpp|LogicSubModule_Decoder_top_core_dec"
  "hard-rv64core-exu|hard-rv64core/exu.logic.cpp|LogicSubModule_ExecuteUnit_top_core_exu"
  "hard-rv64core-rf|hard-rv64core/rf.logic.cpp|LogicSubModule_RegisterFile_top_core_rf"
  "hard-rv64core-core|hard-rv64core/core.logic.cpp|LogicSubModule_Core_top_core"
)

mkdir -p "$OUT_DIR"
summary="$OUT_DIR/summary.tsv"
printf 'case\tstatus\tseconds\tbytes\tissue\n' > "$summary"

pass=0
fail=0
for item in "${cases[@]}"; do
  IFS='|' read -r name relative_path top <<< "$item"
  source_file="$CORPUS/$relative_path"
  extension="$FORMAT"
  [[ "$FORMAT" == "stable_json" || "$FORMAT" == "json" ]] && extension="json"
  [[ "$FORMAT" == "smt" ]] && extension="smt2"
  output_file="$OUT_DIR/$name.$extension"
  stderr_file="$OUT_DIR/$name.stderr"
  stdout_file="$OUT_DIR/$name.stdout"
  issue=""
  started=$SECONDS

  if [[ ! -f "$source_file" ]]; then
    issue="source file missing"
    rc=1
  else
    bash "$ROOT/scripts/run_case.sh" "$source_file" \
      --build-dir "$BUILD_DIR" \
      --top "$top" \
      --format "$FORMAT" \
      --unroll-limit "$UNROLL_LIMIT" \
      --clang-arg "-include" \
      --clang-arg "uint.hpp" \
      -o "$output_file" >"$stdout_file" 2>"$stderr_file"
    rc=$?
    if [[ $rc -ne 0 ]]; then
      issue="exit code $rc"
    elif [[ ! -s "$output_file" ]]; then
      issue="output file missing or empty"
      rc=1
    elif [[ "$FORMAT" == "json" || "$FORMAT" == "stable_json" ]]; then
      python3 - "$output_file" <<'PY'
import json
import sys

with open(sys.argv[1], "r", encoding="utf-8") as handle:
    data = json.load(handle)
assert data["schema_version"] == "gpef-predicate-json-v1"
assert data["output_expressions"]
PY
      rc=$?
      if [[ $rc -ne 0 ]]; then
        issue="invalid predicate JSON"
      fi
    elif [[ "$FORMAT" == "smt" ]] && ! grep -q '(check-sat)' "$output_file"; then
      issue="SMT output missing check-sat"
      rc=1
    fi
  fi

  elapsed=$((SECONDS - started))
  bytes=0
  [[ -f "$output_file" ]] && bytes="$(wc -c < "$output_file")"
  if [[ $rc -eq 0 ]]; then
    status="PASS"
    pass=$((pass + 1))
  else
    status="FAIL"
    fail=$((fail + 1))
  fi
  printf '%s\t%s\t%s\t%s\t%s\n' "$name" "$status" "$elapsed" "$bytes" "$issue" >> "$summary"
  echo "[$status] $name ${elapsed}s ${bytes}B $issue"
done

echo "SUMMARY pass=$pass fail=$fail total=${#cases[@]}"
echo "Results: $OUT_DIR"
[[ $fail -eq 0 ]]
