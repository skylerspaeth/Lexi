# Voice models and licenses

Lexi generates pronunciation audio on your device, with voice models you download on demand. This page lists which model speaks each language, under what license, and the credits for the other software Lexi is built on.

## Language support

The features that depend on a deck's language. Everything else in Lexi works with any language, even if it's not listed below.

| Language | Voice model (pronunciation audio) |
| --- | --- |
| Albanian | Piper (CC0) |
| Arabic | Supertonic (OpenRAIL-M) |
| Chinese (Mandarin) | Kokoro (Apache 2.0) |
| Dutch | Supertonic (OpenRAIL-M) |
| English | Kokoro (Apache 2.0) by default, or Supertonic (OpenRAIL-M) |
| French | Supertonic (OpenRAIL-M) |
| German | Supertonic (OpenRAIL-M) |
| Hindi | Supertonic (OpenRAIL-M) |
| Hungarian | Supertonic (OpenRAIL-M) |
| Italian | Supertonic (OpenRAIL-M) |
| Japanese | Supertonic (OpenRAIL-M) |
| Korean | Supertonic (OpenRAIL-M) |
| Norwegian (Bokmål) | Piper (CC0) |
| Portuguese | Supertonic (OpenRAIL-M) |
| Russian | Supertonic (OpenRAIL-M) |
| Spanish | Supertonic (OpenRAIL-M) |
| Swedish | Supertonic (OpenRAIL-M) |
| Turkish | Supertonic (OpenRAIL-M) |

Models are mirrored, unchanged apart from being repacked as `.zip` files with their license text, in [Lexi-VoiceModels](https://github.com/skylerspaeth/Lexi-VoiceModels), whose release notes say where each comes from.

## Generated audio

Audio made this way is computer-generated and can mispronounce words. Lexi marks it as generated in the app and in deck exports, and it should never be presented as a human recording.

The Supertonic model is released under the [BigScience OpenRAIL-M license](https://huggingface.co/Supertone/supertonic-3/blob/main/LICENSE) ([model page](https://huggingface.co/Supertone/supertonic-3)). It allows free use, including redistribution, on the condition that its use restrictions are passed on. By using Lexi's generated audio, you agree not to use it to:

- impersonate a person or make a deepfake, or pass generated speech off as a real recording;
- give medical advice or diagnoses;
- defame or harass anyone, or break the law.

The license text has the full list.

## Credits

Lexi is free software under the [GNU General Public License v3.0](https://github.com/skylerspaeth/Lexi/blob/master/LICENSE), and its [source code](https://github.com/skylerspaeth/Lexi) is public. It is built on:

| Software | License | Used for |
| --- | --- | --- |
| [sherpa-onnx](https://github.com/k2-fsa/sherpa-onnx) | Apache 2.0 | Running the voice models |
| [espeak-ng](https://github.com/espeak-ng/espeak-ng) | GPL-3.0 | Piper voices' pronunciation rules (built into sherpa-onnx) |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) | MIT | Running the models |
| [swift-fsrs](https://github.com/open-spaced-repetition/swift-fsrs) | MIT | Scheduling reviews |
| [ZIPFoundation](https://github.com/weichsel/ZIPFoundation) | MIT | Reading and writing deck files |

[Back to Lexi](./)
