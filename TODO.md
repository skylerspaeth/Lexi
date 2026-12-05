# In progress: checks on a real device

Run **Lexi Dev** from Xcode on the phone (so the console shows, and TestFlight Lexi's data is untouched). Each check settles an item under "Before publishing".

1. **First launch with existing iCloud data.** With a few decks already synced, delete Lexi Dev and run it again. Welcome shows at once, then by itself "Getting Your Decks", then the decks: no extra deck, the same active deck. Note how long "Getting Your Decks" stayed up (the `sync` log says how long iCloud took to answer), and with a large deck, that the screen doesn't close before every card is in.
2. **A deck made while signed out** (optional). Signed out of iCloud, make a deck, then sign in: it uploads and sits beside the account's decks.
3. **Re-importing a deck.** Practice a few cards, note Total Reviews and Time (All Decks) on Home (add the tiles with the grid button if needed), export the deck with Review progress on, import it back: both numbers stay the same.
4. **The glass warning.** On Home, tap the grid button, drag tiles around, add and remove one, save. Search the console for `multiple times per frame`.
5. **The keyboard "Conversion error".** Open Add Card, type in a field, dismiss the keyboard, edit a card. Search the console for `Conversion error`.
6. **AirPods** (optional). With AirPods in and music playing, record a clip on a card and play it back: does the playhead move?
7. **App Store privacy answers** (App Store Connect, no phone). App Privacy: "No, we do not collect data from this app", and no tracking (data in the user's private iCloud database isn't readable by the developer, and there are no analytics). A privacy policy URL is still required: a short page saying all data stays on the device and in the user's own iCloud.

# Before publishing to the App Store

Stability, safety and shipping hygiene come first. Roughly in priority order.

- Finish iCloud/CloudKit sync. The code is in (CLAUDE.md §5, "How sync is implemented") and testing across devices went well. What is left before release:
  - Check first launch on real devices (README, "Testing sync by hand"): how long iCloud takes to answer, that a large account's "Getting Your Decks" screen doesn't close before the data is in, and that a deck made while signed out uploads after signing in (expected, but not confirmed by any Apple source).
  - Update the App Store privacy answers: private iCloud data, no tracking.
- Check on a real device a deck exported by this build (spec version 4) with progress: re-importing it must not raise Total Reviews or Time (All Decks). Reviews double-counted by imports made before spec 4 stay double-counted.
- Clean up the Xcode console, which is flooded while the app runs, so real problems are visible. Messages that are Apple's are in `LIMITATIONS.md`. What is left to decide:
  - `glassEffect() tried to update multiple times per frame`. The only glass is on `HomeActionButton`, `StatTile` (both `.glassEffect(.regular.interactive(), …)`, the tiles with drag-to-reorder and the edit-mode badges) and the Practice card. Not reproduced in the simulator (opening the app, tabs, navigating, the tile edit mode and dragging a tile to a new place); try on a device. Candidate: put the tiles in a `GlassEffectContainer`, but that changes how they blend, so it is a design decision.
  - `Conversion error! {{0, 852}, {393, 328}} was converted to …`. Could not reproduce in the simulator (keyboard open and dismiss, card edit, navigation). 852, 393 and 328 are this phone's screen height, width and a keyboard's height, so it looks like the keyboard's frame animating; likely Apple's. Reproduce on your device before deciding.
- Audio oddities seen on a real device (iPhone 14 Pro, 2026-11-23), none reproduced in the simulator (which has no AirPods):
  - Once, after recording with AirPods in while a song played, the playhead did not show when playing the new clip back. Not reproduced. The playhead reads the player's position, and the player only exists after the (slower, with AirPods and other audio playing) session activation.

# After publishing

Features and refactors. Nice to have, not blocking a release.

- Add a Recently Deleted section to the card list (CLAUDE.md §28 plans it for decks, after iCloud sync). A deleted card shows there for 30 days, and its media (audio, and images once they exist) is kept for the same 30 days, then purged along with the card. Cards are only tombstoned (`deletedAt`, along with their review states), so restoring text and review progress is clearing those. **Today, deleting a card also wipes its recording** (`CardMediaService.tombstone` sets `asset.data = nil`), so that has to change: keep the bytes while the card is in Recently Deleted, and clear them at purge. Also needs the automatic purge at 30 days, and the same for deleting a single card's recording or image while the card itself stays. Once it exists, change the batch delete confirmation, which says it can't be undone (`cards.delete.selected.message`).
- In edit deck (deck settings) page:
  - Toggle for whether deck is a language deck, i.e. if the user is learning a language. The deck wizard asks this, but nothing stores the answer: a deck whose audio is off doesn't remember its language, so stress marks need a stored field (a CloudKit schema addition), and the wizard's features page gets their switch.
  - If it is, then a couple more options should pop up, like the voice generation ones, and an option for a new feature:
    - For languages that support it (like Russian and I assume other Cyrillic-alphabet languages), there should be a feature which substitutes a capitalized letter for the lowercase character with an accent mark on it in the card field new/edit screens
    - If this switch is on, the keyboard should probably default to lowercase while entering text in this fields
- Look into replacing custom code with native SwiftUI (prototype in the simulator first; the API names are from memory and unverified):
  - `DismissesKeyboardOnBackgroundTap.swift`: a window-level tap recognizer. `@FocusState` with `.scrollDismissesKeyboard` may cover most of it, but test tapping from one text field straight to another (the keyboard must not dip), which is what it was written for.
- Ask a Norwegian speaker whether the Norwegian voice (Piper `talesyntese`, trained on Bokmål) reads Nynorsk text (e.g. "eg", "ikkje", "kva") correctly. If it does, drop the "(Bokmål)" qualifier from the language name (`variantLanguages` in `VoicePack.swift`).
- Revisit the home screen layout, in particular its spacing. The gaps between the stat tiles, Add Word and Practice are all the one `VStack(spacing: 16)` in `HomeView.content`, and the tiles' own gap is 8 (`HomeStatGrid`). They are equal in the code but may not look even next to glass buttons. A spacing (or density) choice may be good to offer as one of the options in Settings → Home Screen, next to Tile Style.
- Let е and ё match each other in card search (the Cards list and the `.lexicards` import sheet), since people often write е for ё, or the reverse, both on cards and in searches. Searching compares `searchKey` (`String+SearchKey.swift`), which deliberately keeps them apart, because the import's "same front" duplicate check (`DeckImportService`) also uses it and treats е/ё as different letters (CLAUDE.md §14). So fold ё to е only for search, not in that check, and keep `HighlightedText` highlighting the matched word either way.
- Home Screen quick actions (force press or long press on the app icon) for Practice and Add Word.
- Home Screen widgets.
- Photo support for cards (CLAUDE.md §13): bring back the "Add Photo" row (removed from `CardMediaSection` on 2026-12-03; its `media.photo.title` strings are still in the string files) and the "Has Image" and "Has Any Media" filters (add `.hasImage` and `.hasAnyMedia` back to `CardFilterKind.menuCases`), include images in deck export/import (a spec version bump, §14 and §35), and change the welcome page's first point to say "audio or a picture" in every language.
- Tags on cards: give a card tags, filter the Cards list by tag (a new `CardFilterKind`), and start a one-off practice session of only the cards with a given tag. To decide: one tag or several per card; whether a tag belongs to a deck or is shared across decks; and whether the one-off session holds only due cards or every card with the tag (reviewing cards early still records events and reschedules them, so say so in the UI). Needs a CloudKit schema addition (CLAUDE.md §5, `frozenFields`), and tags in export/import: a card spec bump, since the shape of a card changes (§14, §35), and an update to the `lexi-cards` skill so it can tag cards.
- Make settings organize under different pages to better resemble iOS system settings now that there are so many settings. Each item on the root settings page should have an icon next to it too to visually cue the user in to what that section contains, just like how iOS settings has
