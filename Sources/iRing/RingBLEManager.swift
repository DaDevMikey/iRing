import CoreBluetooth
import Foundation
import Combine

struct RingDeviceCandidate: Identifiable {
    let id: UUID
    let name: String
    let rssi: Int
}

final class RingBLEManager: NSObject, ObservableObject {
    private let dataServiceUUID = CBUUID(string: "00001b1b-0000-1000-8000-00805f9b34fb")
    private let fotaServiceUUID = CBUUID(string: "00001b1a-0000-1000-8000-00805f9b34fb")
    private let notifyUUID = CBUUID(string: "797ae4e9-2e58-4fe8-b48d-b5c79599fb9b")
    private let writeUUID = CBUUID(string: "63e30bad-4206-4596-839f-e47cbf7a4b5d")
    private let batteryServiceUUID = CBUUID(string: "180f")
    private let batteryLevelUUID = CBUUID(string: "2a19")
    private let heartRateServiceUUID = CBUUID(string: "180d")
    private let heartRateMeasurementUUID = CBUUID(string: "2a37")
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
    @Published private(set) var heartRate: Int?
    @Published private(set) var deviceName = "Galaxy Ring"
    @Published private(set) var ringModel = "Galaxy Ring"
    @Published private(set) var ringColor = "Titanium Black"
    @Published private(set) var ringImageName = "RingTitaniumBlack.jpg"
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
    @Published private(set) var discoveredDevices: [RingDeviceCandidate] = []
    @Published private(set) var pairingRecoveryMessage: String?
    @Published private(set) var fotaAvailable = false
    @Published private(set) var fotaCharacteristics = "—"
    @Published private(set) var softwareUpdateStatus = "Not checked"
    @Published var autoConnectEnabled: Bool {
        didSet { UserDefaults.standard.set(autoConnectEnabled, forKey: Self.autoConnectKey) }
    }

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var notifyCharacteristic: CBCharacteristic?
    private var writeCharacteristic: CBCharacteristic?
    private var standardBatteryCharacteristic: CBCharacteristic?
    private var lastPinchSequence: Data?
    private var batteryRequestedAfterGestureEnable = false
    private var sapHandshakeSent = false
    private var sapControlAcknowledged = false
    private var gestureEnableSent = false
    private var batteryRequestID = 0
    private var scanPeripherals: [UUID: CBPeripheral] = [:]
    private var didStart = false
    private var isAutoConnecting = false

    private static let savedPeripheralKey = "iRing.savedPeripheralIdentifier"
    private static let setupCompleteKey = "iRing.initialSetupComplete"
    private static let autoConnectKey = "iRing.autoConnectEnabled"

    override init() {
        autoConnectEnabled = UserDefaults.standard.object(forKey: Self.autoConnectKey) as? Bool ?? true
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    var hasCompletedInitialSetup: Bool {
        UserDefaults.standard.bool(forKey: Self.setupCompleteKey)
    }

    func start() {
        didStart = true
        attemptAutoConnectIfPossible()
    }

    func appBecameActive() {
        attemptAutoConnectIfPossible()
    }

    func scanAndConnect() {
        guard central.state == .poweredOn else {
            status = "Bluetooth is not powered on."
            return
        }

        disconnect(clearSelection: false)
        discoveredDevices = []
        scanPeripherals.removeAll()
        pairingRecoveryMessage = nil
        status = "Scanning for a Galaxy Ring…"
        central.scanForPeripherals(
            // The ring may expose the DATA service only after connection and
            // therefore omit it from the advertising packet.
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: false]
        )
    }

    func connect(to candidateID: UUID) {
        guard central.state == .poweredOn else {
            status = "Bluetooth is not powered on."
            return
        }
        guard let peripheral = scanPeripherals[candidateID] else {
            status = "That ring is no longer available. Scan again."
            return
        }
        remember(peripheral)
        connect(to: peripheral)
    }

    func stopScanning() {
        central.stopScan()
        if !discoveredDevices.isEmpty, !isConnected {
            status = "Select a ring to continue."
        }
    }

