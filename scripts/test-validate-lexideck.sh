#!/bin/bash
# Regression tests for validate-lexideck.sh. Usage: scripts/test-validate-lexideck.sh
# Each `t` builds a .lexideck from a jq mutation of a known-good base and checks the
# validator's exit code and that its output contains an expected fragment.
V="$(cd "$(dirname "$0")" && pwd)/validate-lexideck.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT; pass=0; fail=0

mk() { # name [path...]: manifest on stdin (as $F, default manifest.json); extra entries as args
  local n=$1; shift; mkdir -p "$T/$n"; cat >"$T/$n/${F:-manifest.json}"
  for p in "$@"; do mkdir -p "$T/$n/$(dirname "$p")"; echo x >"$T/$n/$p"; done
  (cd "$T/$n" && zip -qr "../$n.lexideck" .)
}
expect() { # name exit fragment
  local out; out=$("$V" "$T/$1.lexideck" 2>&1); local code=$?
  if [ $code -eq "$2" ] && grep -qF -- "$3" <<<"$out"; then pass=$((pass+1))
  else fail=$((fail+1)); echo "FAIL $1: exit $code (want $2), want '$3'"; sed 's/^/    /' <<<"$out"; fi
}
t() { jq -c "$4" "$T/base.json" | mk "$1" "${@:5}"; expect "$1" "$2" "$3"; } # name exit fragment mutation [paths]

jq -n --arg t 2026-09-21T00:00:00Z '
  def c($n): {specVersion:1, id:"00000000-0000-0000-0000-00000000000\($n)", frontText:"f\($n)", backText:"b\($n)",
    slotValues:[{slotID:"target", value:"f\($n)"}], note:"", createdAt:$t, updatedAt:$t, assets:[], reviewEvents:[]};
  {specVersion:1, exportedAt:$t, includesProgress:false, decks:[{specVersion:1, id:"11111111-1111-1111-1111-111111111111",
    name:"T", emoji:"🇷🇺", labelSlots:[{id:"target", titleKey:"a", promptKey:"b"}], createdAt:$t, updatedAt:$t, cards:[c(1), c(2), c(3)]}]}
' >"$T/base.json"

SNAP='{phase:"review",learningStepIndex:0,isBuried:false,isSuspended:false,elapsedDays:1,scheduledDays:3,reps:2,lapses:0,stability:3.2}'
EV='{rating:"good",schedulerKind:"fsrs",reviewedAt:"2026-09-21T00:00:00Z",elapsedDays:1,durationSeconds:2.5,resultingState:'$SNAP'}'
C0='.decks[0].cards[0]'
ASSET='[{specVersion:1,id:"11111111-2222-3333-4444-555555555555",kind:"audio",fileName:"assets/x.m4a"}]'
UNSAFE_ASSET='[{specVersion:1,id:"11111111-2222-3333-4444-555555555555",kind:"audio",fileName:"../evil.m4a"}]'

t ok               0 "RESULT: VALID" .
t ok_progress      0 "RESULT: VALID" ".includesProgress=true | $C0.reviewEvents=[$EV]"
t asset_present    0 "RESULT: VALID" "$C0.assets=$ASSET" assets/x.m4a
t warnings_only    0 "with 2 warning(s)"              "$C0.frontText=\" \" | .decks[0].cards[1].slotValues[0].slotID=\"zzz\""
t v99              1 "Spec version: 99"                ".specVersion=99"
t fractional_date  1 "expected date"                  "$C0.createdAt=\"2026-09-21T00:00:00.123Z\""
t missing_note     1 'missing required field "note"'  "del($C0.note)"
t dup_id           1 "duplicate card id"              ".decks[0].cards[2].id=$C0.id"
t bad_event        1 "one of again|hard|good|easy"    ".includesProgress=true | $C0.reviewEvents=[$EV | .rating=\"meh\"]"
t bad_snapshot     1 "resultingState.reps: expected int" ".includesProgress=true | $C0.reviewEvents=[$EV | .resultingState.reps=\"2\"]"
t nested_mismatch  1 "does not match the document"    "$C0.specVersion=2"
t asset_missing    1 "not present in the archive"     "$C0.assets=$ASSET"
t asset_unsafe_path 1 "unsafe archive path"           "$C0.assets=$UNSAFE_ASSET"
t asset_dup_id     1 "duplicate asset id"             ".decks[0].cards[0].assets=$ASSET | .decks[0].cards[1].assets=$ASSET" assets/x.m4a
t no_decks         1 "at least one deck"              ".decks=[]"
t bad_uuid         1 "expected uuid"                  ".decks[0].id=\"nope\""
t no_specversion   1 "Spec version: unknown"           "del(.specVersion)"
t array_root       1 "Spec version: unknown"           "[]"
# Spec version 2: the same document with every specVersion bumped, plus `isGenerated` on assets.
jq '(.. | objects | select(has("specVersion")) | .specVersion) = 2' "$T/base.json" >"$T/base2.json"
t2() { jq -c "$4" "$T/base2.json" | mk "$1" "${@:5}"; expect "$1" "$2" "$3"; } # like `t`, on the v2 base
ASSET2='[{specVersion:2,id:"11111111-2222-3333-4444-555555555555",kind:"audio",fileName:"assets/x.m4a"}]'

