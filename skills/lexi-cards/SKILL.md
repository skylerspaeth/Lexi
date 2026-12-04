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
  { "frontText": "писа́ть",        "backText": "to write, impf. (pf. написа́ть)", "note": "Я до́лго писа́л письмо́.\nя пишу́; ты пи́шешь; они́ пи́шут" },
  { "frontText": "написа́ть",      "backText": "to write, pf. (impf. писа́ть)",   "note": "Я написа́л письмо́ и отпра́вил его́.\nя напишу́; ты напи́шешь; они́ напи́шут" },
  { "frontText": "чита́ть",        "backText": "to read, impf. (pf. прочита́ть)", "note": "Я чита́л кни́гу весь ве́чер." },
  { "frontText": "прочита́ть",     "backText": "to read, pf. (impf. чита́ть)",    "note": "Я прочита́л кни́гу за день." },
  { "frontText": "приве́т",        "backText": "hi/hello (informal)",       "note": "Приве́т, брата́н! Как ты?" },
  { "frontText": "¿de dónde eres?", "backText": "where are you from?",       "note": "Soy de Estados Unidos." },
  { "frontText": "жить",           "backText": "to live, impf.",            "note": "я живу́; ты живёшь; они́ живу́т" },

  { "frontText": "кни́га",         "backText": "book",                      "note": "Я чита́ю интере́сную кни́гу." },
  { "frontText": "Как дела́?",     "backText": "how are you?",              "note": "Хорошо́, спаси́бо. А у тебя́?" },
  { "frontText": "говори́ть",      "backText": "to speak, to say/tell, impf. (pf. сказа́ть)", "note": "Он всегда́ говори́т пра́вду." },
  { "frontText": "сказа́ть",       "backText": "to say/tell, pf. (impf. говори́ть)", "note": "Он сказа́л мне пра́вду.\nя скажу́; ты ска́жешь; они́ ска́жут" },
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
   - Check the target language's section under "Language-specific rules" for what to do with this kind of word (Russian, for instance, makes a
     card for each verb of a pair).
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
     in the deck: a Russian verb whose pair partner is there is not. Ignore labels in parentheses, and compare each line of a
     front on its own (cards made by an earlier version of this skill have both verbs of a pair on the front). Report what you skipped and why.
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

Rules for cards whose `frontText` is Russian. They override the general card style above where they differ. The user's
own instructions still win over them.

Mark stress on every word of two or more syllables, as the general card style says, including in the example sentences.

**Always write `ё` wherever the dictionary spells the word with it** (`ещё`, `её`, `идёт`, `всё`), in every field, even if the
source writes `е` in its place, as everyday Russian text usually does. `ё` shows the learner both the sound and the stress, and
sometimes the word itself (`всё`, everything; `все`, everyone).

#### Nouns ending in a soft sign

The ending `ь` doesn't reliably show a noun's gender, so when the card is a noun whose dictionary form ends in `ь`, label it in
`frontText` with `(м.)` or `(ж.)`: `слова́рь (м.)`, `тетра́дь (ж.)`. Label every such noun, even where a spelling pattern gives the
gender away. If you are not sure of the gender, leave the label off and say so in the report's Notes column. When
deduplicating against the deck, ignore the label.

#### Verbs that come in a pair

Many Russian verbs are one of two kinds of pair: **verbs of motion** (unidirectional `uni.` / multidirectional `multi.`) and
**aspect pairs** (imperfective `impf.` / perfective `pf.`). If the verb the user gives belongs to a pair, **make a card for
each verb of the pair, even if the user only gave one of the two.** Supply the other verb yourself when you are confident of
it. Both kinds are laid out the same way:

- `frontText`: the bare verb, with no label and no partner.
- `backText`: the meaning, then the verb's own label, then its partner with the partner's label in parentheses:
  `<meaning>, <label> (<partner's label> <partner>)`, as in `to write, impf. (pf. написа́ть)`. Keep it this short, so that long
  verbs still fit.