    func disconnect(clearSelection: Bool = true) {
        central.stopScan()
        if let peripheral {
            if gesturesEnabled { disableGestures() }
            central.cancelPeripheralConnection(peripheral)
        }
        isReady = false
        status = "Disconnected"
        sessionState = "Not started"
        if clearSelection {
            discoveredDevices = []
            scanPeripherals.removeAll()
        }
    }

    /// Stops iRing's connection and gives the user the official, safe pairing steps.
    /// CoreBluetooth cannot remove a ring bond, and no unverified destructive opcode
    /// is sent here.
    func prepareForPairing() {
        disconnect()
        UserDefaults.standard.removeObject(forKey: Self.savedPeripheralKey)
        UserDefaults.standard.set(false, forKey: Self.setupCompleteKey)
        pairingRecoveryMessage = nil
        status = "Ready for pairing: place the ring in its charging case and use the official pairing flow."
    }

    func requestBattery() {
        if let peripheral, let characteristic = standardBatteryCharacteristic {
            status = "Reading standard battery characteristic…"
            peripheral.readValue(for: characteristic)
            return
        }
        // Channel 11 message 3 is the battery-sync request used by the ring's
        // current firmware. Message 2 is a related settings request and may be
        // silently ignored even though it has appeared in older captures.
        batteryRequestID += 1
        let requestID = batteryRequestID
        write(Data([0x0b, 0x0b, 0x03]), description: "battery request")
        scheduleBatteryFallback(requestID: requestID,
                                value: Data([0x0b, 0x0b, 0x03, 0x20, 0x01]),
                                after: 0.75)
        scheduleBatteryFallback(requestID: requestID,
                                value: Data([0x0b, 0x0b, 0x02]),
                                after: 1.50)
    }

    func retryNotifications() {
        guard let peripheral, let notifyCharacteristic else {
            status = "Cannot retry notifications: notify characteristic is unavailable."
            return
        }
        status = "Retrying ring notification subscription…"
        peripheral.setNotifyValue(true, for: notifyCharacteristic)
    }

    func refreshWearState() {
        guard isReady else {
            status = "Cannot refresh wear state until the ring session is ready."
            return
        }
        write(Data([0x0b, 0x0b, 0x34]), description: "wear-state refresh")
    }

    func checkForSoftwareUpdate() {
        guard isConnected else {
            softwareUpdateStatus = "Connect the ring before checking."
            status = softwareUpdateStatus
            return
        }
        if fotaAvailable {
            softwareUpdateStatus = "FOTA service detected; update metadata is not exposed yet."
        } else {
            softwareUpdateStatus = "No FOTA service was exposed by this ring session."
        }
        status = softwareUpdateStatus
    }

    func enableGestures() {
        beginGestureEnable()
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
                    isReady = true
                    sessionState = "SAP session negotiated; DATA channel ready"
                    status = "Gesture enable acknowledged; reading battery…"
                    if batteryRequestedAfterGestureEnable {
                        batteryRequestedAfterGestureEnable = false
                        requestBattery()
                    }
                } else {
                    isReady = true
                    sessionState = "SAP session negotiated; DATA channel ready"
                    gestureEnableSent = false
                    status = "Gesture enable rejected; DATA channel is ready. Tap Turn on to retry."
                    if batteryRequestedAfterGestureEnable {
                        batteryRequestedAfterGestureEnable = false
                        requestBattery()
                    }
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
              [0x02, 0x03].contains(bytes[2] & 0x3f) else {
            if bytes[0] == 0x0b, bytes[1] == 0x0b,
               (bytes[2] & 0x3f) == 0x34, bytes.count >= 5, bytes[3] == 0x37 {
                wearState = bytes[4] == 0x01 ? "On finger" : "Removed"
                status = "Wear state: \(wearState)."
                return
            }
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
        if foundBattery { batteryRequestID += 1 }
    }
}

extension RingBLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            status = "Bluetooth is ready."
            if didStart { attemptAutoConnectIfPossible() }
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