t2 v2_ok                  0 "Spec version: 2"                 .
t2 v2_asset_human         0 "RESULT: VALID"                   "$C0.assets=$ASSET2 | $C0.assets[0].isGenerated=false" assets/x.m4a
t2 v2_asset_generated     0 "RESULT: VALID"                   "$C0.assets=$ASSET2 | $C0.assets[0].isGenerated=true" assets/x.m4a
t2 v2_asset_no_flag       0 "RESULT: VALID"                   "$C0.assets=$ASSET2" assets/x.m4a
t2 v2_flag_not_bool       1 "isGenerated: expected bool"      "$C0.assets=$ASSET2 | $C0.assets[0].isGenerated=\"yes\"" assets/x.m4a
t2 v2_deck_voice_language 0 "RESULT: VALID"                   ".decks[0].voiceLanguage=\"ru\""
t2 v2_deck_voice_null     0 "RESULT: VALID"                   ".decks[0].voiceLanguage=null"
t2 v2_voice_not_string    1 "voiceLanguage: expected string"  ".decks[0].voiceLanguage=5"
t2 v2_deck_voice          0 "RESULT: VALID"                   ".decks[0].voice=\"vits-piper-ru_RU-denis-medium\""
t2 v2_deck_voice_null     0 "RESULT: VALID"                   ".decks[0].voice=null"
t2 v2_voice_id_not_string 1 "voice: expected string"          ".decks[0].voice=5"
t2 v2_nested_mismatch    1 "does not match the document"     "$C0.specVersion=1"
# Spec version 3: the deck spec moved alone, so cards keep their card spec version (2) and may carry `voiceSpeed` on the deck.
jq '.specVersion=3 | .decks[0].specVersion=3' "$T/base2.json" >"$T/base3.json"
t3() { jq -c "$4" "$T/base3.json" | mk "$1" "${@:5}"; expect "$1" "$2" "$3"; } # like `t`, on the v3 base
t3 v3_ok                  0 "Spec version: 3"                 .
t3 v3_speed               0 "RESULT: VALID"                   ".decks[0].voiceSpeed=0.75"
t3 v3_speed_null          0 "RESULT: VALID"                   ".decks[0].voiceSpeed=null"
t3 v3_speed_not_number    1 "voiceSpeed: expected number"     ".decks[0].voiceSpeed=\"fast\""
t3 v3_card_spec_1         0 "RESULT: VALID"                   "$C0.specVersion=1"
t3 v3_card_spec_unknown   1 "not a known card spec version"   "$C0.specVersion=9"
t3 v3_deck_mismatch       1 "does not match the document"     ".decks[0].specVersion=2"
# Spec version 4: review events may carry their own id.
jq '.specVersion=4 | .decks[0].specVersion=4' "$T/base3.json" >"$T/base4.json"
t4() { jq -c "$4" "$T/base4.json" | mk "$1" "${@:5}"; expect "$1" "$2" "$3"; } # like `t`, on the v4 base
EVID='"22222222-3333-4444-5555-666666666666"'
t4 v4_ok                  0 "Spec version: 4"                 .
t4 v4_event_id            0 "RESULT: VALID"                   ".includesProgress=true | $C0.reviewEvents=[$EV | .id=$EVID]"
t4 v4_event_no_id         0 "RESULT: VALID"                   ".includesProgress=true | $C0.reviewEvents=[$EV]"
t4 v4_event_bad_id        1 "id: expected uuid"               ".includesProgress=true | $C0.reviewEvents=[$EV | .id=\"nope\"]"
t4 v4_event_dup_id        1 "duplicate review event id"       ".includesProgress=true | $C0.reviewEvents=[$EV | .id=$EVID] | .decks[0].cards[1].reviewEvents=[$EV | .id=$EVID]"
t3 v3_event_id_ignored    0 "RESULT: VALID"                   ".includesProgress=true | $C0.reviewEvents=[$EV | .id=$EVID]"
# Version 1 files must keep validating exactly as before.
t  v1_still_valid         0 "Spec version: 1"                 .

