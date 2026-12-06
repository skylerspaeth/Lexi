# Known limitations

Things Lexi can't fix because they are Apple's. They are recorded here so they aren't investigated again, and kept out of `TODO.md`, which holds only work that can be done.

## Console messages from Apple

Xcode's console fills with these while Lexi runs. None come from Lexi's code, and none can be silenced without also hiding Lexi's own messages, so filter them out in the console (exclude the strings, or show only the `net.skyspa.Lexi` subsystem).

A bare SwiftUI app with no Lexi code prints the same messages for the context menu, large title, `cannot add handler`, `UIKBDynamicRenderFactory`, `UIScreen coordinate space` and pasteboard lines.

**UIKit and SwiftUI:**

- `Called -[UIContextMenuInteraction updateVisibleMenuWithBlock:] while no context menu is visible` (a plain SwiftUI `Menu`)
- `Snapshotting a view (_UINavigationBarLargeTitleView) that has not been rendered at least once` (a plain `NavigationStack` push and pop)
- `cannot add handler to 0 from 0 - dropping`
- `Invalid UIScreen coordinate space conversion … returning CGRectNull` (also on a device)
- `Client not entitled` / `elapsedCPUTimeForFrontBoard` (also on a device)
- `Reporter disconnected`, `PointerUI`, `Reading from public effective user settings`, `Gesture: System gesture gate timed out`
- The `UAFAssetSetConsistencyToken` / `kern.bootsessionuuid` boot UUID lines (likely simulator-only)

**The keyboard** (seen when the Add Card tab opens and the keyboard comes up; Lexi has no `UIScreen`, `inputView` or `inputAccessoryView` code and reads no pasteboard):

- The `UIKBDynamicRenderFactory` lines
- The `TUIPredictionViewCell` / `TUICandidateGradientContentLabel` constraint warnings (the predictive bar)
- The `_UITemporaryLayoutHeight` (250) vs `TUIKeyplane.height` (216) constraint conflict
- `No scene exists for identity … KeyboardInputScene`
- `retrieving local-only general pasteboard failed`
- `The variant selector cell index number could not be found.` (on a device, each time a character is typed)
- `Conversion error! {{0, 852}, {393, 328}} was converted to …` (852, 393 and 328 are the screen's height and width and a keyboard's height; seen once on a device, not since)

**iCloud sync** (Core Data's CloudKit mirroring; seen on a device, 2026-12-05):

- `updateTaskRequest failed for com.apple.coredata.cloudkit.activity.export.<UUID>`
- `Error updating background task request: Error Domain=BGSystemTaskSchedulerErrorDomain Code=3`

Lexi already has the `remote-notification` background mode CloudKit asks for, and sync works. Apple's developer support says the related Code=8 comes from Core Data scheduling an upload while another is still running, and that it schedules another later, so the data is still sent (https://developer.apple.com/forums/thread/816142). There is no documented fix.

**Dragging Home's tiles** (on a device, iPhone 14 Pro, 2026-12-05; not in the simulator):

- `glassEffect() tried to update multiple times per frame.`
- `Update NavigationRequestObserver tried to update multiple times per frame.`

Unlike the rest, these are set off by Lexi's own code: the dragged tile is a glass `StatTile` moved on every touch event (`HomeStatGrid`), which a 120 Hz screen likely delivers more often than SwiftUI draws (a guess, not confirmed). SwiftUI skips the extra updates and nothing looks wrong, so it is left as is. The one candidate fix, a `GlassEffectContainer` around the tiles, changes how they blend.

## Audio

- A clip interrupted by Siri or a call doesn't resume where it left off. `AVAudioPlayer` doesn't do that on its own.