        let candidate = RingDeviceCandidate(
            id: peripheral.identifier,
            name: advertisedName.isEmpty ? "Galaxy Ring" : advertisedName,
            rssi: RSSI.intValue
        )
        scanPeripherals[peripheral.identifier] = peripheral
        if let index = discoveredDevices.firstIndex(where: { $0.id == candidate.id }) {
            discoveredDevices[index] = candidate
        } else {
            discoveredDevices.append(candidate)
        }
        status = "Found \(candidate.name). Select it to connect."
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        pairingRecoveryMessage = nil
        isAutoConnecting = false
        remember(peripheral)
        isConnected = true
        isReady = false
        sessionState = "BLE connected; SAP session not negotiated"
        sapHandshakeSent = false
        sapControlAcknowledged = false
        gestureEnableSent = false
        status = "Connected; discovering services…"
        if let name = peripheral.name, !name.isEmpty {
            deviceName = name
            updateRingAppearance(using: name)
        }
        peripheral.delegate = self
        peripheral.discoverServices(nil)
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        isReady = false
        sessionState = "Pairing required"
        reportPairingError(error, prefix: "Could not connect")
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
        sapHandshakeSent = false
        sapControlAcknowledged = false
        gestureEnableSent = false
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
        fotaAvailable = services.contains(where: { $0.uuid == fotaServiceUUID })
        if fotaAvailable {
            softwareUpdateStatus = "FOTA service discovered; transfer protocol not enabled."
        } else {
            softwareUpdateStatus = "FOTA service not exposed."
        }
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

        if service.uuid == fotaServiceUUID {
            fotaAvailable = true
            fotaCharacteristics = characteristics
                .map { "\($0.uuid.uuidString) [\($0.properties)]" }
                .joined(separator: ", ")
            softwareUpdateStatus = "FOTA service discovered; transfer protocol not enabled."
        }

        if service.uuid == batteryServiceUUID,
           let characteristic = characteristics.first(where: { $0.uuid == batteryLevelUUID }) {
            standardBatteryCharacteristic = characteristic
            peripheral.readValue(for: characteristic)
        }

        for characteristic in characteristics where service.uuid == deviceInformationUUID {
            peripheral.readValue(for: characteristic)
        }

        if service.uuid == heartRateServiceUUID,
           let characteristic = characteristics.first(where: { $0.uuid == heartRateMeasurementUUID }),
           characteristic.properties.contains(.notify) {
            peripheral.setNotifyValue(true, for: characteristic)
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
        if characteristic.uuid == heartRateMeasurementUUID {
            if error == nil, characteristic.isNotifying {
                status = "Heart-rate notifications enabled."
            }
            return
        }
        guard characteristic.uuid == notifyUUID else { return }
        guard error == nil, characteristic.isNotifying else {
            let detail = error?.localizedDescription ?? "the ring did not enable notifications"
            isReady = false
            sessionState = "BLE connected, but characteristic authentication failed"
            reportPairingError(error, prefix: "Could not subscribe to ring notifications: \(detail)")
            return
        }
        isReady = false
        sessionState = "BLE DATA channel ready; waiting for SAP hello"
        status = "Subscribed; waiting for SAP handshake…"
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
        lastRawLog = value.hexString
        if characteristic.uuid == heartRateMeasurementUUID {
            parseHeartRate(value)
            return
        }
        if characteristic.uuid != notifyUUID {
            handleStandardCharacteristicValue(characteristic, value: value)
            return
        }
        if value.first == 0xa7 {
            handleSAPHello(value)
            return
        }
        if value.count >= 3, value[0] == 0x01, value[1] == 0x01 {
            if value[2] == 0x41 {
                parseIdentityStrings(from: value)
                parseDeviceInfoTLV(from: value)
                status = "SAP device information received."
            } else if value[2] == 0x43 {
                sapControlAcknowledged = true
                finishSAPSetup()
            }
            return
        }
        handle(value)
    }

