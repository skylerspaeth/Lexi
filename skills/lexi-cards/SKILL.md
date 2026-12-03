---
name: lexi-cards
description: Turn screenshots, word lists or pasted text (dictionary entries, Duolingo phrases, Google Translate results, handwritten notes, etc.) into a `.lexicards` file that the Lexi app can add to an existing deck. Use when the user wants to bulk-add words or phrases to a Lexi deck.
---

# Make a `.lexicards` file for Lexi

Targets **card spec version 2** (`cardSpecVersion: 2`). Lexi can't import a `.lexicards` or `.lexideck` whose spec
version is newer than the newest one that build of Lexi supports.

## What the file is

Lexi is an iPhone spaced-repetition app for learning languages: the user collects words and phrases they meet in real
life as flashcards (front = the word or phrase, back = its meaning) and reviews them on a schedule. Cards should be short,
single-purpose and easy to recall.

A `.lexicards` file is a zip with one entry, `manifest.json`. Importing it in Lexi (the import button on the Cards tab, or by opening the file in Lexi from Files or AirDrop) shows every
card with a checkbox (all on), lets the user pick the target deck, and **only adds new cards**: nothing already in the
deck is changed, merged or removed. Lexi greys out cards the deck already has word for word and flags ones with the same front,
but it can't judge meaning, so when the user gives you their deck as a `.lexideck`, **you deduplicate against it too** (step 2).

```json
{
  "cardSpecVersion": 2,
  "cards": [
    { "frontText": "la pelota", "backText": "ball", "note": "Los niños juegan con la pelota." },
    { "frontText": "hola", "backText": "hello" }
  ]
}
```

| Field | Required | Meaning |
|---|---|---|
| `cardSpecVersion` | yes | Always `2` for this skill. An integer. |
| `cards` | yes | At least one card. |
| `frontText` | yes | What the learner sees first: the word or phrase in the language being learned, exactly as it should be recalled. |
| `backText` | no | The meaning/translation shown after the reveal. Keep it short. |
| `note` | no | Smaller extra detail on the back: gender, register, a short example sentence, a usage tip. |

Plain text only (no HTML, markdown or images). No ids, dates or review data: Lexi creates those. Other keys are ignored.

## Card style

**The user's own rules and style, given in their prompt, always win** over everything in this section. These are the defaults.

- `frontText` is always in the language being learned; `backText` is in the user's own language (the language they write to
  you in), unless they explicitly ask for the other direction.
- `backText` is the short meaning. Add a register or nuance in parentheses when it matters: `hi/hello (informal)`. When the front is
  an inflected form rather than a dictionary form, say which: a Russian `-те` imperative is `(formal/plural imperative)`, as in
  `introduce yourself (formal/plural imperative)`.
