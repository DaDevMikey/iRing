# iRing

An experimental native iOS companion for the Samsung Galaxy Ring, built with SwiftUI, CoreBluetooth, SwiftPM, and [xtool](https://xtool.sh/) on Linux.

This project is for interoperability research. It is not affiliated with or endorsed by Samsung.

## License and attribution

iRing is licensed under the **GNU General Public License v3.0 or later**. If you distribute a modified build, the GPL requires you to provide the corresponding source under the same license and to preserve the license notices. Please read [LICENSE.txt](LICENSE.txt) and [NOTICE.md](NOTICE.md).

Modified releases must clearly identify the changes and must not claim DaDevMikey's original work as someone else's. The project is provided without warranty; see sections 15 and 16 of the GPL for the warranty disclaimer and limitation of liability.

The GPL generally requires source availability to recipients of distributed binaries; it does not necessarily require a private, undistributed modification to be published publicly. This repository's project policy asks public forks and releases to publish their modified source, but that policy cannot override mandatory local law or the GPL's permitted private-use rights.

## Current status

Working:

- BLE discovery and encrypted bonding through CoreBluetooth
- DATA service discovery: `00001b1b-0000-1000-8000-00805f9b34fb`
- Characteristic selection by BLE properties rather than Samsung's historical TX/RX labels
- Notification subscription on `797ae4e9-2e58-4fe8-b48d-b5c79599fb9b`
- Write-without-response on `63e30bad-4206-4596-839f-e47cbf7a4b5d`
- Standard Battery Service reads (`180F/2A19`) with custom battery-command fallback
- Gesture enable/disable and pinch notification decoding
- Device Information Service discovery for model and firmware fields
- Consumer-style manager UI with protocol diagnostics under Settings → Debug

Not implemented yet:

- Samsung app-layer session/SAP authentication beyond the BLE bond
- Wear-state decoding
- Health and sleep synchronization
- Firmware update and device settings commands
- Apple Health writes

Unknown frames are logged rather than sent or interpreted speculatively.

## Build

Install xtool and a Darwin Swift SDK, then run:

```bash
APPIMAGE_EXTRACT_AND_RUN=1 \
PATH="$HOME/.local/share/swiftly/toolchains/6.4.4/usr/bin:$PATH" \
xtool dev build --configuration release --ipa
```

The IPA is written to `xtool/iRing.ipa`.

## Ring pairing

The ring must be reset from Galaxy Wearable before moving it from an Android phone to the iPhone. After reset, put the ring in its case, enable pairing mode, and connect from iRing. CoreBluetooth may not show the ring in iOS Bluetooth Settings; the app is the BLE central.

## Protocol notes

Known DATA frames:

| Purpose | Frame |
| --- | --- |
| Enable gestures | `16 16 00` |
| Disable gestures | `16 16 01` |
| Pinch notification | `16 16 02` + sequence bytes |
| Enable ACK | `16 16 40 00 01` |
| Disable ACK | `16 16 41 00 01` |
| Battery request | `0b 0b 02` |
| Battery response | `0b 0b 42` + tag/value pairs; tag `05` is percentage |

## App icon asset

The local build can import the ring render from a user-provided Ring Manager APK:

```bash
./scripts/import_ring_icon.sh /path/to/ringplugin.apk
```

The extracted Samsung asset is intentionally ignored from Git because it is proprietary. The script keeps the build reproducible for a researcher who has the APK locally without redistributing Samsung artwork.

## Related work

RingMote was used as an interoperability reference for the confirmed DATA-channel frames and battery parsing. See the [RingMote project](https://github.com/DaDevMikey/RingMote).
