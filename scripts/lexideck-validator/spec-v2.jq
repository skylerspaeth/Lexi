# Spec version 2 rules; entry point is `v2`.
# Mirrors the Codable structs in Lexi/Persistence/DeckExportModels.swift.
# Differs from version 1 only in that an asset may carry `isGenerated` (a bool)
# and a deck may carry `voiceLanguage` and `voice` (both strings).
def v2_mismatch($where; $ver):
  if (.specVersion | isint) and .specVersion != $ver
  then E("\($where).specVersion: \(.specVersion) does not match the document's specVersion \($ver)")
  else empty end;

def v2_snapshot($where):
  check($where; [
    ["phase", "enum:new|learning|review|relearning", false],
    ["dueAt", "date", true],
    ["learningStepIndex", "int", false],
    ["isBuried", "bool", false],
    ["buriedUntil", "date", true],
    ["isSuspended", "bool", false],
    ["stability", "number", true],
    ["difficulty", "number", true],
    ["elapsedDays", "int", false],
    ["scheduledDays", "int", false],
    ["reps", "int", false],
    ["lapses", "int", false],
    ["lastReviewedAt", "date", true]
  ]);

def v2_event($where):
  check($where; [
    ["rating", "enum:again|hard|good|easy", false],
    ["schedulerKind", "enum:fsrs", false],
    ["schedulerVersion", "string", true],
    ["reviewedAt", "date", false],
    ["elapsedDays", "int", false],
    ["durationSeconds", "number", false]
  ]),
  (if type == "object" then
     (["previousState", "resultingState"][] as $k
      | if has($k) and .[$k] != null then .[$k] | v2_snapshot("\($where).\($k)") else empty end)
   else empty end);

def v2_asset($where; $ver):
  check($where; [
    ["specVersion", "int", false],
    ["id", "uuid", false],
    ["kind", "enum:image|audio", false],
    ["fileName", "string", false],
    ["mimeType", "string", true],
    ["durationSeconds", "number", true],
    ["isGenerated", "bool", true]
  ]),
  (if type == "object" then
     v2_mismatch($where; $ver),
     (if (.fileName | type) == "string" then
        .fileName as $fn
        | if ($fn | test("^/|(^|/)\\.\\.(/|$)")) then E("\($where).fileName: unsafe archive path \($fn | tojson)")
          elif ($entries | map(. == $fn) | any | not) then E("\($where).fileName: \($fn | tojson) is not present in the archive")
          else empty end
      else empty end)
   else empty end);

def v2_card($where; $ver; $slotids):
  check($where; [
    ["specVersion", "int", false],
    ["id", "uuid", false],
    ["frontText", "string", false],
    ["backText", "string", true],
    ["slotValues", "array", false],
    ["note", "string", false],
    ["createdAt", "date", false],
    ["updatedAt", "date", false],
    ["assets", "array", false],
    ["reviewEvents", "array", false]
  ]),
  (if type == "object" then
     v2_mismatch($where; $ver),
     (if (.frontText | type) == "string" and (.frontText | test("^\\s*$"))
      then W("\($where).frontText: empty; the importer skips this card") else empty end),
     (if (.slotValues | type) == "array" then
        (.slotValues | to_entries[] | . as {key: $i, value: $sv}
         | $sv
         | check("\($where).slotValues[\($i)]"; [["slotID", "string", false], ["value", "string", false]]),
           (if ($sv | type) == "object" and ($sv.slotID | type) == "string"
               and ($slotids | map(. == $sv.slotID) | any | not)
            then W("\($where).slotValues[\($i)].slotID: \($sv.slotID | tojson) matches no label slot in the deck")
            else empty end))
      else empty end),
     (if (.assets | type) == "array" then
        (.assets | to_entries[] | . as {key: $i, value: $a} | $a | v2_asset("\($where).assets[\($i)]"; $ver))
      else empty end),
     (if (.reviewEvents | type) == "array" then
        (.reviewEvents | to_entries[] | . as {key: $i, value: $e} | $e | v2_event("\($where).reviewEvents[\($i)]"))
      else empty end)
   else empty end);

def v2_deck($where; $ver):
  check($where; [
    ["specVersion", "int", false],
    ["id", "uuid", false],
    ["name", "string", false],
    ["emoji", "string", false],
    ["labelSlots", "array", false],
    ["createdAt", "date", false],
    ["updatedAt", "date", false],
    ["cards", "array", false],
    ["voiceLanguage", "string", true],
    ["voice", "string", true]
  ]),
  (if type == "object" then
     (if (.labelSlots | type) == "array" then [.labelSlots[] | objects | .id | strings] else [] end) as $slotids
     | v2_mismatch($where; $ver),
       (if (.name | type) == "string" and (.name | test("^\\s*$"))
        then W("\($where).name: empty; the importer substitutes a default name") else empty end),
       (if (.emoji | type) == "string" and (.emoji | test("^\\s*$"))
        then W("\($where).emoji: empty; the importer substitutes a default emoji") else empty end),
       (if (.labelSlots | type) == "array" then
          (.labelSlots | to_entries[] | . as {key: $i, value: $s}
           | $s
           | check("\($where).labelSlots[\($i)]"; [
               ["id", "string", false],
               ["titleKey", "string", true],
               ["title", "string", true],
               ["promptKey", "string", true],
               ["prompt", "string", true]
             ]),
             (if ($s | type) == "object" and ($s | has("titleKey") | not) and ($s | has("title") | not)
                 and (["target", "meaning", "context"] | map(. == $s.id) | any | not)
              then W("\($where).labelSlots[\($i)]: custom slot has no titleKey or title, so it will have a blank label")
              else empty end)),
          ($slotids | dups | .[] | W("\($where).labelSlots: duplicate slot id \(. | tojson)"))
        else empty end),
       (if (.cards | type) == "array" then
          (.cards | to_entries[] | . as {key: $i, value: $c} | $c | v2_card("\($where).cards[\($i)]"; $ver; $slotids)),
          ([.cards[] | objects | .id | strings | ascii_downcase] | dups | .[] | E("\($where).cards: duplicate card id \(.)")),
          ([.cards[] | objects | .assets | arrays | .[] | objects | .id | strings | ascii_downcase] | dups | .[] | E("\($where).cards: duplicate asset id \(.)"))
        else empty end)
   else empty end);

def v2:
  . as $doc
  | check("$"; [
      ["specVersion", "int", false],
      ["exportedAt", "date", false],
      ["includesProgress", "bool", false],
      ["decks", "array", false]
    ]),
    (if type == "object" and (.decks | type) == "array" then
       (if (.decks | length) == 0 then E("$.decks: must contain at least one deck") else empty end),
       (.decks | to_entries[] | . as {key: $i, value: $d} | $d | v2_deck("$.decks[\($i)]"; $doc.specVersion)),
       ([.decks[] | objects | .id | strings | ascii_downcase] | dups | .[] | E("$.decks: duplicate deck id \(.)")),
       (if .includesProgress == false
           and ([.decks[] | objects | .cards | arrays | .[] | objects | .reviewEvents | arrays | .[]] | length) > 0
        then W("$.includesProgress is false but cards contain reviewEvents")
        else empty end)
     else empty end);
