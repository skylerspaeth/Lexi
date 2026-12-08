# Lexi

Lexi is a spaced repetition flashcard app that helps language learners build and retain vocabulary.

There are no premade courses and no guessing at your level. Instead, when you come across a new word while listening to a podcast, watching a video, or chatting with a native speaker, add it in seconds and it becomes part of your practice.

Spaced repetition means each card comes back just as you're likely to start forgetting it. Words you struggle with show up often, and words you know well wait longer. Lexi schedules your reviews with FSRS, a modern spaced repetition algorithm.

- **Hear your words:** record a card's pronunciation to play when it's shown, or generate it on your device in 18 languages
- **Learn anywhere:** add and practice cards without an internet connection, and they'll sync to iCloud when you're back online
- **Share with friends:** export a deck and send it to anyone else who uses Lexi
- **Add cards in bulk:** use Lexi's free AI skill to turn handwritten notes, study materials and more into cards
- **Stay focused:** a clean interface with no ads
- **Keep it private:** no account, and your cards stay on your devices and in your own iCloud unless you choose to share them

Download Lexi and start learning languages (or anything else) faster today!

<p>
  <img src="docs/screenshots/home.png" alt="Home screen" width="19%">
  <img src="docs/screenshots/add-card.png" alt="Adding a card" width="19%">
  <img src="docs/screenshots/generate-audio.png" alt="Generating pronunciation audio" width="19%">
  <img src="docs/screenshots/practice.png" alt="Practicing a card" width="19%">
  <img src="docs/screenshots/cards.png" alt="Card list" width="19%">
</p>

## Language Support

The features that depend on a deck's language, and the voice model and license for each language, are on the [Voice models and licenses](docs/voices.md) page (published at https://lexi.skyspa.net/voices).

## Voice models

Lexi generates pronunciation audio on-device with [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx).

Voice models are downloaded on demand from [Lexi-VoiceModels](https://github.com/skylerspaeth/Lexi-VoiceModels) ([releases](https://github.com/skylerspaeth/Lexi-VoiceModels/releases)), Lexi's own static mirror. The upstream archives are `.tar.bz2`, which iOS can't natively unpack, so each model is repacked as a `.zip` with its license text added, and Lexi needs no backend to serve them. This avoids extra dependencies: zips are unpacked with ZIPFoundation, which Lexi already uses for deck import and export, instead of adding a bzip2 and tar reader.

Supertonic is preferred wherever it speaks a language. Piper and Kokoro cover only what it lacks, plus Kokoro's two English voices, which sound better. See `VoicePack.catalog` in `Lexi/Speech/VoicePack.swift` for the exact voices.

## Practice

Which card comes next, how new cards are brought in, and why: see [How practice works](PRACTICE.md).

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
- Reinstall, or install on a second device, with existing iCloud data: welcome, then by itself "Getting Your Decks", then the decks, with no extra one, one set of settings, and the same active deck.
- Delete every deck, let that sync, and reinstall: it ends in setup, never stuck.
- First launch signed in with no data, signed out, and in airplane mode: welcome at once, and Get Started opens the wizard without a pause.
- Tap Get Started on a slow connection before iCloud answers: an alert offers the decks, and both choices work.
- Make a deck while signed out, then sign in: it uploads and sits beside the account's decks.
- The `sync` log says how long iCloud took to say whether it holds data.
- Airplane mode shows "Waiting for connection" in Settings; signing out of iCloud shows "Sync unavailable" and the app keeps working.
- The console shows each import and export (subsystem `net.skyspa.Lexi`, category `sync`).

## License

Lexi is licensed under the [GNU General Public License v3.0](LICENSE). The name "Lexi" and the app icon are not covered by the license.
