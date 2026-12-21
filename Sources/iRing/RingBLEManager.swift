import CoreBluetooth
import Foundation
import Combine

final class RingBLEManager: NSObject, ObservableObject {
    private let dataServiceUUID = CBUUID(string: "00001b1b-0000-1000-8000-00805f9b34fb")
    private let notifyUUID = CBUUID(string: "797ae4e9-2e58-4fe8-b48d-b5c79599fb9b")
    private let writeUUID = CBUUID(string: "63e30bad-4206-4596-839f-e47cbf7a4b5d")
    private let batteryServiceUUID = CBUUID(string: "180f")
    private let batteryLevelUUID = CBUUID(string: "2a19")
    private let deviceInformationUUID = CBUUID(string: "180a")
    private let manufacturerUUID = CBUUID(string: "2a29")
    private let modelNumberUUID = CBUUID(string: "2a24")
    private let firmwareRevisionUUID = CBUUID(string: "2a26")
    private let hardwareRevisionUUID = CBUUID(string: "2a27")
    private let softwareRevisionUUID = CBUUID(string: "2a28")

    @Published private(set) var status = "Bluetooth is starting…"
    @Published private(set) var isConnected = false
    @Published private(set) var isReady = false
    @Published private(set) var batteryLevel: Int?
    @Published private(set) var deviceName = "Galaxy Ring"
    @Published private(set) var ringModel = "Galaxy Ring"
    @Published private(set) var ringColor = "Titanium Black"
    @Published private(set) var ringImageName = "RingTitaniumBlack"
    @Published private(set) var wearState = "Unknown"
    @Published private(set) var sessionState = "Not started"
    @Published private(set) var manufacturer = "—"
    @Published private(set) var modelNumber = "—"
    @Published private(set) var firmwareRevision = "—"
    @Published private(set) var hardwareRevision = "—"
    @Published private(set) var softwareRevision = "—"
    @Published private(set) var discoveredServices = "—"
    @Published private(set) var gesturesEnabled = false
    @Published private(set) var lastPinchTimestamp: Date?
    @Published private(set) var lastRawLog = "—"

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var notifyCharacteristic: CBCharacteristic?
    private var writeCharacteristic: CBCharacteristic?
    private var standardBatteryCharacteristic: CBCharacteristic?
    private var lastPinchSequence: Data?
    private var batteryRequestedAfterGestureEnable = false

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func scanAndConnect() {
        guard central.state == .poweredOn else {
            status = "Bluetooth is not powered on."
            return
        }

        disconnect()
        status = "Scanning for a Galaxy Ring…"
        central.scanForPeripherals(
            // The ring may expose the DATA service only after connection and
            // therefore omit it from the advertising packet.
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
    }

    func disconnect() {
        central.stopScan()
        if let peripheral {
            if isReady { disableGestures() }
            central.cancelPeripheralConnection(peripheral)
        }
        isReady = false
        status = "Disconnected"
        sessionState = "Not started"
    }

    func requestBattery() {
        if let peripheral, let characteristic = standardBatteryCharacteristic {
            status = "Reading standard battery characteristic…"
            peripheral.readValue(for: characteristic)
            return
        }
        write(Data([0x0b, 0x0b, 0x02]), description: "battery request")
    }

    func retryNotifications() {
        guard let peripheral, let notifyCharacteristic else {
            status = "Cannot retry notifications: notify characteristic is unavailable."
            return
        }
        status = "Retrying ring notification subscription…"
        peripheral.setNotifyValue(true, for: notifyCharacteristic)
    }

    func enableGestures() {
        write(Data([0x16, 0x16, 0x00]), description: "enable gestures")
    }

    func disableGestures() {
        write(Data([0x16, 0x16, 0x01]), description: "disable gestures")
        gesturesEnabled = false
    }

    private func write(_ value: Data, description: String) {
        guard let peripheral, let characteristic = writeCharacteristic else {
            status = "Cannot send \(description): write characteristic is unavailable."
            return
        }
        guard characteristic.properties.contains(.writeWithoutResponse) else {
            status = "Write characteristic does not support writeWithoutResponse."
            return
        }
        peripheral.writeValue(value, for: characteristic, type: .withoutResponse)
        status = "Sent \(description): \(value.hexString); waiting for response…"
    }

    private func handle(_ value: Data) {
        lastRawLog = value.hexString
        guard value.count >= 3 else {
            status = "Received a short frame."
            return
        }

        let bytes = [UInt8](value)
        if bytes[0] == 0x16, bytes[1] == 0x16 {
            switch bytes[2] {
            case 0x02:
                let sequence = Data(value.dropFirst(3))
                if !sequence.isEmpty, sequence == lastPinchSequence {
                    status = "Ignored duplicate pinch frame."
                } else {
                    lastPinchSequence = sequence.isEmpty ? nil : sequence
                    lastPinchTimestamp = Date()
                    status = "Pinch notification received."
                }
            case 0x40 where bytes.count > 4:
                gesturesEnabled = bytes[4] == 0x01
                if gesturesEnabled {
                    status = "Gesture enable acknowledged; reading battery…"
                    if batteryRequestedAfterGestureEnable {
                        batteryRequestedAfterGestureEnable = false
                        requestBattery()
                    }
                } else {
                    status = "Gesture enable rejected."
                }
            case 0x41 where bytes.count > 4, 0x01 where bytes.count == 3:
                gesturesEnabled = false
                status = "Gesture disable acknowledged."
            default:
                status = "Received an unsupported gesture-channel frame; see Settings → Debug."
            }
            return
        }

        guard bytes[0] == 0x0b, bytes[1] == 0x0b,
              (bytes[2] & 0xbf) == 0x02 else {
            status = "Received an unsupported ring frame; see Settings → Debug for its hex payload."
            return
        }

        var index = 3
        var foundBattery = false
        while index + 1 < bytes.count {
            if bytes[index] == 0x05, bytes[index + 1] <= 100 {
                batteryLevel = Int(bytes[index + 1])
                foundBattery = true
            }
            index += 2
        }
        status = foundBattery
            ? "Battery updated to \(batteryLevel ?? 0)%."
            : "Battery response received without a percentage; see Settings → Debug."
    }
}

extension RingBLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            status = "Bluetooth is ready."
        case .poweredOff:
            status = "Bluetooth is off."
        case .unauthorized:
            status = "Bluetooth permission was denied."
        case .unsupported:
            status = "Bluetooth LE is unsupported."
        case .resetting:
            status = "Bluetooth is resetting."
        case .unknown:
            status = "Bluetooth state is unknown."
        @unknown default:
            status = "Bluetooth state is unavailable."
        }
    }

    func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let advertisedServices = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let advertisedName = (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
            ?? peripheral.name
            ?? ""
        if !advertisedName.isEmpty {
            deviceName = advertisedName
            updateRingAppearance(using: advertisedName)
        }
        let looksLikeRing = advertisedName.localizedCaseInsensitiveContains("ring")
            || advertisedServices.contains(dataServiceUUID)
        guard looksLikeRing else {
            status = "Scanning… found \(advertisedName.isEmpty ? "unnamed BLE device" : advertisedName)."
            return
        }

        central.stopScan()
        self.peripheral = peripheral
        peripheral.delegate = self
        status = "Found \(advertisedName.isEmpty ? "unnamed ring" : advertisedName); connecting…"
        central.connect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        isConnected = true
        isReady = false
        sessionState = "BLE connected; SAP session not negotiated"
        status = "Connected; discovering services…"
        if let name = peripheral.name, !name.isEmpty {
            deviceName = name
            updateRingAppearance(using: name)
        }
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        isReady = false
        sessionState = "Disconnected"
        gesturesEnabled = false
        notifyCharacteristic = nil
        writeCharacteristic = nil
        standardBatteryCharacteristic = nil
        batteryRequestedAfterGestureEnable = false
        status = error.map { "Disconnected: \($0.localizedDescription)" } ?? "Disconnected"
    }
}

