# Lexi

## Voice models

Lexi generates pronunciation audio on-device with [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx). Which model speaks a language:

| Model | License | Languages |
| --- | --- | --- |
| Kokoro | Apache 2.0 | English (default), Mandarin Chinese |
| Supertonic | OpenRAIL-M | Arabic, Dutch, English, French, German, Hindi, Hungarian, Italian, Japanese, Korean, Portuguese, Russian, Spanish, Swedish, Turkish |
| Piper | CC0 (per voice) | Norwegian (Bokmål), Albanian |

Voice models are downloaded on demand from [Lexi-VoiceModels](https://github.com/skylerspaeth/Lexi-VoiceModels) ([releases](https://github.com/skylerspaeth/Lexi-VoiceModels/releases)), Lexi's own static mirror. The upstream archives are `.tar.bz2`, which iOS can't natively unpack, so each model is repacked as a `.zip` with its license text added, and Lexi needs no backend to serve them. This avoids extra dependencies: zips are unpacked with ZIPFoundation, which Lexi already uses for deck import and export, instead of adding a bzip2 and tar reader.

Supertonic is preferred wherever it speaks a language. Piper and Kokoro cover only what it lacks, plus Kokoro's two English voices, which sound better. See `VoicePack.catalog` in `Lexi/Speech/VoicePack.swift` for the exact voices.

## Practice order

For a visual overview (a practice session, a card's life, examples, pros and cons), see [How practice works](PRACTICE.md). The exact rules are here.

The order is built by `PracticeQueueService`, and rebuilt after every rating. It aims to keep cards from coming in the same order time after time, which teaches the order instead of the cards, and to bring new cards in at a pace that can be kept up.

### When a card is ready

- A **review** card (scheduled in days) is ready a random bit **before** its due time, up to an hour, and never late. A "1d" card can be ready after 23 to 24 hours.
- A **learning** or **relearning** card (scheduled in minutes) is ready a random bit **after** its due time: up to a quarter of the step, and never more than 5 minutes. A "1m" card waits 60 to 74 seconds, and a "10m" card 10 to 12.5 minutes.
- Without those random offsets, a batch of cards would come back in the order it was rated. Stored due dates and the rating buttons don't include them. Cards rated further apart than the offset (an hour for reviews, a few minutes for learning cards) still become ready in that order, which you only notice when waiting with nothing else to practice: cards that are ready together are shuffled.
- A **new** card (never rated) is ready if it is one of today's new cards (below).

Cards that aren't ready are left out of the queue. A card that becomes ready while another is on screen waits until that one is rated. With nothing ready, Practice says when the next card is coming and brings it up by itself.

### Today's new cards

- Each deck has a number of **new cards per day** (10 unless changed, 0 to 100), set in its settings or when importing it. Reviews are never limited.
- Cards first rated since the study day began use it up. Study days turn at "Next Day Starts At".
- **The most recently added cards are picked first**, however they were added, so a word just captured isn't lost behind a large deck. Among cards added the same study day, the pick is random and holds all day. A `.lexideck`'s cards keep the dates they were written, while cards added from a `.lexicards` file count as added when imported.
- The order today's new cards come in is shuffled on each visit.
- When there is nothing left to practice and the limit is keeping cards out, **Learn More New Cards** lets 10 more in, for that day only, after a warning about the reviews they add.

### Which ready card comes first

1. **Learning and relearning cards**, shuffled.
2. **Reviews**, shuffled however overdue, **with today's new cards among them**: one after every 4 reviews, counting the reviews done today since the last new card, so short visits reach new cards too. With fewer than 4 reviews per new card they come closer together, and any left when the reviews run out go at the end.

### What "random" means here

Each is a pseudo-random number made from the card's ID and the values below (`PracticeQueueService.scramble`), so it holds exactly as long as they do:

| What | Made from | So it |
| --- | --- | --- |
| Place in the queue | This visit to Practice and the card's last review | holds while the queue is rebuilt, and changes next visit or once rated again |
| Early start or extra wait | When the card was rated | is the same after a relaunch and on every device |
| Which new cards, among those added the same day | Today's study day | is the same all day, on every screen and device |

## Updating swift-fsrs

Scheduling uses [swift-fsrs](https://github.com/open-spaced-repetition/swift-fsrs), pinned to "Up to Next Major from 6.0.0".

1. In Xcode, choose File → Packages → Update to Latest Package Versions.
2. Run `SchedulingTests`. Its golden sequences catch any change in scheduling behavior.
3. Commit `Package.resolved`.

A new major version needs the rule changed under Package Dependencies, and probably edits to `FSRSScheduler.swift`.

## Testing

To run the test suite, open the Lexi project in Xcode and press Cmd+U. You must have a simulator or real device selected as your build destination so the hosted unit tests can run.

To run the tests from the command line instead:

```bash
xcodebuild test -project Lexi.xcodeproj -scheme Lexi -destination 'platform=iOS Simulator,name=iPhone 18 Pro'
```

It may take a few minutes to complete. If the output ends with something like this, it passed all tests:

```
Test session results, code coverage, and logs:
	/Users/skylerspaeth/Library/Developer/Xcode/DerivedData/Lexi-xxxxxxxxxxxxxxxxxxxxxxxxxxxx/Logs/Test/Test-Lexi-2026.11.23_20-06-14--0600.xcresult

** TEST SUCCEEDED **
```

## CloudKit schema

Lexi's data mirrors to the private database of the `iCloud.Lexi` container. CloudKit has two environments, and **the production schema can only grow**: record types and fields can't be removed, renamed or retyped once deployed, and an app that saves a field production doesn't have stops syncing. `CloudKitSchemaTests` freezes the stored fields, so any model change fails it until `frozenFields` is updated on purpose.

Debug builds are a separate app, **Lexi Dev** (orange icon), which installs beside the TestFlight or App Store **Lexi**. Lexi Dev uses the Development environment and Lexi uses Production, so their data is separate. To try real data in Lexi Dev, export a deck from Lexi and import it.

Before the first release, and before any release that adds a field:

1. Before the very first deployment only, start clean: export every deck you want to keep, delete Lexi and Lexi Dev from every device and simulator, then choose Reset Development Environment in the [CloudKit Console](https://icloud.developer.apple.com). This erases all Development data, including fields left over from earlier experiments, like `isICloudSyncEnabled`.
2. In Xcode, open Product > Scheme > Edit Scheme > Run > Arguments, tick `-initialize-cloudkit-schema`, and run on a device signed in to iCloud. This creates every record type and field in the Development schema, including ones the app hasn't saved a value in yet. Wait for "CloudKit schema initialized" in the console (or the reason it failed), then untick the argument.
3. In the CloudKit Console, open `iCloud.Lexi`, Development, Schema, Record Types, and check that each `CD_` type has a `CD_` field for every field of its model in `CloudKitSchemaTests.frozenFields` (all but the to-many `Deck.cards`).
4. Choose Deploy Schema Changes to deploy it to Production, **before** the build that needs it goes out.

### Testing sync by hand

Unit tests cover the merge rules, but CloudKit itself needs real devices (or a device and a simulator) signed in to the same iCloud account, running a Debug build:

- Create decks, cards and a recording on one; they appear on the other.
- Turn on airplane mode on both, edit different cards (and a review of the *same* card) on each, then reconnect: both reviews count, nothing is lost.
- Delete a deck on one while adding a card to it on the other: the card goes with the deck.
- Install on a second device with existing iCloud data: one starting deck, one set of settings, and the active deck is the one from the first device.
- Airplane mode shows "Waiting for connection" in Settings; signing out of iCloud shows "Sync unavailable" and the app keeps working.
- The console shows each import and export (subsystem `net.skyspa.Lexi`, category `sync`).