    private func handleSAPHello(_ value: Data) {
        lastRawLog = value.hexString
        parseIdentityStrings(from: value)
        guard !sapHandshakeSent else { return }
        sapHandshakeSent = true
        sapControlAcknowledged = false
        gestureEnableSent = false
        sessionState = "SAP hello received; negotiating session"
        status = "SAP hello received; sending identity and time sync…"

        write(Self.sapIdentityAcknowledgement, description: "SAP identity acknowledgement")
        scheduleSAPWrite(Self.sapTimeSync(), after: 0.12, description: "SAP time sync")
        scheduleSAPWrite(Data([0x01, 0x01, 0x01, 0x04, 0x02, 0x05, 0x00, 0x10]),
                         after: 0.24, description: "SAP session configuration")
        scheduleSAPWrite(Data([0x01, 0x01, 0x02, 0x01, 0x01]),
                         after: 0.36, description: "SAP channel configuration")
        scheduleSAPWrite(Data([0x0b, 0x0b, 0x34]),
                         after: 0.48, description: "wear-state subscription")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.00) { [weak self] in
            guard let self, self.isConnected, self.sapHandshakeSent, !self.isReady else { return }
            self.finishSAPSetup()
        }
    }

    private func finishSAPSetup() {
        guard isConnected, sapHandshakeSent else { return }
        isReady = true
        sessionState = "SAP session negotiated; DATA channel ready"
        status = "SAP session ready; requesting battery…"
        requestBattery()
    }

    private func beginGestureEnable() {
        guard isConnected, sapHandshakeSent, !gestureEnableSent else { return }
        gestureEnableSent = true
        isReady = false
        sessionState = sapControlAcknowledged
            ? "SAP session negotiated; enabling gestures"
            : "SAP session negotiated; requesting gestures"
        status = "Enabling gestures…"
        batteryRequestedAfterGestureEnable = true
        write(Data([0x16, 0x16, 0x00]), description: "enable gestures")
    }

    private func scheduleSAPWrite(_ value: Data, after delay: TimeInterval, description: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.isConnected, self.sapHandshakeSent else { return }
            self.write(value, description: description)
        }
    }

    private func scheduleBatteryFallback(requestID: Int, value: Data, after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self,
                  self.isConnected,
                  self.batteryLevel == nil || self.batteryRequestID == requestID else { return }
            self.write(value, description: "battery fallback request")
        }
    }

    private func parseIdentityStrings(from value: Data) {
        for text in value.printableASCIIStrings {
            if text.localizedCaseInsensitiveContains("Samsung Electronics") {
                manufacturer = text
            } else if text.localizedCaseInsensitiveContains("Galaxy Ring") {
                deviceName = text
                ringModel = "Galaxy Ring"
                updateRingAppearance(using: text)
            } else if text.localizedCaseInsensitiveContains("WWU") {
                firmwareRevision = text
            } else if text.hasPrefix("SM-") ||
                        (text.first == "Q" && text.count == 4 && text.dropFirst().allSatisfy { $0.isNumber }) {
                modelNumber = text
            }
        }
    }

    private func parseDeviceInfoTLV(from value: Data) {
        guard value.count > 4 else { return }
        var index = 4
        while index + 1 < value.count {
            let tag = value[index]
            let length = Int(value[index + 1])
            index += 2
            guard length > 0, index + length <= value.count else { break }
            let field = Data(value[index..<(index + length)])
            let text = String(data: field, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
            if let text, !text.isEmpty {
                switch tag {
                case 0x02:
                    deviceName = text
                    ringModel = "Galaxy Ring"
                case 0x03:
                    modelNumber = text
                case 0x05:
                    firmwareRevision = text
                case 0x0c:
                    softwareRevision = text
                case 0x0d:
                    hardwareRevision = text
                default:
                    break
                }
            }
            index += length
        }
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

    private func parseHeartRate(_ value: Data) {
        guard let flags = value.first else { return }
        if flags & 0x01 == 0 {
            guard value.count >= 2 else { return }
            heartRate = Int(value[1])
        } else {
            guard value.count >= 3 else { return }
            heartRate = Int(value[1]) | (Int(value[2]) << 8)
        }
        status = "Heart rate updated to \(heartRate ?? 0) BPM."
    }

    private func updateRingAppearance(using value: String) {
        let normalized = value.lowercased()
        if normalized.contains("gold") || normalized.contains("titanium gold") {
            ringColor = "Titanium Gold"
            ringImageName = "RingTitaniumGold.jpg"
        } else if normalized.contains("silver") || normalized.contains("titanium white") {
            ringColor = "Titanium Silver"
            ringImageName = "RingTitaniumSilver.jpg"
        } else {
            ringColor = "Titanium Black"
            ringImageName = "RingTitaniumBlack.jpg"
        }
    }

    private func attemptAutoConnectIfPossible() {
        guard didStart, autoConnectEnabled, central.state == .poweredOn,
              !isConnected, !isAutoConnecting else { return }

        if let saved = savedPeripheralIdentifier {
            let peripherals = central.retrievePeripherals(withIdentifiers: [saved])
            if let peripheral = peripherals.first {
                isAutoConnecting = true
                status = "Reconnecting to your ring…"
                connect(to: peripheral)
                return
            }
        }

        let connected = central.retrieveConnectedPeripherals(withServices: [dataServiceUUID])
        if let peripheral = connected.first {
            isAutoConnecting = true
            status = "Found an already-connected ring; starting iRing…"
            remember(peripheral)
            connect(to: peripheral)
            return
        }

        if hasCompletedInitialSetup {
            status = "Ring is not connected; tap Connect to scan."
        } else {
            status = "Welcome to iRing. Use Connect to set up your ring."
        }
    }

    private var savedPeripheralIdentifier: UUID? {
        guard let value = UserDefaults.standard.string(forKey: Self.savedPeripheralKey) else { return nil }
        return UUID(uuidString: value)
    }

    private func remember(_ peripheral: CBPeripheral) {
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: Self.savedPeripheralKey)
        UserDefaults.standard.set(true, forKey: Self.setupCompleteKey)
    }

    private func connect(to peripheral: CBPeripheral) {
        central.stopScan()
        self.peripheral = peripheral
        peripheral.delegate = self
        status = "Connecting to \(peripheral.name ?? "Galaxy Ring")…"
        central.connect(peripheral)
    }

    private func reportPairingError(_ error: Error?, prefix: String) {
        let nsError = error as NSError?
        // CoreBluetooth reports stale-bond failures using several adjacent
        // CBError codes depending on whether the failure occurs at connect or
        // characteristic security negotiation.
        let pairingFailureCodes: Set<Int> = [15, 16, 17, 18]
        let isPairingFailure = nsError.map { pairingFailureCodes.contains($0.code) } ?? false
        let mentionsSecurity = nsError?.localizedDescription.localizedCaseInsensitiveContains("encrypt") == true
            || nsError?.localizedDescription.localizedCaseInsensitiveContains("auth") == true
        if isPairingFailure || mentionsSecurity {
            pairingRecoveryMessage = "The iPhone and ring do not share a usable encryption bond. Forget/remove the ring on the phone that currently owns it, use Samsung's official ring reset/pairing flow in the charging case, then scan again in iRing."
            status = "Encryption is insufficient. Prepare the ring for pairing, then scan again."
        } else {
            pairingRecoveryMessage = nil
            status = prefix
        }
    }
}