extension RingBLEManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else {
            status = "DATA service discovery failed."
            return
        }
        discoveredServices = services.map(\.uuid.uuidString).joined(separator: ", ")
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didDiscoverCharacteristicsFor service: CBService,
        error: Error?
    ) {
        guard error == nil else {
            status = "Characteristic discovery failed: \(error!.localizedDescription)"
            return
        }

        let characteristics = service.characteristics ?? []

        if service.uuid == batteryServiceUUID,
           let characteristic = characteristics.first(where: { $0.uuid == batteryLevelUUID }) {
            standardBatteryCharacteristic = characteristic
            peripheral.readValue(for: characteristic)
        }

        for characteristic in characteristics where service.uuid == deviceInformationUUID {
            peripheral.readValue(for: characteristic)
        }

        guard service.uuid == dataServiceUUID else { return }
        // Do not trust Samsung's TX/RX enum names. Match by actual properties.
        for characteristic in characteristics {
            if characteristic.properties.contains(.notify) {
                notifyCharacteristic = characteristic
            }
            if characteristic.properties.contains(.writeWithoutResponse) {
                writeCharacteristic = characteristic
            }
        }

        guard let notifyCharacteristic, writeCharacteristic != nil else {
            status = "DATA service lacks notify/writeWithoutResponse characteristics."
            return
        }
        status = "Found notify/write characteristics; subscribing to notifications…"
        peripheral.setNotifyValue(true, for: notifyCharacteristic)
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateNotificationStateFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard characteristic.uuid == notifyUUID else { return }
        guard error == nil, characteristic.isNotifying else {
            let detail = error?.localizedDescription ?? "the ring did not enable notifications"
            isReady = false
            sessionState = "BLE connected, but characteristic authentication failed"
            status = "Could not subscribe to ring notifications: \(detail)"
            return
        }
        isReady = true
        sessionState = "BLE DATA channel ready; SAP session not negotiated"
        status = "Subscribed; enabling gestures…"
        batteryRequestedAfterGestureEnable = true
        enableGestures()
    }

    func peripheral(
        _ peripheral: CBPeripheral,
        didUpdateValueFor characteristic: CBCharacteristic,
        error: Error?
    ) {
        guard error == nil else {
            status = "Read \(characteristic.uuid.uuidString) failed: \(error!.localizedDescription)"
            return
        }
        guard let value = characteristic.value else { return }
        if characteristic.uuid != notifyUUID {
            handleStandardCharacteristicValue(characteristic, value: value)
            return
        }
        handle(value)
    }

    private func handleStandardCharacteristicValue(_ characteristic: CBCharacteristic, value: Data) {
        if characteristic.uuid == batteryLevelUUID, let level = value.first {
            batteryLevel = min(Int(level), 100)
            status = "Standard battery level: \(batteryLevel ?? 0)%."
            return
        }
        let text = String(data: value, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            ?? value.map { String(format: "%02x", $0) }.joined(separator: " ")
        if characteristic.uuid == manufacturerUUID { manufacturer = text }
        if characteristic.uuid == modelNumberUUID {
            modelNumber = text
            ringModel = text.isEmpty ? "Galaxy Ring" : text
            updateRingAppearance(using: text)
        }
        if characteristic.uuid == firmwareRevisionUUID { firmwareRevision = text }
        if characteristic.uuid == hardwareRevisionUUID { hardwareRevision = text }
        if characteristic.uuid == softwareRevisionUUID { softwareRevision = text }
        status = "Read device information: \(characteristic.uuid.uuidString)."
    }

    private func updateRingAppearance(using value: String) {
        let normalized = value.lowercased()
        if normalized.contains("silver") || normalized.contains("titanium white") {
            ringColor = "Titanium Silver"
            ringImageName = "RingTitaniumSilver"
        } else {
            ringColor = "Titanium Black"
            ringImageName = "RingTitaniumBlack"
        }
    }
}

private extension Data {
    var hexString: String {
        map { String(format: "%02x", $0) }.joined(separator: " ")
    }
}
