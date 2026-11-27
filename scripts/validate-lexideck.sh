#!/bin/bash
#
# validate-lexideck.sh
# Lexi
#
# Validates a `.lexideck` file (a ZIP archive containing `manifest.json`) against the
# export spec version declared inside the manifest itself, and reports the result and
# the spec version it was checked against. Also validates a `.lexicards` file (the same
# container, a manifest with `cards` and a `cardSpecVersion`) against the card spec.
#
# Requires only `jq` plus tools that ship with macOS (bash, unzip).
#
# Usage:       scripts/validate-lexideck.sh <file.lexideck>
# Exit codes:  0 valid, 1 not valid, 2 usage or environment error

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
JQ_DIR="$HERE/lexideck-validator"

# ── Output helpers ───────────────────────────────────────────────────────────
finish_invalid() {
  local reason
  for reason in "$@"; do echo "  [error] $reason"; done
  echo
  echo "RESULT: NOT VALID"
  exit 1
}

usage() {
  echo "Usage: $(basename "$0") <file.lexideck>" >&2
  exit 2
}

# ── Main ─────────────────────────────────────────────────────────────────────
FILE=""
while [ $# -gt 0 ]; do
  case "$1" in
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

# 1. Container: a readable ZIP with manifest.json at its root. The manifest's size is checked
#    before anything is unpacked, as the importer does (`DeckImportLimits.maxManifestBytes`).
SIZES=$(unzip -l "$FILE" 2>/dev/null | sed -nE $'s/^ *([0-9]+) +[0-9-]+ +[0-9:]+ +(.*)$/\\1\t\\2/p' |
  jq -R -s -c '[split("\n")[] | select(length > 0) | split("\t") | {key: .[1], value: (.[0] | tonumber)}] | from_entries')
if [ "$(jq -r '.["manifest.json"] // 0' <<<"$SIZES")" -gt 268435456 ]; then
  echo "Spec version: unknown"
  finish_invalid "manifest.json is over 256 MB; the importer refuses the file"
fi
if ! unzip -tqq "$FILE" >"$WORK/unzip.out" 2>&1; then
  echo "Spec version: unknown"
  finish_invalid "not a readable ZIP archive (a .lexideck must be a ZIP containing manifest.json)"
fi
ENTRY_LIST=$(unzip -Z1 "$FILE" 2>/dev/null)
if ! printf '%s\n' "$ENTRY_LIST" | grep -qx 'manifest.json'; then
  echo "Spec version: unknown"
  finish_invalid "archive has no manifest.json at its root"
fi
ENTRIES=$(printf '%s\n' "$ENTRY_LIST" | jq -R -s -c 'split("\n") | map(select(length > 0))')
unzip -p "$FILE" manifest.json >"$MANIFEST" 2>/dev/null

# 2. Manifest must be JSON and declare an integer version: `cardSpecVersion` for a cards-only file
#    (it has `cards`), `specVersion` for a deck file.
if ! jq -e . "$MANIFEST" >/dev/null 2>"$WORK/jq.err"; then
  echo "Spec version: unknown"
  finish_invalid "manifest.json is not valid JSON: $(head -n 1 "$WORK/jq.err")"
fi
if jq -e 'type == "object" and has("cards")' "$MANIFEST" >/dev/null 2>&1; then
  KIND=cards KEY=cardSpecVersion PREFIX=cards-v
else
  KIND=deck KEY=specVersion PREFIX=spec-v
fi
if ! jq -e --arg k "$KEY" 'type == "object" and (.[$k] | type == "number" and . == floor)' "$MANIFEST" >/dev/null 2>&1; then
  echo "Spec version: unknown"
  finish_invalid "manifest.json has no integer top-level \"$KEY\""
fi
SPEC_VERSION=$(jq -r --arg k "$KEY" '.[$k] | floor | tostring' "$MANIFEST")
echo "Spec version: $SPEC_VERSION"
SUPPORTED_SPEC_VERSIONS=$(cd "$JQ_DIR" && ls ${PREFIX}*.jq | sed "s/^$PREFIX//; s/\.jq\$//" | sort -n | tr '\n' ' ')

# 3. Validate against the rules for exactly that spec version.
FINDINGS="$WORK/findings.jsonl"
SPEC_FILE="$JQ_DIR/$PREFIX$SPEC_VERSION.jq"
ENTRY="v$SPEC_VERSION"
[ "$KIND" = cards ] && ENTRY="cards_v$SPEC_VERSION"
if [[ ! "$SPEC_VERSION" =~ ^[0-9]+$ || ! -f "$SPEC_FILE" ]]; then
  finish_invalid "this script has no validator for spec version $SPEC_VERSION (supported: ${SUPPORTED_SPEC_VERSIONS% }); if the app has added it, update the script"
fi
jq -c --argjson entries "$ENTRIES" --argjson sizes "$SIZES" "$(cat "$JQ_DIR/common.jq" "$SPEC_FILE")
$ENTRY, limits" "$MANIFEST" >"$FINDINGS" 2>"$WORK/validator.err"
STATUS=$?
if [ $STATUS -ne 0 ]; then
  echo "error: internal validator failure for spec version $SPEC_VERSION:" >&2
  cat "$WORK/validator.err" >&2
  exit 2
fi

ERRORS=$(jq -s '[.[] | select(.level == "error")] | length' "$FINDINGS")
WARNINGS=$(jq -s '[.[] | select(.level == "warning")] | length' "$FINDINGS")

if [ "$KIND" = cards ]; then
  echo "Contents: $(jq -r '"\([.cards | arrays | .[] | objects] | length) card(s) to add"' "$MANIFEST")"
else
  echo "Contents: $(jq -r '
    [.decks | arrays | .[] | objects] as $d
    | "\([$d[] | .cards | arrays | .[] | objects] | length) card(s), \([$d[] | .cards | arrays | .[] | objects | .reviewEvents | arrays | .[]] | length) review event(s)"
  ' "$MANIFEST")"
fi

TOTAL=$((ERRORS + WARNINGS))
if [ "$TOTAL" -gt 0 ]; then
  echo
  jq -r '"  [\(.level)] \(.msg)"' "$FINDINGS"
fi

echo
if [ "$ERRORS" -eq 0 ]; then
  echo "RESULT: VALID$([ "$WARNINGS" -gt 0 ] && echo " with $WARNINGS warning(s)")"
  exit 0
fi
echo "RESULT: NOT VALID: $ERRORS error(s), $WARNINGS warning(s)"
exit 1