private extension Data {
    var hexString: String {
        map { String(format: "%02x", $0) }.joined(separator: " ")
    }

    var printableASCIIStrings: [String] {
        var strings: [String] = []
        var current = ""
        for byte in self {
            if byte >= 0x20 && byte <= 0x7e {
                current.append(Character(UnicodeScalar(byte)))
            } else {
                if current.count >= 4 { strings.append(current) }
                current = ""
            }
        }
        if current.count >= 4 { strings.append(current) }
        return strings
    }
}

private extension RingBLEManager {
    static let sapIdentityAcknowledgement: Data = {
        Data(hex: "a700010101012400f201d4030a53414d53554e47") + Data(repeating: 0, count: 147)
    }()

    static func sapTimeSync() -> Data {
        let epoch = Data(String(Int(Date().timeIntervalSince1970)).utf8)
        return Data([0x01, 0x01, 0x83, 0x01, 0x4f, 0x00, 0x02, 0x00, 0x03, 0x0a])
            + epoch
            + Data([0x04, 0x01, 0x40, 0x38, 0x05, 0x01])
    }
}

private extension Data {
    init(hex: String) {
        self.init()
        var index = hex.startIndex
        while index < hex.endIndex {
            let next = hex.index(index, offsetBy: 2)
            append(UInt8(hex: String(hex[index..<next])) ?? 0)
            index = next
        }
    }
}

private extension UInt8 {
    init?(hex: String) {
        guard let value = UInt8(hex, radix: 16) else { return nil }
        self = value
    }
}
