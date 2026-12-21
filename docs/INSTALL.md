# iRing installation and first setup

## What this release is

iRing is an experimental native iOS companion for the Samsung Galaxy Ring. It uses CoreBluetooth directly; it does not depend on Samsung's Android services and it does not require the ring to appear in iOS Settings → Bluetooth.

The current release covers BLE pairing, SAP session startup, battery, device information, wear-state refresh, optional local gesture monitoring, and opt-in live heart-rate writes to Apple Health. Historical health synchronization, firmware installation, and Samsung camera/alarm actions are not included yet.

## Install with iLoader

The release artifact is `iRing.ipa`. The exact iLoader labels can vary by version, but the flow is:

1. Download `iRing.ipa` from the GitHub release assets.
2. Connect the iPhone by USB and unlock it.
3. Open iLoader and choose the connected iPhone.
4. Choose the IPA installation/import action and select `iRing.ipa`.
5. Complete iLoader's Apple ID/signing prompts. iOS apps must be signed for the target device; copying an IPA alone is not enough.
6. On the iPhone, if required, open Settings → General → VPN & Device Management and trust the developer profile.
7. Launch iRing and allow Bluetooth access.

If iLoader reports a signing or provisioning error, that is an Apple signing issue rather than a BLE protocol issue. The same IPA can be installed with another supported sideloader, but it still needs a valid signing path. For HealthKit, the signing team/App ID must have the HealthKit capability; free or non-HealthKit re-signing can strip `com.apple.developer.healthkit` even when the IPA was built with the entitlement file.

## First-time setup

1. Make sure the ring is not actively connected to another phone. If moving from Android, use Galaxy Wearable's official remove/reset flow first.
2. Put the ring in its charging case and enable Samsung's pairing mode.
3. Launch iRing. The first-launch wizard explains that iOS Bluetooth Settings does not need to discover the ring.
4. Tap Scan again if necessary and select the ring under Nearby rings.
5. Approve the iOS Bluetooth/security prompts.
6. Leave the ring near the iPhone while iRing discovers services and completes the SAP session.

## Enable Apple Health heart rate

After the ring reaches “Ready to use”:

1. Open Ring settings.
2. Under Apple Health, tap Authorize Apple Health.
3. Allow iRing to write heart-rate data in the Apple Health prompt.
4. Turn on Write heart rate.
5. Wear the ring and wait for a live heart-rate notification.

This release writes live heart-rate samples only. It does not import historical ring data, read existing Health data, or sync sleep, steps, SpO2, or stress.

## Tips and software update screens

The home screen shows the model-appropriate ring render with a subtle floating animation. Its Tips entry opens a dedicated guide with practical pairing, battery, heart-rate, gesture, and connection guidance. Ring settings → Software update opens a separate Samsung-style status window with centered checking/result text, the current firmware line, a check-again action, an explicit “Software update not available” result, and an Auto update preference screen. The current build reports FOTA discovery only; it does not install firmware.

The Health data section stores live heart-rate samples locally even when Apple Health is unavailable or not authorized. It shows a 24-hour summary and recent samples; use Clear local health history to remove that iRing-only data.

After the first successful selection, iRing stores the CoreBluetooth peripheral identifier locally and enables automatic reconnection by default. It first asks iOS for that known peripheral, then checks peripherals already connected to iOS that expose the ring DATA service. If neither is available, it waits for the user to scan; it never silently chooses an unknown nearby ring.

## Moving the ring to another phone

Use Settings → Prepare ring for pairing inside iRing. This disconnects iRing and clears iRing's remembered peripheral. It does not send an undocumented factory-reset opcode and cannot erase a BLE bond from iOS.

Then:

1. Remove/reset the ring through Samsung's official flow on the phone that currently owns it.
2. Turn Bluetooth off on that phone or keep it away from the ring.
3. Put the ring in its charging case and enable pairing mode.
4. Install or open iRing on the new phone and run the first-time setup.

## Troubleshooting

### “Encryption is insufficient”

This means the ring rejected the iPhone's encrypted link or the old bond is still being used. Do not keep pressing Retry. Remove/reset the ring through the official Samsung flow, disable Bluetooth on the old phone, restart the iPhone if necessary, and run setup again.

### The ring is not found

Keep the ring in pairing mode and close to the phone. iRing scans as a CoreBluetooth central, so the ring may be absent from Settings → Bluetooth while still being visible to the app.

### The app reconnects to the wrong ring

Use Settings → Prepare ring for pairing to clear iRing's remembered identifier, then scan and select the intended ring. iRing only auto-connects to its remembered identifier or an already-connected peripheral exposing the DATA service.

### Battery or wear state is unavailable

The ring may require an established SAP session and may not answer while it is in the case or changing pairing state. Wait for “Ready to use,” then use Check battery or tap Wear state in Settings. Unknown frames remain available under Settings → Debug.

## Building from source

Linux builds use xtool with a Darwin Swift SDK and an Apple signing path:

```bash
APPIMAGE_EXTRACT_AND_RUN=1 \
PATH="$HOME/.local/share/swiftly/toolchains/6.4.4/usr/bin:$PATH" \
xtool dev build --configuration release --ipa
```

The result is `xtool/iRing.ipa`. The repository includes the three ring renders used by the app and banner; it does not contain signing credentials or the proprietary app icon.
