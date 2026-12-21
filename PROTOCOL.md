# Galaxy Ring protocol research notes

## BLE transport

The ring exposes a custom DATA service:

`00001b1b-0000-1000-8000-00805f9b34fb`

The notify characteristic is selected by the `.notify` property and currently resolves to:

`797ae4e9-2e58-4fe8-b48d-b5c79599fb9b`

The write characteristic is selected by `.writeWithoutResponse` and currently resolves to:

`63e30bad-4206-4596-839f-e47cbf7a4b5d`

Characteristic names must not be trusted as TX/RX direction indicators.

## Confirmed working application flow

The current iRing implementation has been tested against the paired ring for the following flow:

1. CoreBluetooth discovers or restores the ring and establishes the encrypted link.
2. iRing subscribes to the DATA notify characteristic and waits for the SAP hello.
3. iRing sends the confirmed identity acknowledgement, time sync, session configuration, and channel configuration frames.
4. The DATA channel is marked ready after the control acknowledgement or bounded setup fallback.
5. Standard battery/device-information/heart-rate services are handled alongside the proprietary DATA channel.

The app persists the selected CoreBluetooth peripheral identifier and can reconnect to it. It also checks iOS's already-connected peripherals by the DATA service before asking the user to scan.

## Known frames

The first two bytes identify the known DATA frame families. `16 16` is used for gesture control and pinch notifications. `0b 0b` is used for battery information.

Battery tag/value pairs are two bytes each. Tag `05` is the ring battery percentage; tag `06` is charging state (`00` false, `01` true).

Wear state is requested/subscribed with `0b 0b 34`. The confirmed response form is `0b 0b 34 37 00` for removed and `0b 0b 34 37 01` for on finger.

Gesture control uses `16 16 00` to enable and `16 16 01` to disable. Pinches arrive as `16 16 02` followed by sequence bytes; iRing deduplicates repeated sequences. Enable and disable acknowledgements are `16 16 40 ... 01` and `16 16 41 ... 01` respectively.

The standard Heart Rate Service is `180D`, characteristic `2A37`, with notifications. iRing parses the flags byte for 8-bit or 16-bit BPM values. When the user authorizes HealthKit and enables writes, each valid live BPM value is stored as an Apple Health heart-rate quantity with a short duplicate guard.

## Confirmed app features

- First-time setup with explicit nearby-ring selection.
- Automatic reconnection to the remembered ring and detection of a ring already connected by iOS.
- Encrypted BLE bonding through CoreBluetooth.
- SAP session startup and DATA-channel readiness.
- Battery reads and custom battery fallback.
- Device information reads for manufacturer, model, and revision fields when exposed.
- Wear-state refresh and removed/on-finger decoding.
- Optional local double-pinch monitoring.
- Opt-in Apple Health heart-rate writes from `180D/2A37`.

These are separate from features still under research: historical health synchronization, sleep/SpO2/steps mapping, firmware update, device settings, and a verified factory-reset command.

## Authentication boundary

CoreBluetooth performs the BLE link encryption/bonding when the protected characteristic is accessed. A successful CCCD subscription means the iPhone has an authenticated BLE link. That is distinct from Samsung's higher-level Accessory Protocol session, which is not yet fully mapped here.

## Capture plan

Future captures should label:

1. Android app launch and ring connection
2. Wear-state changes
3. Battery refresh
4. Device-information/settings reads
5. Firmware/version checks
6. Health/sleep sync

Only frames observed in a capture or confirmed by decompiled code should be promoted into command definitions.