- `note` (shown in Lexi as the card's **Context**) is one short line that helps the word stick. Choose whichever fits the card:
  - **a sentence using it**: the most common choice;
  - **a natural reply**, for questions and greetings;
  - **a few forms**, for verbs and irregular words: just the forms that reveal the pattern, not a full table. The learner is
    assumed to know the basic patterns. For a Russian verb give **я; ты; они** (`ты` gives the he/she/it, we and you forms,
    `я` shows consonant changes, `они` catches mixed and irregular verbs). For a Spanish verb give the forms where the stem
    changes (`yo puedo; tú puedes; nosotros podemos`). For a verb that is irregular in the present tense (быть, есть, дать), give every form that doesn't follow the pattern.
- **Always mark stress** (an acute accent) on every word of two or more syllables, in `frontText` and in `note` (example
  sentences, replies and forms included), whenever you are confident of where it falls. `ё` is always stressed and takes no extra
  mark. If you are not sure, leave the word unmarked rather than guess. This applies only to languages that mark stress this way
  (Russian, and similarly Ukrainian, Belarusian, Bulgarian). Other languages are spelled as usual: keep the accents that belong to a
  word's spelling (Spanish `está`, French `été`), but don't add stress marks the language doesn't normally write.
- Keep punctuation and capitalization as the language uses them (`¿de dónde eres?`).
- **Give every noun its article** in `frontText`, in the languages below, so the learner memorizes the gender along with the
  word. Add it even if the source shows the bare noun. If you are not sure of a noun's gender, don't guess: leave the article
  off and say so in the report's Notes column.
  - **German**: `der`, `die`, `das` (`der Tisch`)
  - **Dutch**: `de`, `het`
  - **Danish** and **Swedish**: `en`, `et` (Danish) or `ett` (Swedish)
  - **Norwegian**: `en`, `ei`, `et`
  - **Greek**: `ο`, `η`, `το`
  - **Spanish**: `el`, `la`. A feminine noun that takes `el` (`el agua`) also gets `(feminine)` in `backText`.
  - **Portuguese**: `o`, `a`
  - **French**: `le`, `la`, but `un`, `une` where it would shorten to `l'`, which hides the gender (`une école`)
  - **Italian**: `il`, `lo`, `la`, but `un`, `un'`, `uno`, `una` where it would shorten to `l'` (`un'isola`)
  - **Catalan**: `el`, `la`, but `un`, `una` where it would shorten to `l'`

  A noun used only in the plural keeps its plural article and gets `(plural)` in `backText`, plus its gender if the article doesn't
  show it (German `die Eltern`, French `les ciseaux`). Names and other nouns that take no article stay bare. The same applies to
  any other language where learners customarily memorize nouns with their article.
- **Language-specific rules** are in the "Language-specific rules" section at the end of this file. Once you know the target
  language, follow its section, if there is one: it adds to and, where they differ, overrides this general style. Languages
  without a section use the general style alone.

### Examples

```json
[
  { "frontText": "писа́ть (impf.)", "backText": "to write (pf.: написа́ть)", "note": "Я пишу́ карандашо́м.\nОн написа́л письмо́ ру́чкой." },
  { "frontText": "де́лать (impf.)", "backText": "to do, to make (pf.: сде́лать)", "note": "Что ты де́лаешь ве́чером?\nЯ сде́лал дома́шнее зада́ние." },
  { "frontText": "чита́ть (impf.)", "backText": "to read (pf.: прочита́ть)", "note": "Я чита́ю ка́ждый ве́чер.\nОна́ прочита́ла кни́гу за день." },
  { "frontText": "приве́т",        "backText": "hi/hello (informal)",       "note": "Приве́т, брата́н! Как ты?" },
  { "frontText": "¿de dónde eres?", "backText": "where are you from?",       "note": "Soy de Estados Unidos." },
  { "frontText": "жить",           "backText": "to live",                   "note": "я живу́; ты живёшь; они живу́т" },

  { "frontText": "кни́га",         "backText": "book",                      "note": "Я чита́ю интере́сную кни́гу." },
  { "frontText": "Как дела́?",     "backText": "how are you?",              "note": "Хорошо́, спаси́бо. А у тебя́?" },
  { "frontText": "говори́ть (impf.)", "backText": "to speak, to say/tell (pf.: сказа́ть)", "note": "Он говори́т бы́стро.\nОна сказа́ла мне пра́вду." },
  { "frontText": "poder",          "backText": "to be able to, can",        "note": "yo puedo; tú puedes; nosotros podemos" },
  { "frontText": "la pelota",      "backText": "ball",                      "note": "Los niños juegan con la pelota." }
]
```

## Steps

1. **Read each input** (screenshot, list, text). Extract the word or phrase the user is learning as `frontText`, its meaning as
   `backText`, and a `note` in the style above. Which language is the target? Ask if it isn't obvious. Rules:
   - The word may be in the source in either direction. In a translator, the learner may have typed their own language and
     got the target language back (English → Russian), or the reverse: the target-language side is always the `frontText`.
   - **If no definition is on screen, come up with one**, if you are confident of it (this covers a screenshot that is only
     the phrase the user typed into some scratch field, like a search box or a notes app). Never present it as if the
     screenshot showed it: flag every meaning, and any context, that is yours in the report's Notes column (step 6).
   - Ignore everything in a screenshot that isn't the word the user wants (keyboards, autocomplete suggestions, search results,
     status bars, similar words in suggestion lists).
   - One card per word or phrase. If a dictionary entry has several senses, use the primary one for `backText` and put
     the next most useful in `note`; don't make one card per sense unless the user asks.
   - Check the target language's section under "Language-specific rules" for what to do with this kind of word (Russian, for instance, turns an
     aspect pair into one card and a verb of motion into one card per verb).
   - Keep the original script and spelling (diacritics, articles, gender markers) as shown in the source.
   - Every card gets a `backText`; never write a front-only card. Don't invent translations or example sentences you are not
     confident of: if you can't give a meaning with confidence, ask the user, or leave that word out of the file and list it in your
     report so they can decide.
