# iRing architecture

## Runtime layers

`iRingApp.swift` creates the SwiftUI application and `ContentView` owns one shared `RingBLEManager` for the lifetime of the main view.

`ContentView.swift` is the user-facing manager UI:

- The first-launch sheet explains pairing and lists nearby ring candidates.
- The overview, connection, battery, and gesture cards expose supported controls.
- Settings contains pairing preparation, reconnect/autoconnect controls, and a Debug screen.
- Debug shows the last raw incoming packet, discovered services, session state, and standard Device Information values.
- The home device hero uses the tracked black/silver/gold ring renders with a subtle floating animation; the Tips page explains supported pairing, battery, heart-rate, gesture, and connection behavior.
- The Software Update window presents Samsung-style centered update status, current firmware, and auto-update preference UI while keeping FOTA writes disabled.

`RingBLEManager.swift` is the CoreBluetooth and protocol layer:

1. `CBCentralManager` starts on the main queue.
2. On Bluetooth readiness, the manager restores the remembered peripheral identifier or checks iOS's already-connected peripherals.
3. A first-time user explicitly scans and selects a ring. Unknown nearby rings are never auto-selected.
4. The selected `CBPeripheral` discovers all services and characteristics.
5. The DATA service chooses characteristics by their actual BLE properties, not Samsung's historical TX/RX labels.
6. Notifications are enabled, SAP hello/session setup is exchanged, and the manager marks the DATA channel ready.
7. Standard battery, heart-rate, and Device Information characteristics are handled separately from proprietary DATA frames.

## Autoconnect state

iRing stores only the CoreBluetooth peripheral UUID and setup-complete flag in `UserDefaults`. It does not store a Bluetooth password, SAP secret, health data, or raw packet history.

On launch and when the app returns to the foreground:

1. If automatic reconnection is enabled and a saved UUID exists, iRing calls `retrievePeripherals(withIdentifiers:)`.
2. If iOS already has a ring connected, iRing checks `retrieveConnectedPeripherals(withServices:)` for the DATA service.
3. If a candidate is found, the normal connect → discover → subscribe → SAP setup path runs.
4. If no candidate is found, the UI remains disconnected and asks the user to scan.

The Settings toggle can disable this behavior. It never makes iRing connect to an arbitrary ring without a user selection.

## BLE mapping

The primary proprietary service is:

`00001b1b-0000-1000-8000-00805f9b34fb`

The working DATA characteristics are selected by properties:

| Role | UUID | Required property |
| --- | --- | --- |
| Notify | `797ae4e9-2e58-4fe8-b48d-b5c79599fb9b` | `notify` |
| Write | `63e30bad-4206-4596-839f-e47cbf7a4b5d` | `writeWithoutResponse` |

This property-based selection is intentional because older Samsung enum names can appear reversed relative to the actual BLE behavior.

Standard services currently recognized:

| Service | Characteristic | Use |
| --- | --- | --- |
| `180F` | `2A19` | Battery Level read |
| `180D` | `2A37` | Heart-rate notification parser |
| `180A` | `2A29`, `2A24`, `2A26`, `2A27`, `2A28` | Manufacturer, model, firmware, hardware, software |

## SAP/session path

After DATA notifications are enabled, the manager waits for the ring's SAP hello frame. It then sends the currently confirmed identity acknowledgement, time synchronization, session configuration, channel configuration, and a wear-state subscription request. A control acknowledgement or the bounded fallback completes the session and requests battery data.

The session is considered ready when the DATA channel is usable, not when optional gesture monitoring is enabled. Gesture enable is user-triggered and can be rejected without preventing battery or other session features from working.

## Current command handling

| Action | Outgoing frame | Incoming handling |
| --- | --- | --- |
| Enable gesture monitoring | `16 16 00` | `16 16 40 ... 01` acknowledged; `... 00` rejected |
| Disable gesture monitoring | `16 16 01` | `16 16 41 ... 01` |
| Pinch event | — | `16 16 02` plus sequence; duplicate sequences are ignored |
| Battery | `0b 0b 03`, bounded fallbacks | `0b 0b 42` TLV; tag `05` is percentage |
| Wear refresh | `0b 0b 34` | `0b 0b 34 37 00/01` removed/on finger |

Unrecognized frames are logged, not interpreted speculatively. The app deliberately does not send a guessed factory-reset opcode.

## Security and privacy boundaries

CoreBluetooth and iOS own BLE pairing and encryption. iRing cannot directly delete an iOS bond or recover a stale bond in code. The safe recovery path is the official Samsung reset/pairing flow, followed by a fresh app scan.

## HealthKit integration

The first HealthKit integration is deliberately narrow:

1. `RingBLEManager` receives a standard `180D/2A37` heart-rate notification.
2. `ContentView` forwards the parsed BPM value to `HealthKitManager`.
3. The user must authorize Apple Health and enable `Write heart rate` in Ring settings.
4. `HealthKitManager` validates a 30–240 BPM range and writes an `HKQuantitySample` using counts/minute.
5. Identical values within 30 seconds are ignored to avoid duplicate samples during reconnects or repeated notifications.

The app requests only the heart-rate write type and does not read existing Health data or enable background delivery. Sleep, steps, SpO2, stress, and historical synchronization require additional confirmed protocol mappings before they should be exposed as HealthKit features.

The signed app also requires `com.apple.developer.healthkit`. The repository declares it in `iRing.entitlements` and points xtool at that file through `entitlementsPath`. A sideloader must preserve the entitlement and use a provisioning profile whose App ID has HealthKit enabled; source configuration alone cannot grant the capability.

## Local health data

Every valid live heart-rate value received by the ring is also stored in iRing's local `LocalHealthStore`, independent of HealthKit authorization. The Health data page shows the latest value, a 24-hour average, sample count, current wear state, and the most recent samples. The history is capped at 5,000 samples in `UserDefaults` and can be cleared from the page. Clearing it does not change Apple Health.

## Firmware update boundary

The ring may expose a Samsung FOTA service at `00001b1a-0000-1000-8000-00805f9b34fb`. iRing records whether that service and its characteristics were discovered and shows the current firmware revision when the Device Information Service exposes it. This is a safe discovery/status feature only.

iRing does not currently send firmware metadata, image chunks, CRCs, installation commands, or reboot commands. Firmware updates are a high-risk operation: a future implementation needs a ring-specific capture, image provenance/signature requirements, transfer framing, interruption recovery, and a tested rollback path before enabling writes.