# Card spec 2: a `.lexicards` file (same container, a `cards` manifest versioned by `cardSpecVersion`).
jq -n '{cardSpecVersion:2, cards:[{frontText:"la pelota", backText:"ball", note:"n"}, {frontText:"hola", backText:"hello"}]}' >"$T/cbase.json"
tc() { jq -c "$4" "$T/cbase.json" | mk "$1" "${@:5}"; expect "$1" "$2" "$3"; } # like `t`, on the cards base
tc cards_ok            0 "Spec version: 2"                  .
tc cards_count         0 "2 card(s) to add"                 .
tc cards_front_only    0 "backText: missing or empty"       '.cards=[{frontText:"a"}]'
tc cards_back_blank    0 "backText: missing or empty"       '.cards[0].backText=" "'
tc cards_extra_keys    0 "RESULT: VALID"                    '.cards[0].extra=1'
tc cards_empty_front   0 "frontText: empty"                 '.cards[0].frontText=" "'
tc cards_no_cards      1 "at least one card"                '.cards=[]'
tc cards_no_front      1 'missing required field "frontText"' 'del(.cards[0].frontText)'
tc cards_back_null     0 "backText: missing or empty"       '.cards[0].backText=null'
tc cards_back_not_str  1 "backText: expected string"        '.cards[0].backText=5'
tc cards_note_not_str  1 "note: expected string"            '.cards[0].note=5'
tc cards_future_spec   1 "no validator for spec version 99" '.cardSpecVersion=99'
tc cards_not_int       1 "Spec version: unknown"           '.cardSpecVersion="2"'
tc cards_not_array     1 "expected array"                   '.cards={}'
# A deck file must not be mistaken for a cards file, nor the reverse.
t  deck_still_deck     0 "Spec version: 1"                 .

echo '{oops' | mk bad_json;              expect bad_json 1 "not valid JSON"
echo '{}' | F=other.json mk no_manifest; expect no_manifest 1 "no manifest.json"
echo hello >"$T/not_zip.lexideck";       expect not_zip 1 "not a readable ZIP"

# Import limits, which apply to every spec version.
t3 limit_long_text        1 "longer than 100000 characters"   "$C0.note=(\"a\" * 100001)"
t3 limit_text_at_max      0 "RESULT: VALID"                   "$C0.note=(\"a\" * 100000)"
t3 limit_huge_duration    1 "negative or over 1000000000"     ".includesProgress=true | $C0.reviewEvents=[$EV | .durationSeconds=1e300]"
t3 limit_huge_reps        1 "negative or over 1000000000"     ".includesProgress=true | $C0.reviewEvents=[$EV | .resultingState.reps=1000000001]"
t3 limit_negative         1 "negative or over 1000000000"     ".includesProgress=true | $C0.reviewEvents=[$EV | .resultingState.stability=-1]"
tc limit_too_many_cards   1 "more than 100000 cards"          '.cards=[range(100001) | {frontText:"a", backText:"b"}]'
# One 8 MB entry, counted once per card that stores it: 129 of them pass 1 GB.
many() { jq -c ".decks[0].cards=[range($2) as \$i | $C0 | .id=\"00000000-0000-0000-0000-\" + (\"000000000000\\(\$i)\" | .[-12:])
  | .assets=[$ASSET2[0] | .id=\"11111111-0000-0000-0000-\" + (\"000000000000\\(\$i)\" | .[-12:])]]" "$T/base3.json" >"$T/$1.json"; }
big() { mkdir -p "$T/$1/assets"; head -c "$2" /dev/zero >"$T/$1/assets/x.m4a"; mk "$1" <"$T/$1.json"; }
many limit_audio_total 129; big limit_audio_total 8388608; expect limit_audio_total 1 "more than 1 GB"
many limit_audio_at_max 128; big limit_audio_at_max 8388608; expect limit_audio_at_max 0 "RESULT: VALID"
many limit_audio_entry 1; big limit_audio_entry 8388609; expect limit_audio_entry 0 "over 8 MB"
mkdir -p "$T/limit_manifest"; head -c 268435457 /dev/zero >"$T/limit_manifest/manifest.json"
(cd "$T/limit_manifest" && zip -qr ../limit_manifest.lexideck .); expect limit_manifest 1 "manifest.json is over 256 MB"

echo "$pass passed, $fail failed"; [ $fail -eq 0 ]
