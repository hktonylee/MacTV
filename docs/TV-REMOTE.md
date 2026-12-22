# Control your Mac with a TV remote (experimental)

Available since v0.1.2. In Settings, enable **Control Mac with the TV remote**. This feature is off by default and uses HDMI-CEC. It requires neither ADB nor Wi-Fi during use.

## How it works

- MacTV listens for CEC User Control Pressed and Released messages from the TV at address 0 to the Mac at playback address 4, 8, or 11.
- Dedicated Play, Pause, Stop, Previous, and Next buttons control the active media player. Play and Pause send separate commands.
- In media mode, OK toggles playback. Some Macs also interpret OK as Return, which may affect the foreground app. MacTV leaves this system behavior intact.
- Left and Right send ordinary arrow keys to the foreground app. The player decides whether to change tracks or seek and how far to skip. In a text field, these keys move the cursor. Up and Down switch apps with Command–Shift–Tab and Command–Tab respectively. A two-way mode selector replaces individual button switches.
- If the TV forwards volume keys, MacTV tries to change or mute the current Mac output’s software volume. It reports unsupported operations and never sends those keys back to the TV.
- Most TVs handle volume locally. HDMI outputs rarely offer adjustable software volume.

## Hardware tests on 2026-09-17

The test setup used an M4 Mac mini running macOS 27 and a REDMI MiTV-MFFU1. ADB `input keyevent` simulated button presses on the TV. The signals traveled over HDMI-CEC. The TV send log and Mac receiver also recorded OK from a physical remote. Other TV brands remain untested.

| Test | Result |
| --- | --- |
| Pause (127) | Received `04:44:46` and `04:45`. QuickTime paused. |
| Play (126) | Received `04:44:44`. QuickTime resumed. |
| OK (23) with mapping enabled | Received `04:44:00`. QuickTime paused. |
| Pause after quitting the experimental build | QuickTime kept playing in this control test. |
| Volume Down and Up | The TV logged no corresponding CEC keys to the Mac. Mac volume control remains unverified. |
| Previous, Next, Stop | Decoding and mapping are implemented. Playback effects still need hardware testing. |

Tests used a local silent WAV file and left the player library, production app signature, and Accessibility permissions unchanged.

## Implementation and limits

- MacTV polls the DPCD receive (RX) information and buffer in read-only mode. It leaves system interrupts and logical addresses intact and never claims a TV or audio system identity.
- It reads the reported length twice to check consistency, discards stale data at startup, and rejects incomplete events, broadcasts, non-TV sources, and messages for other devices.
- An unchanged buffer triggers only once. Another identical press requires an observable change or release. Polling can miss short presses, so hold-to-repeat is unreliable.
- Listening pauses during sends and scans. Switching connections resets the baseline. macOS shares the receiver and may consume frames first.
- Playback uses the private `MRMediaRemoteSendCommand` interface. Support varies by macOS version and player. A successful return confirms request acceptance only.

