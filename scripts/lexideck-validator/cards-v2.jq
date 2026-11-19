# Card spec version 2 rules for a `.lexicards` file; entry point is `cards_v2`.
# Mirrors `LexiCardsDocument` / `NewCardEntry` in Lexi/Persistence/DeckExportModels.swift.
# A card here is the minimal form of the `.lexideck` card: only `frontText` is required, and the
# importer makes the id, dates and review state itself. Unknown keys are ignored by the app.
# A card with no `backText` still imports (the app allows front-only cards), but it is a warning here.
def cards_v2:
  check("$"; [["cardSpecVersion", "int", false], ["cards", "array", false]]),
  (if type == "object" and (.cards | type) == "array" then
     (if (.cards | length) == 0 then E("$.cards: must contain at least one card") else empty end),
     (.cards | to_entries[] | . as {key: $i, value: $c}
      | $c
      | check("$.cards[\($i)]"; [["frontText", "string", false], ["backText", "string", true], ["note", "string", true]]),
        (if ($c | type) == "object" and ($c.frontText | type) == "string" and ($c.frontText | test("^\\s*$"))
         then W("$.cards[\($i)].frontText: empty; the importer skips this card") else empty end),
        (if ($c | type) == "object" and (($c.backText | type) != "string" or ($c.backText | test("^\\s*$")))
         then W("$.cards[\($i)].backText: missing or empty; the card will have no answer") else empty end))
   else empty end);