2. **Deduplicate before writing the file.**
   - Always drop repeats inside this batch (keep the one with the best `backText`/`note`).
   - Only if the user has supplied a `.lexideck` file (uploaded or attached to the request), also check against it: the upload
     means they want this check. Drop or flag cards whose normalized `frontText` already exists in its `frontText` values
     (normalize: lowercase, trim, collapse whitespace, ignore leading articles only if the user says so or the language is in
     the article list above, and compare with diacritics both kept and stripped). Nouns that differ only in article can be
     different words (`der See`, lake; `die See`, sea), so check the meaning. A card is a duplicate only if its own front is
     in the deck: a Russian verb of motion whose partner is there is not. Report what you skipped and why.
   - Without a `.lexideck`, skip the deck check and don't mention it. Never ask for the deck's contents, to paste its words or
     to export it: Lexi itself flags and greys out cards whose front the deck already has when the file is imported.
3. **Write `manifest.json`** with the cards that remain, then **pack** it (the zip must contain `manifest.json` at its root):

   ```bash
   mkdir -p out && cp manifest.json out/ && (cd out && zip -q ../words.lexicards manifest.json)
   ```
4. **Validate** if you have the Lexi repository's `scripts/validate-lexideck.sh`: `scripts/validate-lexideck.sh words.lexicards`
   must print `RESULT: VALID` (it also reports the card count). Otherwise re-check the rules in the table by hand.
5. **Hand the file to the user** and tell them how many cards it has, what you skipped as duplicates of the deck (only if you checked against one), which words you left out and why, and that they can untick any card in Lexi before adding.
6. **Show what is in the file, as a table.** Always end with a table of every card in the file, in this fixed column order:
   `#`, `Front`, `Meaning`, `Context`, `Notes (not added to file)`. The first four come from the packed file, never from memory. `Notes (not added to file)` is **not in
   the file**: it is for the user, one entry per card in card order, empty when there is nothing to say. Use it to flag what is
   yours and not the source's (a meaning you came up with, a stress mark you are unsure of, a guess at the target language). Build the table with this command, passing the notes as a JSON array, and paste its output as is:

   ```bash
   unzip -p words.lexicards manifest.json | jq -r --argjson notes '["", "meaning supplied by me", ""]' '
     def cell: (. // "") | gsub("\\|"; "\\|") | gsub("\n"; " ");
     "| # | Front | Meaning | Context | Notes (not added to file) |", "|---|---|---|---|---|",
     (.cards | to_entries[] | "| \(.key + 1) | \(.value.frontText | cell) | \(.value.backText | cell) | \(.value.note | cell) | \($notes[.key] | cell) |")'
   ```

## Language-specific rules

Extra instructions for particular languages. The skill works for any language: a language with no section here simply uses the
general style above. Add a section only when a language needs additional rules of its own.

### Russian

Rules for cards whose `frontText` is Russian. They override the general card style in `SKILL.md` where they differ. The user's
own instructions still win over this file.

Mark stress on every word, as `SKILL.md` says, including in the example sentences.

### Nouns ending in a soft sign

The ending `ь` doesn't reliably show a noun's gender, so when the card is a noun whose dictionary form ends in `ь`, label it in
`frontText` with `(м.)` or `(ж.)`: `слова́рь (м.)`, `тетра́дь (ж.)`. Label every such noun, even where a spelling pattern gives the
gender away. If you are not sure of the gender, leave the label off and say so in the report's Notes column. When
deduplicating against the deck, ignore the label.

### Verbs that come in a pair

Many Russian verbs are one of two kinds of pair: **verbs of motion** (unidirectional / multidirectional) and **aspect pairs**
(imperfective / perfective). If the verb the user gives belongs to a pair, **cover the whole pair, even if the user only gave
one of the two.** Supply the other verb yourself when you are confident of it.

