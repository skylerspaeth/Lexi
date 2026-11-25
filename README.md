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