See the [Linux DP CEC receiver](https://github.com/torvalds/linux/blob/master/drivers/gpu/drm/display/drm_dp_cec.c), [AOSP HDMI-CEC key definitions](https://android.googlesource.com/platform/frameworks/base/+/master/services/core/java/com/android/server/hdmi/HdmiCecKeycode.java), and [MediaRemote declarations](https://github.com/theos/headers/blob/master/MediaRemote/MediaRemote.h).

## OK button and player retests

When a user reported no response in Apple Music or web playback, the TV sent `04:44:00` and MacTV displayed “TV remote button received: OK”. The option to toggle playback with OK was off. After enabling it, testers repeated `input keyevent 23` on the TV.

- Apple Music paused the current track, as confirmed by its playback controls.
- A Bilibili video in Safari paused at 00:23 and resumed to 00:27 after another OK press. This result covers only the tested browser and page.

The experimental build restored the original remote icon and removed the temporary `TV → Mac` menu bar title.

## Arrow key retests

On 2026-09-17, tests used Developer ID–signed and Apple-notarized version 0.1.2 (4) with arrow keys enabled for tracks and volume. The TV sent `04:44:04` for Right (`input keyevent 22`), and Mac diagnostics confirmed receipt. Apple Music initially had an empty queue. After adding a temporary track, testers verified both changes by reading the track title.

- Right switched from “Why Not” to “Beautiful Rivers and Mountains”.
- Left (`input keyevent 21`) switched back to “Why Not”.
- Up and Down adjusted Mac output volume in this build, subject to HDMI software volume limits. TV volume changes were unverified.

All 38 unit tests passed. All three language catalogs passed validation for 251 keys. Physical remote responsiveness and long presses still needed testing.

### Remote bindings

In Settings → TV Remote, open **Edit Remote Bindings…**. Choose the profile to edit, click **Record Button**, and press a button on the physical remote. You can also select a button directly in the editor. Choose a **Press** action and an optional **Hold** action. Edits save immediately, and MacTV pauses its own remote actions while the editor is open.

The Media and Mouse profiles start with their original mappings. For example, Right sends the right arrow key in Media and moves the pointer in Mouse. In Mouse, release OK before 0.65 seconds for a left click or hold it for at least 0.65 seconds before releasing for a right click. When you add a Hold action, MacTV waits for the TV to report the release before running either action.

To switch from the remote, assign **Switch Profile** to a button in each profile, then close the editor. MacTV briefly shows the new profile on screen without taking keyboard focus. If your TV does not send a release for the button, assign Switch Profile to **Press**. You can also change the active profile in Settings. Switching apps leaves the active profile selected.

Mouse control uses existing Accessibility permission and keeps the pointer within active displays. Continuous motion starts after 160 ms, updates about every 20 ms, and accelerates from 90 to 900 points per second over 1.2 seconds. Release, mode changes, disabling the feature, connection pauses, read errors, and permission loss stop movement. The hardware buffer cannot distinguish repeated identical frames, so continuous motion stops after 4 seconds. Release and press again to continue. A main thread stall over 200 ms also stops movement to prevent jumps. Test in an empty area first because macOS may also send arrow keys or Return.

During menu button testing, the TV recorded three KEY_COMPOSE events and one KEY_ENTER. The Mac observed no matching CEC frames. The menu button remains unmapped and no network control was added.

### Settings and long presses

Settings groups common options under TV and Audio, Keyboard, and TV Remote. Permission controls appear when needed. Expand Connection Help for compatibility notes, rescanning, live status, queries, and communication logs.

On 2026-09-17, a user held Right for about 3 seconds, released it, then tapped Left. The Mac captured `04:44:04` → `04:45` and `04:44:03` → `04:45`. The TV forwarded releases. No distinct frames appeared during the hold.

In 0.1.2 (8), `input keyevent --longpress 22` on the TV moved the Mac pointer over HDMI-CEC. Testers recorded 14 position changes totaling about 50.98 points. Steps increased from about 2.2 to 5.5 points. Movement stopped on release and later samples stayed still. No clicks were sent. All 41 unit tests passed, covering releases, duplicate buffer suppression, acceleration, the missing-release timeout, and main thread stalls.

### Pointer speed

Pointer movement uses one of six speed levels, defaulting to level 3. Continuous movement multipliers are 0.35, 0.6, 1, 1.4, 1.9, and 2.5. Tap distances are 2, 4, 6, 8, 10, and 12 points respectively. Changing speed stops motion and preserves the acceleration curve and stop conditions. The default button maps send Esc on Back and right-click on hold and release of OK in Mouse.

### OK and Back

Mouse mode waits for OK to be released before choosing a click type, preventing a left click before a right click. A release delayed beyond 4 seconds, disconnection, a mode change, or another button cancels the pending click. CEC Back (`0x0D`) sends Esc in both modes. The foreground app decides whether Esc exits full screen. Media mode now uses Up and Down for app switching. Dedicated volume keys retain their function. macOS may process CEC keys concurrently.

In 0.1.2 (10), `input keyevent 20` switched the foreground app from MacTV to Safari through the media mode CEC mapping. All 44 tests passed. Right-clicking with a long OK press and sending Esc with Back still need end-to-end testing on a physical remote. Native Return events may still occur.
