# TV remote bindings

Replace the fixed Control Mode row with an editor that supports pressing a physical TV remote button and assigning an action. The user chose manual profile switching for predictable behavior across apps.

## Profiles and actions

- Keep the existing Media and Mouse profiles and preserve the saved active mode. Prefill each with its existing behavior, including Mouse OK for click and hold OK for right-click.
- Each recognized CEC button can have a press action and an optional hold action in each profile. Assigning Switch Profile to either slot toggles the active profile. The user chooses the slot and button, so existing mappings stay intact on upgrade. Settings also lets the user choose the active profile.
- Limit choices to existing playback, keyboard navigation, volume and pointer actions, plus Switch Profile and No Action. Keep pointer speed shared. Use the same HDMI-CEC decoder and Accessibility checks.

## Editor and dispatch

- Open a native sheet from TV Remote settings. Select the profile to edit independently of the active profile. Record selects the row for the next recognized button, and the list also allows direct selection for disconnected or unsupported remotes. Display the current button and its two actions. Settings changes save immediately.
- Pause MacTV action dispatch while the editor is open. Recording takes one recognized press and can be cancelled. The connection remains available to capture presses. Some TVs or macOS drivers handle buttons independently of MacTV.
- Without a hold binding, dispatch on press and preserve accelerating pointer motion. With a hold binding, dispatch exactly one action on release, using the existing 0.65 second threshold and dropping stale releases after four seconds. Pointer actions resolved on release move once. Stop pending input and pointer motion on profile changes, disconnection, read errors, or opening the editor. Empty or torn snapshots stop pointer motion and leave a pending hold available until release or timeout.
- Store overrides by profile and button. A missing override resolves to the shipped mapping and a deliberate No Action persists. The active profile continues to use the existing preference key.

## Verification

Check default mappings, profile isolation, persistence, press and hold dispatch, cancellation, and timeout with unit tests. Build the app and run localization validation. Verify physical capture and release behavior separately when a TV remote is available.
