#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ -n "${PYTHON:-}" ]]; then
  PY="$PYTHON"
elif command -v python3 >/dev/null 2>&1; then
  PY="python3"
elif command -v python >/dev/null 2>&1; then
  PY="python"
else
  echo "Python 3 is required for unsafe lowering checks." >&2
  exit 1
fi

"$PY" - "$ROOT" "$@" <<'PY'
from __future__ import annotations

import re
import sys
from pathlib import Path

root = Path(sys.argv[1])
files = sys.argv[2:] or [
    "src/ast/ASTBuilder.cpp",
    "src/ast/ASTBuilderDriver.cpp",
    "src/transform/Normalize.cpp",
    "src/normalize/NormalizeDriver.cpp",
]

patterns = [
    "parseSimpleVarAssignment",
    "lhsTextBeforeAssign",
    "parseTextArrayAccess",
    "parseBitSelectCall",
    "assignmentLhsIdentifierFromTokens",
    "leadingIdentifierFromTokens",
    "arrayAccessFromBracketTokens",
    "cursorText",
    "cursorSourceSlice",
    "tokenExpr",
    "parseOpaqueArrayVar",
    "parseOpaqueHwMethodVar",
    "make_literal(text",
    "literal_value = text",
    'text.find(".setnext"',
    'text.find(".cat"',
    'text.find(".repeat"',
    'text.find(".range_at"',
    'text.find(".bit_at"',
]

allowed_reasons = [
    "UNSAFE_TEXT_FALLBACK_ALLOW: disabled helper only, guarded by allowUnsafeTextFallback=false",
    "UNSAFE_TEXT_FALLBACK_ALLOW: static lookup-table initializer extraction",
    "UNSAFE_TEXT_FALLBACK_ALLOW: declaration initializer presence check",
    "UNSAFE_TEXT_FALLBACK_ALLOW: C array parameter dimension recovery",
    "UNSAFE_TEXT_FALLBACK_ALLOW: diagnostics only, not lowering",
    "UNSAFE_TEXT_FALLBACK_ALLOW: disabled by allowUnsafeTextFallback",
    "UNSAFE_TEXT_FALLBACK_ALLOW: disabled lambda text fallback",
    "UNSAFE_TEXT_FALLBACK_ALLOW: libclang hidden operator receiver recovery, not source lowering",
    "UNSAFE_TEXT_FALLBACK_ALLOW: libclang operator[] bracket recovery, not source lowering",
]

guarded_call_helpers = [
    "parseSimpleVarAssignment",
    "lhsTextBeforeAssign",
    "parseTextArrayAccess",
    "parseBitSelectCall",
    "assignmentLhsIdentifierFromTokens",
    "tokenExpr",
    "parseOpaqueArrayVar",
    "parseOpaqueHwMethodVar",
]

token_recovery_helpers = {
    "leadingIdentifierFromTokens": "UNSAFE_TEXT_FALLBACK_ALLOW: libclang hidden operator receiver recovery, not source lowering",
    "arrayAccessFromBracketTokens": "UNSAFE_TEXT_FALLBACK_ALLOW: libclang operator[] bracket recovery, not source lowering",
}

unguarded_allowed_reasons = [
    "UNSAFE_TEXT_FALLBACK_ALLOW: static lookup-table initializer extraction",
    "UNSAFE_TEXT_FALLBACK_ALLOW: declaration initializer presence check",
    "UNSAFE_TEXT_FALLBACK_ALLOW: C array parameter dimension recovery",
    "UNSAFE_TEXT_FALLBACK_ALLOW: diagnostics only, not lowering",
    "UNSAFE_TEXT_FALLBACK_ALLOW: libclang hidden operator receiver recovery, not source lowering",
    "UNSAFE_TEXT_FALLBACK_ALLOW: libclang operator[] bracket recovery, not source lowering",
]


def fail(message: str) -> None:
    raise SystemExit(message)


def is_helper_definition(line: str, name: str) -> bool:
    escaped = re.escape(name)
    return re.match(rf"^\s*(static\s+)?[A-Za-z_][A-Za-z0-9_:<>\s*&]+?\s+{escaped}\s*\(", line) is not None


def has_allowed_reason(line: str, reasons: list[str]) -> bool:
    return any(reason in line for reason in reasons)


def is_guarded_by_unsafe_flag(lines: list[str], index: int) -> bool:
    if "allowUnsafeTextFallback" in lines[index]:
        return True
    start = max(0, index - 3)
    return any("allowUnsafeTextFallback" in lines[j] for j in range(start, index))


for rel in files:
    path = root / rel
    if not path.exists():
        fail(f"Missing source file for unsafe lowering check: {rel}")
    lines = path.read_text(encoding="utf-8").splitlines()
    for i, line in enumerate(lines):
        line_no = i + 1
        if "UNSAFE_TEXT_FALLBACK_ALLOW_BEGIN" in line or "UNSAFE_TEXT_FALLBACK_ALLOW_END" in line:
            fail(f"Broad unsafe fallback allow blocks are forbidden in {rel} at line {line_no}. Use a narrow line-level allow comment.")

        is_allowed = has_allowed_reason(line, allowed_reasons)
        if "UNSAFE_TEXT_FALLBACK_ALLOW" in line and not is_allowed:
            fail(f"Unknown unsafe fallback allow reason in {rel} at line {line_no}.")

        for helper in guarded_call_helpers:
            if f"{helper}(" not in line:
                continue
            if is_helper_definition(line, helper):
                continue
            guarded = is_guarded_by_unsafe_flag(lines, i)
            explicit_allowed = has_allowed_reason(line, unguarded_allowed_reasons)
            if not guarded and not explicit_allowed:
                fail(f"Unsafe helper call '{helper}' in {rel} at line {line_no} is not guarded by allowUnsafeTextFallback.")
            if not guarded and "UNSAFE_TEXT_FALLBACK_ALLOW" in line and not explicit_allowed:
                fail(f"Unsafe helper call '{helper}' in {rel} at line {line_no} has an allow comment but no allowUnsafeTextFallback guard.")

        for helper, reason in token_recovery_helpers.items():
            if f"{helper}(" not in line:
                continue
            if reason not in line:
                fail(f"Token recovery helper '{helper}' in {rel} at line {line_no} is outside its narrow libclang recovery allowlist.")
            if re.search(r"setnext|output|cat|repeat|reduce|range_at|bit_at|parseSimpleVarAssignment|lhsTextBeforeAssign", line):
                fail(f"Token recovery helper '{helper}' in {rel} at line {line_no} is used in a forbidden lowering context.")

        if is_allowed:
            continue
        for pattern in patterns:
            if pattern in line:
                fail(f"Unsafe text fallback '{pattern}' in {rel} at line {line_no}. Add a narrow AST path or mark an explicit allowlist line.")

print("Unsafe lowering check passed.")
PY
