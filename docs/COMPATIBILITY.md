# Device compatibility

MacTV requires an Apple Silicon Mac running macOS 14 or later. The TV, cable, and entire connection path must support CEC. Apple’s supported USB-C adapters require macOS 14.4 or later for CEC.

Apple lists built-in HDMI-CEC support for the M4 and M4 Pro Mac mini, the 2025 M4 Max and M3 Ultra Mac Studio, and select MacBook Pro models with M3 Pro or Max, M4 series, or M5 Pro or Max chips. Check [Apple’s current list](https://support.apple.com/en-us/108928). The HDMI version alone cannot establish compatibility.

## Hardware tests

Test setup — M4 Mac mini and REDMI MiTV-MFFU1.

| Feature | Result |
| --- | --- |
| Navigation, OK, Back | Confirmed by a user |
| Switch back to Mac | Successfully switched from HDMI 1 to the Mac on HDMI 2 |
| Device settings menu | Opens Android system settings instead of the REDMI quick settings panel |
| Input menu and other HDMI ports | No confirmed success yet |
| Volume readout | The TV rejected the query. MacTV leaves the percentage blank. |
| Other brands | No hardware tests with MacTV yet |

LG SIMPLINK, Samsung Anynet+, and Sony BRAVIA Sync use CEC. Supported commands, direction of control, responses, and timing vary. Brand and model adaptations are planned.

## Report an issue

Include your Mac model, macOS version, TV model and firmware, connection type, and which buttons work or fail. You can copy a diagnostic report from Settings. Remove private device names and other personal information before sharing.

Keep Apple account details, certificates, ADB addresses, and network passwords private.
