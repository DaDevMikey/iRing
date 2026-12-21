# iRing v0.2.0

## Install

1. Download `iRing.ipa` from the release assets.
2. Connect and unlock the iPhone over USB.
3. Open iLoader, select the iPhone, choose the IPA install/import action, and select `iRing.ipa`.
4. Complete iLoader's Apple ID/signing prompts.
5. If iOS asks for trust, use Settings → General → VPN & Device Management.
6. Launch iRing and allow Bluetooth access.

## First connection

The first launch opens a setup wizard. Put the ring in its charging case and enable pairing mode, then choose the ring from Nearby rings. iRing scans as a CoreBluetooth central, so the ring does not have to appear in iOS Bluetooth Settings.

After selection, iRing remembers the CoreBluetooth peripheral identifier and reconnects automatically when iOS already knows or is currently connected to that ring. Automatic reconnection can be disabled under Ring settings.

When moving the ring from another phone, use Samsung's official Galaxy Wearable remove/reset flow first. Settings → Prepare ring for pairing in iRing disconnects the app and clears its remembered identifier; it does not guess or send a destructive factory-reset opcode.

## Included

- First-time setup and explicit nearby-ring selection.
- Remembered-ring autoconnect and detection of already-connected CoreBluetooth peripherals.
- SAP session startup over the confirmed DATA channel.
- Battery, device information, wear-state refresh, and optional local gesture monitoring.
- Settings → Debug with discovered services, session state, and latest incoming packet.
- Full installation and architecture documentation in `docs/INSTALL.md` and `docs/ARCHITECTURE.md`.

## Not included yet

HealthKit/Apple Health integration, historical health synchronization, firmware updates, and Samsung-specific camera/alarm receivers are intentionally deferred. Heart-rate parsing remains in the protocol layer while the health model and permission flow are designed for a later release.

## Troubleshooting

If the app reports “Encryption is insufficient,” remove/reset the ring through Samsung's official flow, turn Bluetooth off on the old phone, restart the iPhone if necessary, and run the iRing setup wizard again. Repeated retries cannot repair a stale BLE bond.
