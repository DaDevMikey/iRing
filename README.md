# iRing

![iRing repository banner](docs/banner.svg)

Native iOS companion for the Samsung Galaxy Ring, built with SwiftUI and CoreBluetooth and compiled on Linux with SwiftPM and [xtool](https://xtool.sh/).

iRing gives an iPhone a direct, research-focused ring manager: guided BLE pairing, SAP session startup, battery and wear state, gestures, local health history, optional Apple Health heart-rate writes, and diagnostics for protocol work.

This project is for interoperability research. It is not affiliated with or endorsed by Samsung.

## License and attribution

iRing is licensed under the **GNU General Public License v3.0 or later**. If you distribute a modified build, the GPL requires you to provide the corresponding source under the same license and to preserve the license notices. Please read [LICENSE.txt](LICENSE.txt) and [NOTICE.md](NOTICE.md).

Modified releases must clearly identify the changes and must not claim DaDevMikey's original work as someone else's. The project is provided without warranty; see sections 15 and 16 of the GPL for the warranty disclaimer and limitation of liability.

The GPL generally requires source availability to recipients of distributed binaries; it does not necessarily require a private, undistributed modification to be published publicly. This repository's project policy asks public forks and releases to publish their modified source, but that policy cannot override mandatory local law or the GPL's permitted private-use rights.

## Current release scope

The current build covers reliable BLE setup, SAP session startup, basic ring control, and the first HealthKit integration. It writes live heart-rate samples only after explicit authorization and an opt-in setting. It does not include health-history synchronization, sleep/SpO2/steps mapping, firmware updates, or automatic Samsung camera/alarm actions.

See [the installation guide](docs/INSTALL.md) for IPA/iLoader setup and [the architecture guide](docs/ARCHITECTURE.md) for the complete connection, autoconnect, SAP, GATT, and frame-handling details.

### Install from an IPA

1. Build `xtool/iRing.ipa` using the command below, or obtain the IPA from the release page.
2. Install it with a sideloader that supports your Apple ID and device. An Apple Developer signing identity or the sideloader's own signing flow is required; the IPA cannot be installed by copying it to the phone.
3. If iOS asks for trust, open Settings → General → VPN & Device Management and trust the signing profile.
4. Launch iRing and allow Bluetooth access.
5. Tap Connect, put the ring in its charging case/pairing mode, select the ring from Nearby rings, and approve the Bluetooth pairing prompt.

The app scans as a CoreBluetooth central. The ring may not appear in iOS Settings → Bluetooth, and that is expected.

Working:

- BLE discovery and encrypted bonding through CoreBluetooth
- First-launch setup wizard with explicit ring selection
- Automatic reconnection to the remembered ring and detection of an already-connected ring
- DATA service discovery: `00001b1b-0000-1000-8000-00805f9b34fb`
- Characteristic selection by BLE properties rather than Samsung's historical TX/RX labels
- Notification subscription on `797ae4e9-2e58-4fe8-b48d-b5c79599fb9b`
- Write-without-response on `63e30bad-4206-4596-839f-e47cbf7a4b5d`
- Standard Battery Service reads (`180F/2A19`) with custom battery-command fallback
- Gesture enable/disable and pinch notification decoding
- Wear-state subscription and refresh (`0b 0b 34 37 00/01`)
- Device Information Service discovery for model and firmware fields
- SAP hello/session negotiation and DATA-channel readiness
- Opt-in heart-rate writes to Apple Health from standard `180D/2A37` notifications
- Local heart-rate history and 24-hour health summaries without Apple Health
- Tips section with pairing, proximity, heart-rate, and recovery guidance
- Safe FOTA-service discovery and current-firmware/update-status reporting
- Dedicated Samsung-style Tips page and software-update window
- Consumer-style manager UI with protocol diagnostics under Settings → Debug

Not included yet:

- Health and sleep synchronization
- Firmware update and device settings commands
- Verified destructive ring reset command

The software-update screen currently performs discovery/status reporting only. It does not download, verify, install, or reboot for firmware updates.

The reset screen is intentionally a safe pairing-preparation flow, not a factory reset. Unknown frames are logged rather than sent or interpreted speculatively.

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

To move the ring from an Android phone, use Galaxy Wearable on that phone to remove/reset the ring through Samsung's official flow. In iRing, Settings → Prepare ring for pairing disconnects the app and shows the steps. Then put the ring in its charging case, enable pairing mode, tap Connect in iRing, and select the ring from the scan results.

iRing deliberately does not send an undocumented factory-reset opcode. CoreBluetooth also cannot erase the ring's bond from an iOS app, so a safe release must leave bond removal to Samsung's official pairing flow.

If setup fails, make sure the ring is not still connected to another phone, repeat the official reset/pairing flow, and keep the case close to the iPhone while scanning.

## HealthKit

Open Ring settings → Apple Health → Authorize Apple Health, then enable Write heart rate. iRing writes samples derived from the ring's standard Heart Rate Measurement characteristic (`180D/2A37`) and tags them with the device name `Samsung Galaxy Ring`. It does not read existing Health data and does not request background delivery yet.

### If Apple Health says the entitlement is missing

The project includes `iRing.entitlements`, references it through `entitlementsPath` in `xtool.yml`, and includes both HealthKit privacy strings. The installed signature must still contain `com.apple.developer.healthkit`; an IPA re-signed by a sideloader with a free or non-HealthKit provisioning profile can remove or reject that entitlement. Use a signing team/App ID with HealthKit enabled, rebuild or re-sign without stripping entitlements, and reinstall. The Apple Health prompt cannot succeed until the installed signature and provisioning profile both contain the capability.

## Release checklist

Release artifacts contain the signed `xtool/iRing.ipa`. The release notes repeat the iLoader installation steps, Bluetooth and HealthKit permission requirements, and the official Samsung pairing/reset prerequisite. The tracked ring renders are included for the app and README banner; signing credentials and the proprietary app icon are never included.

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

The app's black, silver, and gold ring renders are tracked under `Resources/` and are bundled automatically by `xtool`; a fresh clone does not need a separate render download. The extracted app icon remains ignored because it is proprietary, and can still be imported locally with the script above.

## Related work

RingMote was used as an interoperability reference for the confirmed DATA-channel frames and battery parsing. See the [RingMote project](https://github.com/DaDevMikey/RingMote).
