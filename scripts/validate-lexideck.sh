#!/bin/bash
#
# validate-lexideck.sh
# Lexi
#
# Validates a `.lexideck` file (a ZIP archive containing `manifest.json`) against the
# export spec version declared inside the manifest itself, and reports the result and
# the spec version it was checked against.
#
# Requires only `jq` plus tools that ship with macOS (bash, unzip).
#
# Usage:   scripts/validate-lexideck.sh [--all] <file.lexideck>
#            --all   print every finding instead of the first 50
# Exit:    0 valid, 1 not valid, 2 usage or environment error

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
JQ_DIR="$HERE/lexideck-validator"
SUPPORTED_SPEC_VERSIONS=$(cd "$JQ_DIR" && ls spec-v*.jq | sed 's/^spec-v//; s/\.jq$//' | sort -n | tr '\n' ' ')
MAX_PRINTED=50

# ── Output helpers ───────────────────────────────────────────────────────────
finish_invalid() {
  # $1 = spec version label, $2.. = reasons
  local spec="$1"; shift
  local reason
  for reason in "$@"; do echo "  [error] $reason"; done
  echo
  echo "RESULT: NOT VALID (spec version $spec)"
  exit 1
}

usage() {
  echo "Usage: $(basename "$0") [--all] <file.lexideck>" >&2
  exit 2
}

# ── Main ─────────────────────────────────────────────────────────────────────
FILE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --all) MAX_PRINTED=0 ;;
    -h|--help) usage ;;
    -*) echo "error: unknown option $1" >&2; usage ;;
    *) [ -n "$FILE" ] && usage; FILE="$1" ;;
  esac
  shift
done
[ -z "$FILE" ] && usage

command -v jq >/dev/null 2>&1 || { echo "error: jq is required but was not found" >&2; exit 2; }
command -v unzip >/dev/null 2>&1 || { echo "error: unzip is required but was not found" >&2; exit 2; }
[ -f "$FILE" ] && [ -r "$FILE" ] || { echo "error: cannot read file: $FILE" >&2; exit 2; }

WORK=$(mktemp -d "${TMPDIR:-/tmp}/lexideck.XXXXXX") || exit 2
trap 'rm -rf "$WORK"' EXIT
MANIFEST="$WORK/manifest.json"

echo "File: $FILE"

# 1. Container: a readable ZIP with manifest.json at its root.
if ! unzip -tqq "$FILE" >"$WORK/unzip.out" 2>&1; then
  echo "Spec version: unknown"
  finish_invalid unknown "not a readable ZIP archive (a .lexideck must be a ZIP containing manifest.json)"
fi
ENTRY_LIST=$(unzip -Z1 "$FILE" 2>/dev/null)
if ! printf '%s\n' "$ENTRY_LIST" | grep -qx 'manifest.json'; then
  echo "Spec version: unknown"
  finish_invalid unknown "archive has no manifest.json at its root"
fi
ENTRIES=$(printf '%s\n' "$ENTRY_LIST" | jq -R -s -c 'split("\n") | map(select(length > 0))')
unzip -p "$FILE" manifest.json >"$MANIFEST" 2>/dev/null

# 2. Manifest must be JSON and declare an integer specVersion.
if ! jq -e . "$MANIFEST" >/dev/null 2>"$WORK/jq.err"; then
  echo "Spec version: unknown"
  finish_invalid unknown "manifest.json is not valid JSON: $(head -n 1 "$WORK/jq.err")"
fi
if ! jq -e 'type == "object" and (.specVersion | type == "number" and . == floor)' "$MANIFEST" >/dev/null 2>&1; then
  echo "Spec version: unknown"
  finish_invalid unknown "manifest.json has no integer top-level \"specVersion\""
fi
SPEC_VERSION=$(jq -r '.specVersion | floor | tostring' "$MANIFEST")
echo "Spec version: $SPEC_VERSION"

# 3. Validate against the rules for exactly that spec version.
FINDINGS="$WORK/findings.jsonl"
SPEC_FILE="$JQ_DIR/spec-v$SPEC_VERSION.jq"
if [[ ! "$SPEC_VERSION" =~ ^[0-9]+$ || ! -f "$SPEC_FILE" ]]; then
  finish_invalid "$SPEC_VERSION" "this script has no validator for spec version $SPEC_VERSION (supported: ${SUPPORTED_SPEC_VERSIONS% }); if the app has added it, update the script"
fi
jq -c --argjson entries "$ENTRIES" "$(cat "$JQ_DIR/common.jq" "$SPEC_FILE")
v$SPEC_VERSION" "$MANIFEST" >"$FINDINGS" 2>"$WORK/validator.err"
STATUS=$?
if [ $STATUS -ne 0 ]; then
  echo "error: internal validator failure for spec version $SPEC_VERSION:" >&2
  cat "$WORK/validator.err" >&2
  exit 2
fi

ERRORS=$(jq -s '[.[] | select(.level == "error")] | length' "$FINDINGS")
WARNINGS=$(jq -s '[.[] | select(.level == "warning")] | length' "$FINDINGS")

echo "Contents: $(jq -r '
  [.decks | arrays | .[] | objects] as $d
  | "\($d | length) deck(s), \([$d[] | .cards | arrays | .[] | objects] | length) card(s), \([$d[] | .cards | arrays | .[] | objects | .reviewEvents | arrays | .[]] | length) review event(s)"
' "$MANIFEST")"

TOTAL=$((ERRORS + WARNINGS))
if [ "$TOTAL" -gt 0 ]; then
  echo
  if [ "$MAX_PRINTED" -gt 0 ]; then
    jq -r '"  [\(.level)] \(.msg)"' "$FINDINGS" | head -n "$MAX_PRINTED"
    [ "$TOTAL" -gt "$MAX_PRINTED" ] && echo "  ... and $((TOTAL - MAX_PRINTED)) more (use --all to see everything)"
  else
    jq -r '"  [\(.level)] \(.msg)"' "$FINDINGS"
  fi
fi

echo
if [ "$ERRORS" -eq 0 ]; then
  echo "RESULT: VALID (spec version $SPEC_VERSION)$([ "$WARNINGS" -gt 0 ] && echo " with $WARNINGS warning(s)")"
  exit 0
fi
echo "RESULT: NOT VALID (spec version $SPEC_VERSION): $ERRORS error(s), $WARNINGS warning(s)"
exit 1
