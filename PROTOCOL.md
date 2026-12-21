# Galaxy Ring protocol research notes

## BLE transport

The ring exposes a custom DATA service:

`00001b1b-0000-1000-8000-00805f9b34fb`

The notify characteristic is selected by the `.notify` property and currently resolves to:

`797ae4e9-2e58-4fe8-b48d-b5c79599fb9b`

The write characteristic is selected by `.writeWithoutResponse` and currently resolves to:

`63e30bad-4206-4596-839f-e47cbf7a4b5d`

Characteristic names must not be trusted as TX/RX direction indicators.

## Known frames

The first two bytes identify the known DATA frame families. `16 16` is used for gesture control and pinch notifications. `0b 0b` is used for battery information.

Battery tag/value pairs are two bytes each. Tag `05` is the ring battery percentage; tag `06` is charging state (`00` false, `01` true).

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
