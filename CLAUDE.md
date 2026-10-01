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

---

# 10. Home Screen

When the user launches Lexi, the two most important actions should be immediately visible:

1. **Add Word**
2. **Practice**

These are the two primary product actions.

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

The practice UI should remain focused and uncluttered.

The user should not need to navigate through multiple screens to grade a card.

---

# 25. Card Presentation

The front of a card should contain the front text.

After revealing the answer, the back of the card should contain:

- back/translation text (this serves as the primary text field on the back and is larger than the next bullet point)
- optionally, if applicable for the card, a comment/detailed explanation (this serves as the smaller, secondary text field)
- optionally (if enabled in settings) a copy of the front text is displayed at the top of the card, separated from the real back text by a horizontal rule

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

## Deletes

Use tombstones rather than immediately hard-deleting synchronizable objects.

For example:

```text
deletedAt
```

A deletion should therefore remain representable long enough for it to synchronize safely.

This also allows recovery from certain destructive conflicts.

Delete-vs-edit conflicts should be recoverable or surfaced when necessary rather than silently destroying user data.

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

The app should use the modern **iOS 27 (and up)-first** design language, and its deployment target is iOS 27. Backwards compatibility with iOS 26 and earlier is *not* important at all: use the native iOS 27 APIs directly (for example `reorderContainer`/`reorderable()` for drag-to-reorder) rather than keeping custom fallbacks for older versions.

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

## Keep it in sync with the spec

The validator must be updated **whenever `lexiExportSpecVersion` (in `Persistence/DeckExportModels.swift`) is bumped, or the export format otherwise changes.** Adding a new spec version means:

1. Add `scripts/lexideck-validator/spec-v<N>.jq` defining `v<N>` (start from the previous version's file).
2. Add test cases for it to `scripts/test-validate-lexideck.sh`, and run that script.
3. Verify against a file exported by the updated app.

**Never edit or remove an older version's file.** The validator must keep validating files of *any* previously released spec version, not only the latest, since users will hold `.lexideck` files exported by older builds. Only change an old file if that rule never matched what the app actually wrote or accepted at that version.

Changes to the export models (`DeckExportModels.swift`) and to the validator belong in the same commit.
