# Lexi — Project Steering File

## 1. Product Overview

Lexi is a native Apple-platform spaced-repetition application primarily designed for **language learning**.

The core use case is:

> When a user encounters a new word or phrase in the real world, they should be able to quickly open Lexi, add it to their currently active deck, and later practice it using spaced repetition.

Lexi does **not** attempt to provide built-in language courses or pre-made learning curricula.

The user controls what they are currently learning through their own decks and cards.

The core product loop is:

```text
Encounter a new word in real life
        ↓
Quickly add it to Lexi
        ↓
It enters the active deck
        ↓
Practice when due
        ↓
Rate recall
        ↓
FSRS schedules the next review
        ↓
Repeat
```

---

# 2. Platform and Technology

## Platform

Lexi is an **Apple-platform application**.

Initial priority:

- iPhone/iOS

Future expansion:

- iPad
- macOS menu bar-based app

We have no intention to create a web/Android/Windows version in the future.

## UI Framework

Use:

- Swift
- SwiftUI

The app should use modern, idiomatic SwiftUI rather than UIKit-heavy architecture unless UIKit is genuinely necessary for a specific system integration.

## Persistence

Use:

- SwiftData

SwiftData is the application's primary local persistence system.

## Sync

Use:

- CloudKit private database, synchronized through the user's iCloud account

CloudKit is an optional synchronization mechanism, not an authentication system.

## Project Structure

The application should remain reasonably modular, with separation between:

- App
- Features
  - Home
  - Add Word
  - Practice
  - Decks
  - Settings
- Models
- Persistence
- Scheduling
- Sync
- Assets
- DesignSystem

Avoid unnecessary abstraction or architecture for its own sake.

---

# 3. No Application Backend or Account System

Lexi should not require a centralized application backend for its core functionality.

There should be:

- no Lexi account
- no username/password system
- no sign-in screen
- no Sign in with Apple
- no centralized user database
- no application-managed credentials
- no Firebase/Supabase/PocketBase dependency
- no centralized storage of users' decks or review history

The app should work entirely locally.

User data is stored locally and may optionally synchronize through the user's private iCloud/CloudKit storage.

iCloud is **not authentication**.

The application should never treat possession of an iCloud account as an application-specific identity that requires a Lexi login flow.

---

# 4. Offline-First Behavior

Lexi must be fully functional without an internet connection.

The following must work offline:

- creating decks
- editing decks
- switching decks
- adding cards
- practicing cards
- recording audio
- attaching images
- reviewing cards
- scheduling cards
- viewing review history
- exporting data

Changes should be written locally immediately.

If iCloud synchronization is available, changes should synchronize opportunistically.

If iCloud is:

- unavailable
- disabled
- offline
- temporarily failing
- waiting for connectivity

the application should continue functioning normally.

Synchronization should resume when possible.

The user should not be blocked from using Lexi because synchronization is unavailable.

---

# 5. iCloud / CloudKit Sync

Sync is intended to use:

- SwiftData
- CloudKit
- the CloudKit private database associated with the user's iCloud account

iCloud synchronization should be automatic and require no Lexi-specific setup or configuration from the user. When the user is signed into iCloud and CloudKit is available, synchronization should be enabled by default and operate transparently in the background.

Lexi should not use iCloud Drive as a user-facing file-storage or folder-based synchronization mechanism. Users should not be asked to choose a storage location, create a Lexi folder, or manage Lexi's synchronized data as files in iCloud Drive.

Lexi should not require a Lexi account, sign-in flow, or separate authentication UI for iCloud synchronization.

Local operation must remain fully functional when iCloud or CloudKit is unavailable. Synchronization should resume automatically when it becomes available again.

Lexi does not need to provide a user-facing setting to disable iCloud synchronization. The absence of iCloud availability should be handled as a synchronization state rather than as a requirement to configure the app.

Settings should make synchronization status transparent.

Possible statuses include:

- Up to date
- Syncing
- Waiting for connection
- Sync unavailable
- Sync error

Do not create an unnecessary authentication or account-management UI around this.

## How sync is implemented