The two kinds are laid out differently, because what there is to learn differs. The two verbs of motion **mean different
things** (one trip in one direction, often right now; or habitual or round trips), so each gets a card of its own that asks
for its direction. The two verbs of an aspect pair **mean the same**, and what aspect means is grammar learned once for every
verb. What is specific to each pair is which perfective goes with the imperfective (`на-`, `с-`, `про-`, or an unrelated verb,
as `сказа́ть` is for `говори́ть`), so an aspect pair shares one card that asks for its perfective. Splitting it would make two
cards with the same back, the second almost free once the first is recalled, and since nearly every verb has an aspect
partner, it would roughly double the verb cards in a deck. Only about 14 pairs of verbs of motion exist.

#### Verbs of motion

Make **one card per verb**: идти́ and ходи́ть are two cards. A card showing both verbs with their labels gives the answer away;
a bare verb makes the learner recall its direction, and naming the partner on the back keeps the two associated.

- `frontText`: the bare verb, with no `(uni.)`/`(multi.)` label and no partner.
- `backText`: the meaning, then the direction, then the partner in parentheses:
  `<meaning>: one direction, right now (partner: <multidirectional verb>)` for the unidirectional verb,
  `<meaning>: habitual or round trips (partner: <unidirectional verb>)` for the multidirectional one.
- `note`: line 1 is one short example sentence using the verb, showing something happening right now for the unidirectional
  verb, and a habit or round trips for the multidirectional one. Line 2 is the forms `я …; ты …; они …`, only if the verb is
  irregular or has a consonant or stress shift. Leave it out for a regular verb such as бе́гать, лета́ть or пла́вать.
- Mark stress on every word of two or more syllables in all three fields.

Reflexive pairs such as кати́ться / ката́ться and гна́ться / гоня́ться are verbs of motion like any other. The two verbs always
stay separate cards: never merge them, and never drop one because its partner is in the batch or the deck.

```json
{ "frontText": "идти́", "backText": "to go on foot: one direction, right now (partner: ходи́ть)", "note": "Сейча́с я иду́ в магази́н.\nя иду́; ты идёшь; они́ иду́т" }
{ "frontText": "ходи́ть", "backText": "to go on foot: habitual or round trips (partner: идти́)", "note": "Я хожу́ в шко́лу пешко́м ка́ждый день.\nя хожу́; ты хо́дишь; они́ хо́дят" }
```

#### Aspect pairs

Put the pair on one card, with the imperfective alone on the front and the perfective on the back, so that each review asks
the learner to recall the perfective:

- `frontText`: the imperfective verb, labelled `(impf.)`, even if the user only gave the perfective.
- `backText`: the shared meaning, then the perfective in parentheses: `<meaning> (pf.: <perfective>)`. A clarification of the
  meaning, if useful, goes in the same parentheses before it: `(celebration, picnic, party; pf.: устро́ить)`. Don't explain
  the aspects.
- `note`: two lines (separate them with `\n` in the JSON), one short example sentence per verb, the imperfective first. Use
  these sentences in place of the usual `я; ты; они` forms.

Do not make two separate cards for the two halves of an aspect pair. If the batch contains both halves as separate entries,
merge them into the one card. When deduplicating against a deck, ignore the `(impf.)` label, and treat an aspect pair as
already there if **either** verb is in a card's front (cards made by an earlier version of this skill have both verbs on the
front).

```json
{ "frontText": "заставля́ть (impf.)", "backText": "to make/force someone to do something (pf.: заста́вить)", "note": "Ма́ма заставля́ет меня́ чита́ть.\nОн заста́вил меня́ ждать." }
{ "frontText": "устра́ивать (impf.)", "backText": "to organize/arrange a fun event (celebration, picnic, party; pf.: устро́ить)", "note": "Мы устра́иваем вече́ринку ка́ждый год.\nОна́ устро́ила сюрпри́з для ма́мы." }
```

A verb with no partner (one that exists in a single aspect only), or with no universally agreed-on partner, is an ordinary card in the general style: use the verb the user asked for directly, with the usual `note`.