- `note`: line 1 is one short example sentence that shows why this verb, not its partner, fits: something happening right
  now for a `uni.` verb, a habit or round trips for a `multi.` one; an action in progress, repeated or habitual for an `impf.`
  verb, one action finished with a result for a `pf.` one. Give both cards of an aspect pair the same situation, so that the
  aspect is the only difference (`Я до́лго писа́л письмо́.` and `Я написа́л письмо́ и отпра́вил его́.`). Line 2 (separate the
  lines with `\n` in the JSON) is the forms `я …; ты …; они …`, only if the verb is irregular or has a consonant or stress
  shift, followed by the masculine and feminine past if the past is irregular (`я иду́; ты идёшь; они́ иду́т; шёл, шла`). Leave
  the line out for a regular verb such as бе́гать, лета́ть or чита́ть.
- Mark stress on every word of two or more syllables in all three fields (`ё` needs no mark).

Why: neither the direction nor the aspect can be reliably told from a verb's form. A prefix often means perfective, but
`понима́ть`, `помога́ть`, `приходи́ть` and `перепи́сывать` are imperfective, `дать`, `купи́ть` and `сказа́ть` are perfective, and
which prefix gives an imperfective its plain perfective (`на-`, `про-`, `с-`, `по-`) has to be learned, since other prefixes
change the meaning (`переписа́ть`, to rewrite). Nothing in `идти́` or `ходи́ть` shows its direction. A card with both verbs and
their labels on the front gives all of that away; a bare verb makes the learner recall it, and the partner on the back keeps
the two associated. A pair partner that is easy to recall costs little, since its reviews are soon spaced far apart.

The two verbs always stay separate cards: never merge them, and never drop one because its partner is in the batch or the
deck. Reflexive pairs such as кати́ться / ката́ться and гна́ться / гоня́ться are verbs of motion like any other. A **prefixed**
verb of motion is not `uni.` or `multi.`: the prefix turns the pair into an aspect pair, the one made from the multidirectional
verb imperfective and the one made from the unidirectional verb perfective (`приходи́ть`, `impf.`, and `прийти́`, `pf.`).
The exception is `по-` with a unidirectional verb (`пойти́`, `пое́хать`, `побежа́ть`), which means setting off and is not part
of a pair: it gets a card of its own only when the user asks for it, `to set off (on foot), pf. (impf. идти́)`, and brings in
no other card. The unidirectional verb's card doesn't mention it, and gets made, with its `multi.` partner's, only when the user
asks for one of those two.

```json
{ "frontText": "идти́", "backText": "to go on foot, uni. (multi. ходи́ть)", "note": "Сейча́с я иду́ в магази́н.\nя иду́; ты идёшь; они́ иду́т; шёл, шла" }
{ "frontText": "ходи́ть", "backText": "to go on foot, multi. (uni. идти́)", "note": "Я хожу́ в шко́лу пешко́м ка́ждый день.\nя хожу́; ты хо́дишь; они́ хо́дят" }
{ "frontText": "заставля́ть", "backText": "to make/force someone to do something, impf. (pf. заста́вить)", "note": "Ма́ма ча́сто заставля́ет меня́ ждать." }
{ "frontText": "заста́вить", "backText": "to make/force someone to do something, pf. (impf. заставля́ть)", "note": "Ма́ма заста́вила меня́ ждать час.\nя заста́влю; ты заста́вишь; они́ заста́вят" }
```

A verb with no partner is an ordinary card in the general style (the verb the user asked for, with the usual `note`), but
its `backText` still carries its aspect, so that every verb card says it:

- a verb that exists in one aspect only says so: `to depend, impf. (no pf.)` for `зави́сеть`;
- a verb with no universally agreed-on partner gets its own label alone: `<meaning>, impf.`;
- a biaspectual verb, one form used for both aspects, gets both labels and no partner: `to use, impf./pf.` for `испо́льзовать`.