- **SwiftData's own CloudKit mirroring** to the private database of `LexiModelContainer.cloudKitContainerID` (`iCloud.Lexi`, which can never change once the app ships). Not CKSyncEngine (decided 2026-11-23): the mirroring is the supported way to pair SwiftData with CloudKit, and a custom engine would be a much larger piece of code to own.
- **Two apps (decided 2026-11-26):** Debug builds (Xcode's Run, Test and Profile) are **Lexi Dev** (`net.skyspa.Lexi.dev`) and use CloudKit's Development environment; Release builds (TestFlight, App Store) are **Lexi** (`net.skyspa.Lexi`) and use Production. They install side by side, so testing never touches the data in daily use. Both use the same container and code; how a build is signed picks the environment. Profile uses Debug so it can't replace Lexi. `AppIconDev.icon` is a copy of `AppIcon.icon` with orange background colors only. The glass fades the brain toward the bottom, so a lighter bottom color costs contrast there. Copy design changes to it by hand.
- **The CloudKit production schema only ever grows.** Fields can't be removed, renamed or retyped once it is deployed, and a build that saves a field production lacks stops syncing. `CloudKitSchemaTests` enforces the rules CloudKit sets for models (every attribute optional or defaulted, relationships optional with inverses, nothing unique, no `.deny`) and keeps a frozen list of every stored field (`frozenFields`): a new field fails until it is added there, which is the prompt to follow the README's "CloudKit schema" steps. Never edit a listed field.
- **Status** (Settings): `SyncMonitor` collects Core Data's CloudKit events (`NSPersistentCloudKitContainer.eventChangedNotification`, the only status source SwiftData leaves us), the iCloud account and the network into a `SyncState`, whose `status` is what Settings shows. There is no switch; signed out is a status.
- **After other devices' changes merge in** (every finished import, and when the app returns to the foreground), `SyncReconciler` repairs what the mirroring can't: it keeps one `AppSettings` and one `ReviewState` per card (the oldest, by `createdAt` and `id`, so every device chooses the same; the surviving settings take as active the most recently activated of the decks any of the rows named, so a deck set up before the account's settings arrived stays active), tombstones anything live under a deleted deck or card, keeps only the newest recording per card, and rebuilds a card's `ReviewState` by replaying its events (`ReviewReplayService`) when they hold more reviews than the state does. It changes only what needs it, never hard-deletes user content, and a second pass changes nothing. Only what other devices send can need repair, so a pass first asks the store's history whether anything not saved by Lexi itself (`SyncReconciler.localAuthor`, set on the main context and the deck import's) has arrived since the last complete pass, and otherwise does nothing; a save with no author counts as arrived, so a missing author only costs an extra pass. When something has, the whole store is read off the main thread and the main context makes only the repairs found, re-checking each: a rebuilt state is applied only if the state hasn't changed since it was read, since a background save would silently overwrite a rating made meanwhile, and a pass that skipped one isn't remembered as complete, so the next one runs. Measured on the simulator with 50,000 cards: under 40 ms on the main thread, and a few milliseconds in all when nothing arrived. A parent that hasn't arrived yet is never treated as deleted.
- **No deck is ever created automatically**, so a device that starts empty never adds a second one beside the account's. It shows the welcome screen at once (§9) while `CloudDataCheck` asks CloudKit whether the account already holds data: one `recordZoneChanges` request on the mirroring's zone, `com.apple.coredata.cloudkit.zone`, fetching no contents, that stops at the first deck, card or review record. The mirroring's events can't answer this, since a finished import doesn't mean nothing more is coming. It relies on Core Data's names (that zone, and `CD_` plus the model name for record types), runs only when the store holds no decks at all (deleted ones count) and the account is available, and is not retried: if it fails, the decks still arrive by the normal sync. Nothing ever waits for its answer.
- **Limits we accept** (the framework has no hook for them): the same record edited on two devices at once is resolved by CloudKit keeping one whole record, not field by field (reviews are unaffected, since they are append-only and replayed); and when the user signs out of iCloud or turns it off for Lexi, Apple removes the synced copy from the device until they sign back in (Settings says so). Unsynced changes at that moment are lost.

---

# 6. Privacy

User data should remain private to the user.

CloudKit synchronization should use the user's private CloudKit database associated with their iCloud account. Lexi should not maintain a centralized copy of user data on its own servers.

Data includes:

- decks
- cards
- review history
- scheduling state
- audio recordings
- images
- application settings
- other user-created learning material

The application should not maintain a centralized database of this information.

Privacy should naturally follow from:

```text
Local device storage
+
User's private iCloud/CloudKit storage
```

No analytics or centralized behavioral database should be introduced unless explicitly decided later.

---

# 7. Data Model

Use stable UUIDs for all significant persisted entities.

At minimum:

- Deck
- Card
- CardAsset
- ReviewEvent
- ReviewState

Stable identifiers are important for:

- synchronization
- merging offline changes
- export/import
- asset references
- review-event replay

## Deck

A deck should have at least:

- stable UUID
- name
- emoji
- createdAt
- updatedAt
- deletedAt where appropriate

Each deck can contain cards.

The currently active deck should also be persisted so the application can reopen to the user's last-used deck.

## Card

A card should have at least:

- stable UUID
- deck relationship
- front text
- optional back/translation text
- createdAt
- updatedAt
- deletedAt where appropriate

Cards may optionally contain assets such as:

- audio
- images

These should not be treated as disposable UI attachments.

They are first-class user data.

---

# 8. Dynamic Language Labels

Do not hardcode English-specific concepts into the data model or UI architecture.

The application should use dynamic/localizable label slots rather than assuming static English-language labels are universally appropriate.

This allows Lexi to support other interface languages and potentially different learning configurations in the future.

The data model should therefore distinguish the semantic role of a field from the literal English label displayed to the user.

---

# 9. Decks

Decks are user-created collections of learning cards.

Each deck has:

- a name
- an emoji

The emoji represents the currently active deck in the application's navigation UI.

The app should default to the user's last-used deck.

The active deck can be changed from the navigation interface, similar conceptually to switching between courses in Duolingo.

The deck switcher should remain easy to access without taking over the interface.

The switcher is a **system `Menu`** (`DeckSwitcherButton`), deliberately not a custom panel: only a system control gets the real Liquid Glass open, stretch and morph. Do not rebuild it from scratch. It lists the five most recently active decks (the active one first, checked; `LexiDataService.decksByRecentActivity`) under "Recent Decks", then two buttons in a `ControlGroup`: **All Decks** (the searchable list of every deck, where a tap switches deck and the info button opens its settings) and **Edit Deck** (the active deck's settings). The decks are `Toggle`s, not buttons with a hand-drawn checkmark: as a real selection state the system reserves the checkmark column on every row, which keeps the emoji aligned. The `ControlGroup` keeps the two actions out of that column.

## First launch and new decks

The goal is that **nobody waits unless it is out of our control** (decided 2026-11-29). What fills the app is `RootScreen`, a pure function that `ContentView` feeds: the tabs need a live deck, and without one there is the deck wizard (or the download screen).

- A device with no decks shows the **welcome page** at once, offline or not. **Get Started** opens the wizard without waiting for iCloud (§5), so a new user never sees a downloading screen.
- Wherever the wizard fills the app (first launch, or after the last deck is gone), its first question has **Import Existing Deck** at the bottom, for someone who was sent one or kept a file (moved off the welcome page 2026-11-30: importing is an alternative to making a deck). The New Deck sheet doesn't, since the Decks screen has its own import button.
- If iCloud answers that there is data, or a deck arrives, before the user passes welcome, the app moves by itself: to **Getting Your Decks** (`FetchingDecksView`) while they download, then to the tabs. It ends when a download that brought decks is over, or offline, or with **Set Up Without Waiting**, so nobody can get stuck.
- Once the user is past the wizard's first page nothing moves them without asking: found or arrived decks raise an alert, "Existing Decks Found in iCloud", with **Skip Setup** or **Keep Creating Deck** (and a line saying what each does). Decks that arrive after setup just appear in the deck switcher.
- Deleting the last deck, or launching with only deleted ones, shows the wizard without the welcome page.
- The **deck wizard** (`DeckWizardView`, its answers in `DeckDraft`) is also the New Deck sheet, one question a page: a language or something else (two large icon buttons, `bubble.left.and.bubble.right.fill` and `books.vertical.fill`); for a language, which (every language with a voice, or Other); the language's features as switches, each of which can be changed later in the deck's settings; and last the name and emoji, with **Create** (earlier pages that need a button say **Next**). Its pages **show no navigation bar titles** (decided 2026-11-29): each has its own large heading, a title with a question or note under it where there is one, and the bar holds only buttons. Each page still has a navigation title, hidden with `toolbar(removing: .title)`, so the Back button's long-press menu isn't blank. The language list has the system search field at the bottom, matching each language's name in the user's language and in its own; **Other** (an ellipsis in the list, 🌎 as the deck's emoji) ends the full list and is offered when a search finds nothing. The features page says features can be changed later (and, for a language, that they vary by language), and the audio switch warns that voices are computer-generated and may mispronounce. Today the only feature is pronunciation audio (§12), on by default; each voice's row shows its download size (so the note under the switch doesn't; the import sheet, with no rows, does), and the chosen one says it downloads after the deck is created: the wizard downloads nothing. Other has no features page. Something else's has the same switch and a voice section with a language picker, since the deck's language is only guessed: it is preset to the user's first preferred language (`Locale.preferredLanguages`, not the language Lexi is shown in) with the switch on, or None with the switch off if there is no voice for that language.
- A language's deck starts with its plain name and a flag. English, Spanish and Portuguese take the flag on the user's side of the Atlantic, from the iPhone's Region setting (unknown counts as the Americas); Arabic takes 🇸🇦; others the system's likely region. Other starts with 🌎, something else with 📚. These are only defaults.
- Nothing about the wizard's answers is stored beyond the deck's name, emoji and voice.

---

# 10. Home Screen

When the user launches Lexi, the two most important actions should be immediately visible:

1. **Add Word**
2. **Practice**

These are the two primary product actions.

They are neutral glass buttons (`HomeActionButton`) with an accent icon, and Practice's icon sits in a solid accent circle (decided 2026-12-01). The stat tiles are the home screen's color and its visual feature, so no button gets a colored surface: a filled button or a tinted wash was tried and competed with them, and a taller Practice button was rejected. Adding is also one tap away on the center tab, which stays, so adding is reachable from anywhere; Practice starts from Home.

**Stat tile style** (`HomeTileStyle`, Settings → Home Screen → Tile Style, decided 2026-12-02): the tiles can be the original bright glass gradients or one of three neutral looks on bare glass (a colored icon; a colored icon and text; the icon on a gradient badge). Every style is glass, so it matches the Add Card and Practice rows; a flat card color with the rows made flat too was tried and the owner preferred glass throughout. White text on the glass tiles measures about 2:1 once rendered (Apple asks for 3:1 to 4.5:1), and darker text on them was tried and judged worse, so the neutral styles are the accessible choice, not a change to the default. The picker is swipeable pages (system page dots), each showing the user's own tiles at real size; nothing changes until **Use This Style**. The choice is `AppSettings.homeTileStyle`, so it syncs and the field needs the CloudKit schema deployed before a release (§5).

The active deck should also be apparent from the navigation area.

---

# 11. Add Word

Adding a new word should be one of the fastest operations in the application.

The default destination should be the currently active deck.

The user should be able to quickly enter:

- front text
- translation/back text
- optional notes if the card model supports them

The flow should avoid unnecessary configuration screens.

Do not turn adding a card into a complicated multi-step wizard.

Additional media can be added when useful without making the basic capture path cumbersome.

---

# 12. Audio

Users should be able to record how a word or phrase is pronounced in the target language.

Audio recordings are first-class user data.

Requirements:

- available offline
- persisted locally
- synchronized through private iCloud/CloudKit
- included in deck export/import when the user chooses to include audio

Do not treat audio as merely temporary UI state.

Audio implementation details should be chosen based on the requirements rather than unnecessarily prescribed in the architecture.

## Generated audio (text-to-speech)

A card with no recording can get a pronunciation clip generated from its text. The clip must be good enough to actually teach a word or phrase, which is a hard quality bar.

### Neural voices only

- **Never use Apple's system voices** (`AVSpeechSynthesizer`), not even as a fallback for a language with no neural voice. They were judged not remotely good enough. If a language has no neural voice, generating audio is simply unavailable for it.
- Apple's Siri voices are not exposed to third-party apps, so they cannot be used.
- Cloud text-to-speech services are ruled out: they need a backend or an extractable API key, send the user's text to a third party, and break §3, §4 and §6.
- The engine is **sherpa-onnx** (Apache-2.0, SwiftPM, pinned) running **Piper** voices, in `Lexi/Speech/`. Use its **`sherpa-onnx-shared`** product (dynamic frameworks, `import SherpaOnnxShared`), never the static `sherpa-onnx` one: Xcode embeds a static xcframework as a "codeless" framework with a stub binary whose iOS version (27.0 for `onnxruntime`) disagrees with the framework's `Info.plist` (13.0), and App Store Connect rejects the build (ITMS-90208). Piper relies on espeak-ng (GPL-3), which is compiled into sherpa-onnx's framework, so Lexi itself is GPL-3.0 (`LICENSE`, decided 2026-12-05). The name "Lexi" and the app icon are not covered by it. GPL apps on the App Store carry a known risk (a copyright holder of GPL code may object to the App Store's terms, as happened to VLC in 2011).
- Voice packs are **not bundled**. Each is a 65–345 MB zip downloaded from Lexi's own GitHub release mirror (the static-hosting approach of §15, no Lexi backend; see below), unpacked into Application Support, excluded from backup, and never synced or exported. They are redownloadable.
- **A pack is installed only while a live (non-deleted) deck references it**, and deleted as soon as none does. `ContentView` reconciles `VoicePackStore` against the decks whenever a deck's voice changes, a deck is created, imported, synced in or deleted, and on returning to the foreground (which retries failed downloads). Nothing else installs or deletes packs. Settings → Voice Models lists what is installed and which decks need each (each deck links to its edit page); it has no delete buttons, because deleting a model means unsetting it in the decks. A voice chosen in the deck wizard, default or not, starts downloading when the deck is created, never before.
- Downloads use a **background `URLSession`** (`VoicePackDownloader`), so they continue when the user leaves the screen or the app, and the system relaunches the app (via the `AppDelegate` in `LexiApp.swift`) to report a finished one. `VoicePackStore.shared` must therefore exist at launch. A finished archive is staged in Application Support, unpacked by the store, and any staged archive left by a suspended app is unpacked at the next launch. Nothing may be deleted before the decks have been reconciled once. **Swiping the app away cancels its downloads**; iOS reports that, with resume data, only when the app next runs, usually just after a new download has been started. The downloader reports it as `Interrupted`, and the store restarts from the resume data in place of whatever was started meanwhile. A resumed download that fails (the host's temporary link expires after about an hour) starts over once. Only one task per pack may exist (`start` checks the session's tasks). Home's download banner (decided 2026-11-30) says when a download can't get anywhere, offline (at once) or with no data for 15 seconds (the server out of reach), and offers **Dismiss**, which only hides it until it receives data again or the app is relaunched: the task stays with the system, which fetches it once it can, even with the app closed. Nothing is cancelled or rescheduled by Lexi. Home slides to make room as a banner comes or goes, with SwiftUI's default animation.
- **Lexi hosts the packs itself, as zips (decided 2026-11-04).** sherpa-onnx's archives are `.tar.bz2`, which iOS cannot unpack, and reading them needed a C module map (`libbz2`) and a hand-written tar parser. Instead each pack is mirrored as a `.zip` (unpacked by ZIPFoundation, via `DeckArchive.unzip`) in a single release of a separate GitHub repository, **Lexi-VoiceModels** (`VoicePack.mirrorBaseURL`), still static hosting with no Lexi backend. The model files are unchanged; the zip adds the license text sherpa-onnx's archive lacks (Supertonic's OpenRAIL-M `LICENSE-model`; its bundled `LICENSE` is the MIT license of its sample code). The release's `CREDITS.md` (also its description) says where each model comes from and under what terms, and `manifest.json` records the upstream sha256 each zip was made from. `mirror.py` in the Lexi-VoiceModels repository (a clone of it is expected at `~/Git/Lexi-VoiceModels`) does all of it, so none of that code lives in this repo: `--check` reports models that are missing or outdated (upstream sha256 differs), and without `--check` it repacks them and prints the `gh` command to publish. The models to mirror are listed in that repo's `models.txt`, which is **not** read from `VoicePack.swift`, so when a voice with a new model is added to the catalog, add the model to `models.txt` and run `mirror.py` there before shipping (an app that asks for a model the mirror lacks fails to download it). Also run it when `--check` reports a change. **Never delete anything from the mirror**, because older builds still download the models they shipped with. The mirror makes Lexi a distributor of these models, so a model's license must be checked (including what its archive omits) before it is mirrored, and the non-commercial rule above applies to the mirror too.
- **Sources:** voices come only from sherpa-onnx's own `tts-models` release, and only ones that are also in the standard Piper voice library (`rhasspy/piper-voices`), where each voice's `MODEL_CARD` states its license. Community-trained packs that sherpa-onnx also hosts (`miro`, `dii`, the Arabic `SA_*`, `glados`) are not used.
- **Catalog rule:** for each language, only the voices of the best quality tier (x_low < low < medium < high) that has any usable voice. A voice is usable only if its card states CC0, public domain, Unlicense, MIT, Apache or CC BY. Anything non-commercial (NC), share-alike (SA), copyleft (AGPL), unknown, "see URL" with no resolvable license, or missing a card is out, as are novelty voices. Supertonic was dropped because it is unmaintained, and Meta MMS (Russian) and the KSS-based Korean voice are non-commercial. Each catalog entry records its license, which Settings → Voice Models shows (the deck voice picker does not, to keep its rows on one line), since CC BY needs credit. Verify a voice's license before adding it, and render its sample clip to check it actually works with this engine: Ukrainian's medium `ukrainian_tts` uses character "text" phonemes instead of espeak, which sherpa-onnx turns into 0.2 s of noise, so Ukrainian uses the x_low `lada`. A voice whose pack has `lexicon.txt` instead of `espeak-ng-data` (Mandarin) is supported by `SherpaEngine`. espeak-ng keeps its data folder in a process global, so every voice reads one shared copy (`EspeakData`, made from the first pack used), never its own pack's, which may be deleted.
- **Non-commercial exception (decided 2026-10-27):** the license rule above exists to keep Lexi free to monetize. The owner has decided Lexi will not be monetized for now, but it will be published on the App Store, so publishing counts as distribution. A voice that is otherwise the best available for a language (Russian above all, which must have first-class support) may be added even if its license is non-commercial (NC), but only when the license is **known and read**, and permits free redistribution of the model and of clips rendered with it (a `-ND` license is a problem, since a Piper voice is a fine-tuned derivative). **A voice whose license is unknown may not ship**, however good it sounds. Each NC voice must be marked in the catalog as `nonCommercial`, so it can be found and dropped in one pass. **Before Lexi is ever monetized (paid app, subscription, ads, in-app purchases), remove every voice marked non-commercial**, and revisit §12's closed-source note. Share-alike and copyleft voices are still excluded. Open item: Russian `irina` (RHVoice data; its Piper card says "Unknown", while distro packages of the original disagree: CC-BY-SA-4.0 or GPL-3.0) is not in the catalog until its real license is confirmed from RHVoice.
- **Two model families** are supported (`VoicePack.Family`): Piper (one voice per model) and **Kokoro-82M** (`kokoro-multi-lang-v1_0`, Apache 2.0, a 345 MB model holding many voices; its Mandarin voices and two English ones, `af_heart` and `am_michael`, are in the catalog). More families are welcome when they genuinely add languages at good quality. Each needs its own config builder in `SherpaEngine`, but shares the downloader, store and picker.
- **Third family: Supertonic 3** (`sherpa-onnx-supertonic-3-tts-int8-2026-05-11`, 124 MB, 44.1 kHz, 31 languages, ten speakers: F1-F5 are speakers 0-4 and female, M1-M5 are 5-9 and male, gender measured by pitch). It is the source for Russian, Korean, Arabic and Turkish. Any speaker reads any language, so a catalog voice is a speaker plus a language (`supertonic("ru", "F1")`, id `<model>-F1-ru`), and the language is sent with each request (`extra: {"lang": …}`), so one load serves every language. It reads characters (no espeak-ng or lexicon) and runs 16 denoising steps (see "Quality is maximal"). Only the int8 build exists in the release, and it was measured to be as good as full precision. Its license is **BigScience OpenRAIL-M (decided 2026-10-30)**: royalty-free, no non-commercial or share-alike clause, so it is allowed, but it carries use restrictions (Attachment A: no impersonation/deepfakes, no medical advice, no defamation, and, importantly, **machine-generated content must be disclosed as such**). Therefore generated audio must always stay marked as generated (`isGenerated`, the sparkles marker, the export flag) and never be presented as a human recording. Lexi hosts a copy of the model in its mirror (see above), so the license text ships with it, and the license must also be shown to users (Voice Models page shows "Supertonic (OpenRAIL-M)") and its use restrictions should be passed on in any terms of use Lexi publishes.
- **Engine priority (decided 2026-10-31):** where several engines speak a language, **only Supertonic's voices are kept**, since the owner judged them better in nearly every case. Piper and Kokoro stay only for what Supertonic lacks: Norwegian and Albanian (Piper `talesyntese`, `edon`) and Mandarin (Kokoro). **Never remove those**. English is the exception to the rule (decided 2026-11-17): the owner judged Supertonic's English the weak spot and Kokoro's `af_heart` and `am_michael` better by ear, so they are listed first (English's default), with Supertonic's still offered after them. Supertonic's Dutch is unspecified and assumed to be the Netherlands'; the Belgian Piper voices were dropped. Regional variants (US/UK English, Brazilian Portuguese) are therefore gone, and a Supertonic language has one code. Sample clips are three sentences (a greeting, the name, the rest) with a 0.225 s pause between each (`SAMPLE_PAUSE`), rendered one sentence at a time like the app does.
- **Languages to add later (not yet in the catalog; the owner wants them eventually):** all from Supertonic 3, which already ships in the downloaded model, so each needs only a catalog entry (F1/M1 are the convention) plus the language's introduction in `scripts/generate-voice-samples.py` and a listening test: Bulgarian `bg`, Croatian `hr`, Czech `cs`, Danish `da`, Estonian `et`, Finnish `fi`, Greek `el`, Indonesian `id`, Latvian `lv`, Lithuanian `lt`, Polish `pl`, Romanian `ro`, Slovak `sk`, Slovenian `sl`, Ukrainian `uk`, Vietnamese `vi`. Supertonic also has Norwegian-adjacent coverage only through Danish and Swedish, not Norwegian, Albanian or Mandarin. Piper (`rhasspy/piper-voices` via sherpa-onnx's `tts-models` release) has voices for several of these too, subject to the catalog license rule, and could be a second option.
- **Licence line:** Settings → Voice Models heads each section with the model's name ("Piper", "Kokoro", "Supertonic", never translated) and its License row shows only the license ("CC0", "Apache 2.0", "OpenRAIL-M").
- **A voice is not a model.** `VoicePack.id` names the voice (stored on decks, exported, and the name of its sample clip); `VoicePack.modelID` names the archive that is downloaded and installed, and the store, downloader and Voice Models page work in terms of the model. Several Kokoro voices share one model, so it is installed once and removed only when no deck uses any of its voices. A Kokoro voice is picked by `speakerID` (the model's own table, see its `id2speaker` metadata). sherpa-onnx has no "en-gb" Kokoro language: British voices use "en-us" with the British lexicon.
- `docs/voices.md`'s "Language support" table lists each language's model and license (README links to it; Settings → About links to the published page): update it with the catalog.
- The catalog holds only voices whose bundled sample passed a listening test. A voice whose sample the owner deleted is dropped from `VoicePack.catalog` (the unit tests require a sample for every catalog voice). Kokoro voices vary a lot in quality by language; judge each by ear. As of 2026-10-30 Russian (Supertonic F1/M1, which the owner judged great), Korean, Arabic and Turkish (Supertonic F1/M1) are in the catalog; the owner listened to the Korean, Arabic and Turkish samples (both genders, in the TestFlight build) on 2026-12-07 and judged them all great. The Piper `denis` and `dmitri` Russian samples were rejected, and `irina` stays out until its license is confirmed. Other candidates rejected for Russian: Vosk TTS (needs its own runtime), `utrobinmv` and `vits2_ru_natasha` (16 kHz / stress marks / unknown dataset license, no sherpa-onnx support), Piper `ruslan` and Silero (share-alike / non-commercial datasets).
- The smaller int8 and fp16 packs exist but were not adopted, to avoid any quality loss.

### How it behaves

- **Never forced (decided 2026-11-30):** every way of making a deck shows a switch to do without a generated voice before the deck exists (the wizard's features page and the import sheet), saying that the voice is computer-generated. The switch starts on wherever there is a voice to offer.
- Generation happens **only at card creation or edit time**, never at practice time. It is the **Generate** (`sparkles`) item in the Add Audio menu, opening a modal: a "Text to Say" section with a **Source** dropdown (any of the card's fields, or custom text) filling an editable text box, a Speed slider (starting at the deck's default speed), and the same waveform, playback and trim rows the recorder uses (`AudioTrimRows`). Saving attaches the clip like any other. The menu item is greyed out, with the reason under it, while the deck has no voice or its model isn't on the device (decided 2026-11-30), so the modal has nothing to say about downloads.
- The voice is a **deck setting**: `Deck.voiceLanguageCode` (a base code like `"ru"`) plus `Deck.voiceID` (a `VoicePack.id`; nil means no voice chosen yet, which resolves to the language's default, `VoicePack.defaultPack`: the first voice listed for it, so choosing a language always selects a voice, which the deck then downloads. **Planned:** the owner will rank a "first class" voice per language by ear; that ranking belongs in `defaultPack` alone, so keep every fallback going through it), chosen in the deck wizard and the deck's edit page, labelled as optional and as being for generating audio. Picking a language lists its voices, each with a play button (`VoiceSamplePlayer`) for a **pre-rendered sample clip bundled in the app** (`Lexi/Speech/Samples/<voice id>.m4a`, in which the voice introduces itself in its language: its name, that it is a female or male voice, and that it looks forward to starting, with the grammar of its gender; names in other scripts are spelled natively in `NATIVE_NAMES`), so voices can be compared without downloading any. In deck settings, choosing a voice downloads it, and its row shows the progress.
- **Sample clips are generated, not hand-made:** `scripts/generate-voice-samples.py` reads the catalog from `VoicePack.swift`, downloads each model, renders the introduction with the same engine settings as the app, and writes the AAC clip (one process per voice, because espeak-ng keeps its data folder in a process global). Re-run it whenever a voice is added or a sentence changes; the unit tests fail if a catalog voice has no clip.
- The only difference between generated and recorded audio is `CardAsset.isGenerated`, so cards can be filtered by which they have. The card filter does not offer this yet.
- **Provenance (to implement):** when generated audio is attached to a card, the card's asset must also record which model produced it, in its metadata: the voice ID (`VoicePack.id`), the speaker, the engine/model family, the voice's license, and the setting used (speed). This keeps a clip traceable if a voice is later dropped for licensing, lets credit be shown for CC BY voices, and is included in deck export/import (a spec-version change, so §35's validator rules apply). Recorded audio has none of this.

### Quality is maximal (decided 2026-10-31)

Generated audio and the bundled samples are made at the highest quality the model allows, up to the point where a difference can no longer be heard (phone speakers and human ears set that point), because a clip is generated once and kept, so time and size are not a concern below it. Concretely: Supertonic runs **16 denoising steps** (`SherpaEngine.supertonicSteps`, mirrored in the sample script); Piper and Kokoro use their full-precision models and the best tier; noise scales stay 0.0; silence around each sentence is trimmed at **-46 dB** (never audible speech); a generated clip is stored as **AAC** `.m4a` at **96 kbps** mono (`AudioClipProcessor.trim(isGenerated:)`), or 64 kbps, the encoder's maximum, for 22 and 24 kHz voices, while recordings and imports use the export preset's lower bitrate; sample clips are encoded the same way. Apple Lossless was used until 2026-11-27 and dropped for its size (a deck of under 100 cards was 7 MB), after the owner listened to AAC clips and accepted them; clips made before then stay lossless. When adding a model, pick its best-quality build.

**Measured, so not to be re-litigated (2026-10-31):** Supertonic renders were compared across step counts and between the int8 and full-precision (fp32) networks, five renders each, on Russian speech, by harmonic clarity (HNR) and energy above 8 kHz. Below about 8 steps a variable hiss is left above 8 kHz (sherpa-onnx's default of 5 is in that range); from 8 steps up both measures match a 64-step render, and the int8 model matched fp32 at every step count. So 16 steps (twice the point where gains stop) is used, and the full-precision download (398 MB more, a second download path) was **not adopted**: nothing measurable, and so nothing audible, would improve. Unseeded renders are never identical (each starts from random noise), so comparing two renders sample by sample or by spectrogram distance shows only that noise, not quality.

**Abrupt endings and the seed search (decided 2026-11-11).** Some Supertonic takes stop while the speech is still loud, which sounds like a mute button: per take about 20–30% for F1, about 7% for F2, about 2% for the male voices (measured as the speech still being louder than -35 dB below the peak where it stops; abrupt *starts* are not gender-specific and are not checked). The cause is not known, but it is in the model itself: it reproduces at the same rates with the full-precision models (F1 23%, F2 15%, M1 3% against 29%, 16%, 3% for int8) and with Supertone's own reference runtime (28%, 9%, 3%), so neither quantization nor sherpa-onnx causes it (the Supertonic GitHub repo is archived, so it was reported in the model's Hugging Face discussions: https://huggingface.co/Supertone/supertonic-3/discussions/32). No setting, step count, punctuation or whitespace change, or newer sherpa-onnx (v2.0.1 changed nothing in the audio path) removes it, and slowing the speech only cut F1 from 32% to 21%, so none of that is worth retrying. Editing the audio (fades) is rejected: it cut the last word off a Russian M1 take. A pre-chosen seed per voice does not work either (the best on training sentences was worse than seed 0 on unseen ones). What works: Supertonic accepts a `seed` in `extra`, which makes a take repeatable, so `SherpaEngine.bestTake` tries seeds 0 to 4 in order, keeps the first take that ends cleanly (`endLevel` at or below `cleanEndLevel`), and otherwise the one that ends quietest. The same text therefore always gives the same audio, and the sample script (`generate-voice-samples.py`) does exactly the same, so a sample's sentences typed into the generator should give the same clips (the sample's 0.225 s pause aside; bit-exactness across the Mac and the phone is untested). It costs about 1.3 renders per F1 sentence on average (a render is 1-2 s on an M1 Pro), almost nothing for the male voices, and happens only when a clip is generated for a card. Measured on 42 unseen sentences, three seeds left 2% abrupt for F1 and 0% for F2; five were not measured separately. Piper and Kokoro are not affected. This is a workaround for a model defect: if the discussion above gets a real fix (a new model or a recommended setting), adopt it and remove `bestTake` and its mirror in the sample script.

### Settings that work, and ones that do not

- **Do not add noise sliders.** The model's two randomness settings (`noise_scale`, `noise_scale_w`) are fixed at **0.0**. Any other value sounded worse, and exposing them did nothing useful.
- Speed stays user-adjustable from 0.5× up to 1.0×, never faster (decided 2026-12-03: faster speeds cut off the ends of clips, and learners have no use for them). Each deck has its own (`Deck.voiceSpeed`), 0.8× unless set (`Deck.defaultVoiceSpeed`, decided 2026-12-04: a little slower suits learners); a deck saved faster before the cap reads as 1.0×. The deck's slider marks 0.8× as its default, and the Generate sheet's slider starts at the deck's speed and marks that as its default, both with the same marker as the font-size sliders (`DefaultMarkedSlider`). The engine's own speed of 1.0 is the voice's natural pace, which the bundled samples use. The pause between sentences is **not** adjustable (`SherpaEngine.sentencePause`, 0.1 s); longer pauses come from writing an ellipsis or more dots.
- The model has no notion of pauses, so text is split into sentences (`SpeechTextSplitter`) and silence is inserted between them. An ellipsis pauses twice as long, and repeated dots do not stack (stacked dots otherwise make the speech faster, not slower).
- Voice quality is limited by the model: Piper "medium" voices are 22 kHz (Kokoro 24 kHz, Supertonic 44.1 kHz). No setting fixes that.

---

# 13. Images

Each card may optionally have an image attached.

Images are first-class user data.

Requirements:

- available offline
- persisted locally
- synchronized through private iCloud/CloudKit
- included in deck export/import when the user chooses to include images

The application should not require images for normal cards.

When images ship, the welcome page's first point (`onboarding.capture.detail`, "optionally with audio") says "audio or a picture", in every language.

---

# 14. Export and Import

Deck sharing should be accomplished through export/import rather than centralized cloud sharing.

The standard Apple share sheet should be used for distribution through mechanisms such as:

- AirDrop
- Messages
- Files
- Mail
- other standard system sharing destinations

A deck export should be self-contained enough to transfer the user's deck to another Lexi installation.

Before exporting, present clear options for optional content.

Always include:

- Front/back of card
- Card comments/detail if applicable

Provide options in export sheet to include:

- Images
- Audio recordings
- Review progress if the user opts to do so on the export screen

Neither the export nor the import sheet shows a disabled switch for content that isn't there: a line in its place says so (decided 2026-11-30).

An exported audio clip records whether it was generated (`isGenerated`), and an exported deck records its voice language (`voiceLanguage`) and chosen voice (`voice`). Voice packs themselves are never exported (§12). An imported deck takes the file's voice, which a switch on the import sheet can refuse. If the app has no voice for the file's language, or doesn't have the chosen voice for it, the deck gets no voice at all, never a substitute (decided 2026-11-30; a file that names only a language gets its default voice).

## Untrusted files

A `.lexideck` or `.lexicards` can come from anyone, so the importer bounds it (`DeckImportLimits`): the size of the manifest, of each clip and of all clips together, the number of cards, the length of each text, and the range of every number in review history and audio metadata (a huge one would crash the app on every launch once stored). `DeckArchive` stops unpacking an entry that inflates past the size it declares. The validator mirrors the limits in `common.jq` for every spec version; change both together. The picked file is memory-mapped from a private copy (`DeckArchive.contents`), never loaded whole.

## `.lexicards`: adding a batch of new cards

A `.lexicards` file (same zip container as `.lexideck`, a `manifest.json` of `{ "cardSpecVersion": 2, "cards": [{ "frontText", "backText"?, "note"? }] }`) seeds an existing deck with cards from any source, typically one an AI produced from screenshots using `skills/lexi-cards/SKILL.md`. Importing it (the import button on the Cards tab, which only offers `.lexicards`; the Decks screen's import button only offers `.lexideck`) lists every card with a checkbox (all on by default), a deck picker (default: the active deck) and a caption saying nothing existing changes. **Import is purely additive**: `DeckImportService.importCards` only inserts new cards and review states, never matches, updates, merges or deletes anything, never touches deck settings or the active deck, and it never merges: a card the deck already holds word for word (front, back and context identical) is greyed out in the sheet and skipped by `importCards`, so importing the same file twice adds nothing; a card with only the same front (ignoring case and Cyrillic stress marks, but not other letters such as е/ё) is flagged and still importable, because the same word can legitimately have another meaning. The skill still dedupes against the deck before writing the file. Keep the sheet's wording true to all of this. A `.lexideck` or `.lexicards` the system opens in Lexi (AirDrop, Files) is routed by `ContentView`'s `onOpenURL` to the same import flows (`deckImportFlow`, `cardsImportFlow`), which show their sheet over whatever screen the user is on. Cards need a deck to go into, so a `.lexicards` opened before there is one waits until the tabs appear. Importing a deck ends setup.

Two versions, layered: the **card spec** (`lexiCardSpecVersion`, stamped on every `ExportedCard` and asset, and the `.lexicards` manifest's `cardSpecVersion`) changes only when the shape of a card does, and the **deck/document spec** (`lexiExportSpecVersion`, a `.lexideck`'s top-level `specVersion`) changes for everything around it. A skill release targets exactly one card spec version, so a deck-only change must not bump the card spec. A newer card spec than the app knows is refused with the "update Lexi" error. That holds for a `.lexideck` too: `DeckImportService.validate` checks each card's `specVersion` as well as the document's. Media in `.lexicards` (an optional `assets` on the card, the same `ExportedCardAsset` as `.lexideck`) is a planned card-spec bump, not yet implemented.

---

# 15. Future Community Deck Packs

Community/shared downloadable packs are a future consideration only.

Do not prioritize or implement this unless explicitly requested.

The architecture should not prevent a future system where a static catalog points to downloadable ZIP files, for example:

```text
Static JSON/YAML catalog
        ↓
GitHub Pages / GitHub Releases
        ↓
Downloadable deck ZIP
        ↓
Import into Lexi
```

There should be no need for a centralized Lexi backend just to distribute community decks.

For now, focus on:

- user-created decks
- user-imported decks
- local learning

---

# 16. Spaced Repetition

Lexi should behave similarly to a modern Anki-style spaced-repetition system.

However, Anki is a **behavioral/design reference**, not an implementation dependency.

Do not embed or depend on:

- Anki's UI
- Anki's collection format
- the Anki application
- Anki's full application code

Lexi owns its own:

- data model
- review history
- persistence
- UI
- synchronization
- export/import format

---

# 17. FSRS

Use the **FSRS (Free Spaced Repetition Scheduler)** algorithm as Lexi's default scheduling model.

Prefer:

- `open-spaced-repetition/swift-fsrs`

unless there is a compelling technical reason not to use it.

Do not invent a proprietary spaced-repetition algorithm unless FSRS proves genuinely impractical.

The scheduling engine should be isolated behind a Lexi-owned service/protocol.

Conceptually:

```text
Practice UI
    ↓
ReviewService
    ↓
SchedulerService
    ↓
FSRS / swift-fsrs
    ↓
SchedulingResult
    ↓
Persist ReviewEvent
    ↓
Update ReviewState
```

The rest of Lexi should not need to know the implementation details of `swift-fsrs`.

This allows the scheduler implementation to be replaced later without rewriting:

- app models
- review history
- practice UI
- synchronization
- export/import

---

# 18. FSRS Parameters and Optimization

Use sensible default FSRS parameters initially.

Do not require users to optimize parameters.

Do not implement user-specific FSRS parameter optimization in the initial application.

The `swift-fsrs` package should be treated primarily as the local scheduling engine.

Long-term, Lexi may add optional FSRS parameter optimization based on the user's review history and memory behavior.

If that is added later, it should be architecturally separate from the scheduler itself.

The current architecture should therefore avoid making optimization impossible, but should not build optimization prematurely.

---

# 19. Review History

Review history should be stored as **append-only ReviewEvent records**.

A review should not simply mutate the card and discard what happened.

Each review creates a durable event containing the information necessary to reconstruct scheduling state.

Conceptually:

```text
ReviewEvent 1
ReviewEvent 2
ReviewEvent 3
ReviewEvent 4
...
```

The review history is the source of truth.

---

# 20. Review State

Current scheduling state should be treated as a **derived/cacheable projection** of review history.

A `ReviewState` may contain the information required to efficiently determine:

- current FSRS memory state
- due date
- card state
- other scheduler-specific state

But it should not be treated as the authoritative historical record.

The system should retain the ability to reconstruct scheduling state from review events.

This architecture is particularly important for offline multi-device synchronization.

---

# 21. Sync-Safe Review Architecture

Review events should use stable UUIDs.

Suppose the same card is reviewed offline on two devices.

Each device can create its own review events:

```text
Device A
    ReviewEvent A1
    ReviewEvent A2

Device B
    ReviewEvent B1
```

When synchronization occurs, the events can be merged rather than attempting to reconcile two conflicting mutable copies of a card's scheduling state.

The application should be able to deterministically replay the merged review history to reconstruct the current scheduling state.

This is preferable to whole-object last-write-wins for review progress.

This is `SyncReconciler` with `ReviewReplayService` (see §5, "How sync is implemented").

---

# 22. Review Ratings

The practice interface should use the familiar four-rating model:

- Again
- Hard
- Good
- Easy

These ratings should map to the corresponding FSRS scheduling outcomes.

The UI should not invent its own alternative rating system.

---

# 23. Scheduling Estimates on Rating Buttons

The four review buttons should display an estimate of when the card will next be shown.

For example:

```text
Again   1m
Hard    4d
Good    10d
Easy    27d
```

The exact values are **not hardcoded**.

FSRS can calculate the scheduling result for each possible rating based on:

- the current card state
- the card's review history
- the current time
- FSRS parameters

Therefore, when the answer is revealed, Lexi can calculate all four possible outcomes:

```text
Current card state
        ↓
FSRS
        ↓
Again → next due date
Hard  → next due date
Good  → next due date
Easy  → next due date
```

The resulting dates can then be presented as human-readable estimates.

The exact formatting should be native and user-friendly.

The scheduling results should ideally be calculated when the answer is revealed and retained for the duration of that review interaction.

When the user taps a rating, use the corresponding already-computed scheduling result where practical rather than unnecessarily recalculating it.

This should produce an Anki-like experience while remaining entirely powered by Lexi's own FSRS integration.

---

# 24. Review Flow

The basic review interaction should be:

```text
Practice
    ↓
Show front
    ↓
Show Answer
    ↓
Show front + back
    ↓
Again / Hard / Good / Easy
    ↓
Create ReviewEvent
    ↓
Update ReviewState projection
    ↓
Advance to next card
```

The queue order (`PracticeQueueService`, decided 2026-11-27; `PRACTICE.md` is the full description; keep it current) exists so that cards don't come in the same order time after time, which teaches the order instead of the cards. Learning cards come first; then all due review cards, shuffled together however overdue, with today's new cards among them (one per 4 reviews). Learning cards are shuffled too (ten-minute slots were dropped: they kept a rough rating order). Each deck brings in `Deck.newCardsPerDay` new cards a study day (default 10; a fixed number rather than a share of the deck, since the reviews they create cost the same time in any deck), the most recently added first (by study day, random within one), however they were added: no distinction between typed and imported cards (an owner decision), and the order they then appear in is shuffled; the number is also set on the deck import sheet; "Learn More New Cards" adds 10 for that day (`extraNewCards`). The number can be 0 (decided 2026-11-30), which pauses new cards; the note under the stepper then says so, in system red. Reviews are never limited. "Most likely forgotten first" was proposed for backlogs and **not adopted**: simulated with Lexi's scheduler, it remembered no more than shuffling and left more reviews overdue. The queue and Home's Due Now must use the same rules (the card list has no Due Now filter: Practice shows those cards). So that cards rated together don't become ready in turn, a **review card is ready up to an hour before its due date**, never late (an owner decision that replaces "nothing is shown early" for reviews; "1d" can be 23 hours). A learning card has no such shift (decided 2026-12-01): it is ready exactly when its button said, so a countdown is true, and learning cards that are ready together are shuffled, though kept ahead of the reviews because their short steps are timed (Anki does the same; mixing them in was considered and not adopted). The head start is the queue's rule only: stored due dates are FSRS's, and the rating buttons show those. All randomness comes from `scramble` (not `Hasher`), so it survives a relaunch and matches across devices.

**Review history** (decided 2026-12-09): the card info page (above Debug, hidden while editing) and Practice's history sheet list each past review newest first, with chips of the four buttons as they read then (same colors and units) and the chosen one outlined. Each is numbered (`#1` is the card's first review), and tapping one opens its details (time on card, time since the last review, when it was next due). The details are a row inserted into the list, so the list fades it in over its black background and the grey shows a dark band while it opens; a permanent zero-height row avoided that but looked worse, and the owner chose to keep this (decided 2026-12-10). On Practice the history is a system sheet that is always peeking once the answer is shown (decided 2026-12-10): it rests with only the four rating buttons showing, which sit at the top of it, and dragging it up scrolls into the history below them. The card stays usable behind it (`presentationBackgroundInteraction`), the sheet can't be dismissed, and its resting height is the measured height of the buttons. Because a sheet can't present another, the card edit sheet is presented from the history sheet while it is up. A custom panel and a modal opened by a chevron were built first and dropped. Nothing is stored: `ReviewHistoryService` recomputes the chips from each event's `previousState` and `reviewedAt`, the same input the buttons used, so it follows the current FSRS parameters and day-start setting.

The navigation subtitle says how many cards are left: those ready now, including the one on screen. A card on a learning step isn't counted until it is ready again, so the number can go back up.

When nothing is ready, Practice says "You're All Caught Up!" with a countdown to the next card, or, for a deck with no cards, "Nothing to Practice" with "Add cards and come back." The countdown never says a card is later than it is: a learning card comes back exactly on time, and a review card at most an hour early (§24). The Cards list's empty states follow Apple's wording: "No Cards" for an empty deck, the system's "No Results for …" for a search, "No Matching Cards" for a filter.

The practice UI should remain focused and uncluttered.

The user should not need to navigate through multiple screens to grade a card.

The card on screen stays current (`PracticeView.followChange`): edits to its text or audio, from the edit sheet or another device, show in place, on either side. When a review of it syncs in from another device: if only its front has been seen and it is no longer due, it slides away for the next one; once the answer has been revealed (or the card is being edited) it stays, so nothing is swapped under a finger, and only the button times are recalculated. The edit sheet holds on to the card it opened, so it never switches cards under the user's edits. A rating is always scheduled from the latest data on the device at the moment of rating; a review that syncs in afterwards is merged by replay (§21), which can change the result.

---

# 25. Card Presentation

The front of a card should contain the front text.

After revealing the answer, the back of the card should contain:

- back/translation text (this serves as the primary text field on the back and is larger than the next bullet point)
- optionally, if applicable for the card, a comment/detailed explanation (this serves as the smaller, secondary text field)
- optionally (a setting, on by default) a copy of the front text is displayed at the top of the card, separated from the real back text by a horizontal rule

The application should support a visually convincing card-reveal interaction.

The entire card should behave as a single physical card when flipping/revealing rather than independently animating individual labels.

Avoid implementations where:

- individual labels fade independently
- both sides are visibly rendered simultaneously
- the front and back appear to crossfade
- the card looks like two separate stacked views

The intended effect is a coherent card interaction.

---

# 26. Review Scheduling Isolation

Scheduling is an implementation detail of the domain layer.

Do not put FSRS calls directly inside:

- SwiftUI button actions
- card views
- navigation views
- arbitrary model methods

Prefer something structurally similar to:

```text
PracticeView
    ↓
ReviewService
    ↓
SchedulerService
    ↓
FSRSSchedulerService
    ↓
ReviewEvent + ReviewState
```

This makes the scheduling system independently testable.

---

# 27. Conflict Resolution

Avoid relying on whole-object last-write-wins wherever possible.

## Stable IDs

Use stable UUIDs for:

- decks
- cards
- assets
- review events

## Review events

Review events are append-only.

Different devices can therefore create independent events without directly overwriting one another.

The merged event stream can be replayed deterministically.

## Metadata

For editable metadata such as:

- deck name
- deck emoji
- card front text
- card back text
- notes

field-level timestamps may be used.

For simple conflicts:

> newest edit to the same field wins.

This is preferable to replacing an entire object because another field may have been edited independently on another device.

SwiftData's CloudKit mirroring keeps one whole record when two devices edit it at once and gives no hook to merge them, and the losing edit can't be recovered afterwards, so Lexi does not have field-level timestamps. Review progress, which is what matters most, doesn't depend on this (see §21).

## Deletes

Use tombstones rather than immediately hard-deleting synchronizable objects.

For example:

```text
deletedAt
```

A deletion should therefore remain representable long enough for it to synchronize safely.

This also allows recovery from certain destructive conflicts.

Delete-vs-edit conflicts should be recoverable or surfaced when necessary rather than silently destroying user data.

A deletion wins over what was added to the deleted thing elsewhere: a card added to a deck another device deleted is tombstoned with it (`SyncReconciler`), not hard-deleted, so it stays recoverable once §28 exists.

---

# 28. Recently Deleted / Recovery

This is a future consideration, planned for **after iCloud/CloudKit sync is implemented**. Do not prioritize or implement this until sync (§5) is in place.

The tombstone approach in §27 (`deletedAt` on Deck, Card, CardAsset, ReviewState) exists primarily to keep multi-device sync safe: it prevents delete-vs-offline-write races from silently dropping data or resurrecting deleted objects. On its own, that mechanism gives no user-facing benefit once a delete has fully synced — the data is retained but permanently unreachable, which is not a promise Lexi should make to the user without a way to redeem it.

Once sync exists, Lexi should add a **Recently Deleted** view (deck-level to start) that:

- Lists decks with `deletedAt` set, most recently deleted first
- Lets the user restore a deck, which clears `deletedAt` on the deck and its associated cards/assets/review state
- Lets the user permanently erase a deck before its natural expiration
- Purges tombstoned decks (and their cards/assets/review state) automatically after a bounded retention window (e.g. on the order of 30 days), rather than retaining them indefinitely

Until this exists, deletion-related UI copy should not claim a benefit the user cannot act on (for example, do not tell the user "review history is kept" if there is no way for them to see or restore it). Copy should describe only what is actually true and available to the user at that time.

`ReviewEvent` records remain append-only per §19 regardless of this feature; recovery and purging apply to the derived/tombstoned objects (Deck, Card, CardAsset, ReviewState), not to rewriting review history itself.

---

# 29. Testing

The architecture should support independent testing of:

- scheduling
- review events
- review-state projection
- practice queue generation
- due-date calculations
- deck/card persistence
- conflict/replay behavior

Scheduler tests should not require SwiftUI.

Review-domain tests should not require rendering views.

Use:

- Swift Testing where appropriate
- XCTest UI tests where UI-level testing is valuable

Do not create excessive UI tests for logic that can be tested more reliably at the service/domain level.

Problems that are Apple's and can't be fixed in Lexi (console messages and the like) are recorded in `LIMITATIONS.md`, never in `TODO.md`, which holds only work that can be done. Check it before investigating one, and add to it when something proves to be Apple's.

---

# 30. Design Philosophy

Lexi should feel like a native Apple application rather than a web application wrapped in SwiftUI.

Prioritize:

- clarity
- speed
- native controls
- appropriate system behaviors
- minimal friction
- strong hierarchy
- accessibility
- localization
- offline reliability

The deployment target is **iOS 26** (decided 2026-11-24), so Lexi also runs on devices that stay on version 26, including an iPad and an Apple silicon Mac on macOS 26 (as "Designed for iPad"). iOS 25 and earlier don't matter. Use a newer API behind `#available` only where it gives a real benefit and the branch stays in one place (as in `AudioSessionCoordinator`); otherwise write one implementation that works on both. Don't let version checks spread into views.

The home screen's drag-to-reorder is the app's own (`HomeStatGrid`), on both versions: iOS 27's `reorderContainer`/`reorderable()` was glitchy, and system drag and drop can't control the lifted preview or report when a drag ends. Its long press is a UIKit recognizer because SwiftUI's blocked scrolling.

**One accent color, taken from the app icon** (decided 2026-11-29): `AccentColor` is the icon's purple (hue about 279°) made light enough to meet Apple's 4.5:1 contrast, in two variants of one hue: light P3 (0.587, 0.283, 0.750) and dark P3 (0.680, 0.377, 0.848), chosen by the owner on 2026-12-01 over the earlier midpoint of the icon's purple and pink (which was 4.46:1 on white). The pink lives in the icon and the stat tiles. White labels on a solid accent fill are 5.1:1 in light mode but 3.7:1 in dark (fine for bold text only). Everything tinted uses it, including every control and icon on the welcome page, and every switch (decided 2026-11-30: the owner prefers standard switch colors, but the rest of the app is already in the accent). SwiftUI switches don't take it by themselves, so each has `.tint(.accentColor)`; don't use `UISwitch.appearance()`, which turned the whole app blue: **no second color there, and no gradient inside the app**. Color stays an accent: large choices are neutral cards with colored glyphs (owner: filled or gradient surfaces were too much).

Use modern SwiftUI capabilities where they improve the application.

The visual design should not become more complicated merely for the sake of looking sophisticated.

---

# 31. Localization

Lexi should be designed for localization from the beginning.

Do not assume English is the only interface language.

**Every supported language is a first-class language, supported from day one.** No language is a later translation pass or a lesser fallback, and English is not the default that others are derived from. A feature is not done until it reads correctly in every supported language, and every user-facing change ships with its strings for all of them in the same change.

The supported languages are whichever have a string pack in the project (`<lang>.lproj`). Currently that is English and Russian, but the rules below are written for any language and must keep holding as more are added.

All user-facing strings should be localized into all languages there are currently string packs for.

The data model should avoid hardcoded assumptions about English linguistic terminology.

## Grammar, not just translation

Translating each string is not enough. Languages differ in how they inflect words by number, gender and case, and in how many plural forms they have, so:

- Any string that contains or sits next to a number ("x cards in this deck", a stat label under a count) must be pluralised per language through `Localizable.stringsdict`, using that language's CLDR plural categories (English needs `one`/`other`; Russian needs `one`/`few`/`many`/`other`; others differ again). Never use `count == 1 ? "card" : "cards"` or append an "s".
- Do not hardcode abbreviations or units in code ("m", "h", "k"). Localize the whole pattern (`AppStrings` helpers backed by `Localizable.strings`), so each language can use its own units and ordering (for example Russian "мин", "ч", "тыс.").
- Do not work around a grammar problem by adding words to a label. Use the natural inflected form of the same word (for example Russian "день" / "дня" / "дней" подряд); a label may be longer only when the correct form of the word is itself longer.
- Never build a sentence by concatenating translated fragments; localize whole sentences with positional placeholders, since word order varies between languages.
- When adding or changing a string that appears with a number, check every plural category of every supported language against representative numbers (for Russian, for example, 1, 2, 5, 11, 21, 22, 25).

## The one exception: debug output

Debug-only symbols and wording (for example the "S" / "D" stability and difficulty readouts and other scheduler internals shown when Debug Mode is on) may stay in English and do not have to be localized into any other supported language. Everything else a user can see must be localized into every supported language.

---

# 32. Architectural Principle

When making implementation decisions, prefer the simplest architecture that satisfies the actual requirements.

The most important architectural boundaries are:

```text
SwiftUI
    ↓
Application / Domain Services
    ↓
Persistence / Scheduling / Sync
```

The exact number of classes, protocols, repositories, or view models is not sacred.

Do not introduce abstractions merely to make the project look architecturally sophisticated.

However, the following boundaries are important and should remain explicit:

- scheduling vs UI
- review history vs derived scheduling state
- local persistence vs synchronization
- user data vs future downloadable content
- application identity vs iCloud availability

## Keep the code small

Every line is reviewed by hand by the owner, so the amount of code matters even though an AI writes most of it. Less code is cheaper to review, understand and maintain.

More code is fine when it really is the best way to solve the problem, but before writing it, check that no cheaper way (fewer lines, fewer files, fewer dependencies) gets to the same place. Prefer deleting, reusing or simplifying over adding. Weigh a solution by what the owner must review and keep, not by how little effort it took to generate.

## Follow what the app already does

Do things the way the app already does them. Before adding a component, helper, pattern, dependency, string helper, file location or naming scheme, look for how the app solves the same problem and use or extend that (`DesignSystem/` components, `AppStrings`, existing services, the existing SwiftPM packages, and so on). Don't reinvent the wheel unless the existing way genuinely can't do the job, and when that's the case, say why.

---

# 33. Source of Truth

When deciding between competing implementations, use these principles:

### User learning data

Local SwiftData is authoritative for local operation.

### Review history

`ReviewEvent` records are authoritative.

### Current scheduling state

`ReviewState` is a derived/cacheable projection.

### Synchronization

CloudKit is a synchronization mechanism, not the application's conceptual source of truth.

### Scheduling

FSRS is the scheduling algorithm.

### UI

SwiftUI is a presentation layer, not the location where domain state or scheduling logic should live.

---

# 34. Overall Product Priority

If forced to choose between two features, prioritize the one that improves this loop:

```text
Learn something in real life, outside the app
    ↓
Add it to the deck as quickly as possible
    ↓
Review it when appropriate
    ↓
Remember it
```

Lexi should be excellent at those four things before expanding into secondary functionality.

The defining qualities of the application should be:

1. **Extremely fast card capture**
2. **Excellent spaced-repetition practice**
3. **Reliable offline operation**
4. **Private user-owned data**
5. **Seamless personal-device synchronization**
6. **Simple deck ownership and sharing**
7. **Native Apple-platform experience**

---

# 35. `.lexideck` Validator Script

`scripts/validate-lexideck.sh` validates a `.lexideck` file passed as its argument. It reads `specVersion` from the file's own `manifest.json`, validates against the rules for exactly that spec version, and reports `VALID` / `NOT VALID` together with the spec version it was checked against.

```text
scripts/validate-lexideck.sh path/to/deck.lexideck
scripts/test-validate-lexideck.sh          # regression tests for the validator
```

It may rely only on `jq` and tools that ship with macOS (bash, unzip; the tests also use zip). Do not add other dependencies.

The validator treats anything the app's Swift decoder would reject (required fields, types, enum values, ISO8601 dates without fractional seconds, duplicate IDs) as an error, and anything the importer tolerates or repairs (e.g. empty front text, unknown slot IDs) as a warning. The v1 rules mirror the `Codable` structs in `DeckExportModels.swift`.

The rules live in `scripts/lexideck-validator/`: `common.jq` (shared helpers) and one `spec-v<N>.jq` per spec version. The script discovers supported versions from those filenames and prepends `common.jq` to the file matching the manifest's `specVersion`.

`scripts/validate-lexideck.sh` also validates a `.lexicards` file: a manifest with `cards` is checked against `scripts/lexideck-validator/cards-v<N>.jq`, chosen by its `cardSpecVersion`, instead of `spec-v<N>.jq`. A new card spec version needs a new `cards-v<N>.jq` (never edit an old one), tests in the test script, and a new `skills/lexi-cards` release.

## Keep it in sync with the spec

The validator must be updated **whenever `lexiExportSpecVersion` (in `Persistence/DeckExportModels.swift`) is bumped, or the export format otherwise changes.** Adding a new spec version means:

1. Add `scripts/lexideck-validator/spec-v<N>.jq` defining `v<N>` (start from the previous version's file). The v1 and v2 files require every card's `specVersion` to equal the document's, which only holds while the deck and card specs move together; if the deck spec is bumped without the card spec, drop that rule and require instead that a card's `specVersion` is a card spec version the validator has rules for.
2. Add test cases for it to `scripts/test-validate-lexideck.sh`, and run that script.
3. Verify against a file exported by the updated app.

**Never edit or remove an older version's file.** The validator must keep validating files of *any* previously released spec version, not only the latest, since users will hold `.lexideck` files exported by older builds. Only change an old file if that rule never matched what the app actually wrote or accepted at that version.

Changes to the export models (`DeckExportModels.swift`) and to the validator belong in the same commit.

The importer accepts every spec version from `lexiOldestSupportedExportSpecVersion` up to `lexiExportSpecVersion` and rejects newer ones, so bumping the version must not stop older files from importing. New fields are optional in the Swift models, so older files still decode. Spec version 2 added `isGenerated` on assets and `voiceLanguage` and `voice` on decks. Spec version 3 added `voiceSpeed` on decks (the deck spec moved alone; the card spec stayed at 2, so `spec-v3.jq` checks a card's `specVersion` against the known card spec versions instead of the document's). Spec version 4 added `id` on review events, kept on import so the all-decks stats count a review once however many copies of its deck exist; review history is only in `.lexideck`, so the card spec stayed at 2. A version that has not been committed or released may still be amended rather than bumped again.
