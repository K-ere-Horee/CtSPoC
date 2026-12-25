//
//  TransportHost.swift
//  World
//  Created by Calzy Akmal Indyramdhani on 16/07/26.
//

import CoreBluetooth
import Foundation
import Shared

@MainActor
final class TransportHost: NSObject, TransportProtocol {

    enum HostError: Error {
        case noConnectedPeripheral
        case encodingFailed
        case missingCharacteristic
    }

    private struct QueuedSend {
        var remainingChunks: [Data]
        let continuation: CheckedContinuation<Void, Error>
    }

    private let serviceUUID = CBUUID(string: SessionConfiguration.bleServiceUUID)
    private let stateUUID = CBUUID(string: SessionConfiguration.bleStateCharacteristicUUID)
    private let reliableOutUUID = CBUUID(string: SessionConfiguration.bleReliableOutCharacteristicUUID)
    private let commandUUID = CBUUID(string: SessionConfiguration.bleCommandCharacteristicUUID)

    private static let connectionTimeout: Duration = .seconds(8)

    private var centralManager: CBCentralManager!
    private var rodPeripheral: CBPeripheral?
    private var rodName: String?
    private let discovery = RodDiscovery()
    private var allowsAutomaticPairing = true
    private var connectionTimeoutTask: Task<Void, Never>?
    private var commandCharacteristic: CBCharacteristic?
    private let pairedDeviceStore = PairedDeviceStore()

    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let stateReassembler = BLEMessageReassembler()
    private let reliableInReassembler = BLEMessageReassembler()

    private var wantsToScan = false
    private var isStateSubscribed = false
    private var isReliableInSubscribed = false
    private var commandSendQueue: [QueuedSend] = []

    var isConnected: Bool { commandCharacteristic != nil }

    var pairedDeviceName: String? { pairedDeviceStore.name }
    var hasPairedDevice: Bool { pairedDeviceStore.identifier != nil }

    var onMessage: ((NetworkMessage) -> Void)?
    var onStateChange: ((ConnectionState) -> Void)?
    var onRodChoicesChange: (([NearbyRod]) -> Void)?

    override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: nil)
        #if DEBUG
        print("[HOST] Initialized (CoreBluetooth central)")
        #endif
    }

    func connect() async throws {
        #if DEBUG
        print("[HOST] Start scanning")
        #endif
        wantsToScan = true
        onStateChange?(.searching)
        startScanningIfPossible()
    }

    func disconnect() {
        wantsToScan = false
        stopScanning()
        if let rodPeripheral {
            centralManager.cancelPeripheralConnection(rodPeripheral)
        }
        tearDownConnection()
        onStateChange?(.disconnected)
    }

    func forgetPairedDevice() {
        if let rodPeripheral {
            centralManager.cancelPeripheralConnection(rodPeripheral)
        }
        tearDownConnection()
        pairedDeviceStore.clear()
        allowsAutomaticPairing = false
        onStateChange?(.searching)
        startScanningIfPossible()
    }

    func connect(toRod id: UUID) {
        guard rodPeripheral == nil, let choice = discovery.entry(for: id) else { return }
        connect(to: choice.peripheral, name: choice.rod.name)
    }

    func send(_ message: NetworkMessage) async throws {
        guard let rodPeripheral, let commandCharacteristic else {
            throw HostError.noConnectedPeripheral
        }
        guard let data = try? encoder.encode(message) else { throw HostError.encodingFailed }
        try await sendCommand(data, to: rodPeripheral, characteristic: commandCharacteristic)
    }

    // MARK: - Scanning / connection lifecycle

    /// Always scans: a saved identifier may be stale.
    private func startScanningIfPossible() {
        guard wantsToScan, centralManager.state == .poweredOn, rodPeripheral == nil else { return }
        stopScanning()
        centralManager.scanForPeripherals(withServices: [serviceUUID])
        discovery.begin { [weak self] in self?.evaluateDiscoveredRods() }
    }

    private func stopScanning() {
        if centralManager.state == .poweredOn { centralManager.stopScan() }
        discovery.reset()
        onRodChoicesChange?([])
    }

    private func evaluateDiscoveredRods() {
        guard rodPeripheral == nil else { return }
        switch discovery.decide(known: pairedDeviceStore.rod, allowsAutomaticPairing: allowsAutomaticPairing) {
        case .wait: break
        case .connect(let rod): connect(toRod: rod.id)
        case .askPlayer: onRodChoicesChange?(discovery.rods)
        }
    }

    private func connect(to peripheral: CBPeripheral, name: String) {
        stopScanning()
        rodPeripheral = peripheral
        rodName = name
        peripheral.delegate = self
        onStateChange?(.connecting)
        centralManager.connect(peripheral)
        connectionTimeoutTask = Task { [weak self] in
            try? await Task.sleep(for: Self.connectionTimeout)
            guard !Task.isCancelled else { return }
            self?.abandonConnectionAttempt()
        }
    }

    private func abandonConnectionAttempt() {
        guard let rodPeripheral else { return }
        #if DEBUG
        print("[HOST] No data from \(rodPeripheral.identifier), scanning again")
        #endif
        centralManager.cancelPeripheralConnection(rodPeripheral)
        tearDownConnection()
        onStateChange?(.searching)
        startScanningIfPossible()
    }

    /// Only received data proves the Rod accepted this Mac.
    private func confirmConnection(to peripheral: CBPeripheral) {
        guard connectionTimeoutTask != nil else { return }
        connectionTimeoutTask?.cancel()
        connectionTimeoutTask = nil
        allowsAutomaticPairing = true
        pairedDeviceStore.save(identifier: peripheral.identifier, name: rodName)
    }

    private func tearDownConnection() {
        failAllQueuedSends(with: HostError.noConnectedPeripheral)
        connectionTimeoutTask?.cancel()
        connectionTimeoutTask = nil
        commandCharacteristic = nil
        rodPeripheral?.delegate = nil
        rodPeripheral = nil
        rodName = nil
        isStateSubscribed = false
        isReliableInSubscribed = false
        stateReassembler.reset()
        reliableInReassembler.reset()
    }

    // MARK: - Sending

    private func chunkBudget(for peripheral: CBPeripheral) -> Int {
        max(BLEFraming.headerSize + 1, peripheral.maximumWriteValueLength(for: .withResponse))
    }

    /// Queued, so chunks of two messages never mix.
    private func sendCommand(_ data: Data, to peripheral: CBPeripheral, characteristic: CBCharacteristic) async throws {
        let chunks = BLEFraming.chunks(for: data, maxChunkSize: chunkBudget(for: peripheral))
        try await withCheckedThrowingContinuation { continuation in
            commandSendQueue.append(QueuedSend(remainingChunks: chunks, continuation: continuation))
            if commandSendQueue.count == 1 {
                drainCommandQueue()
            }
        }
    }

    private func drainCommandQueue() {
        guard let rodPeripheral, let commandCharacteristic else {
            failAllQueuedSends(with: HostError.missingCharacteristic)
            return
        }
        guard !commandSendQueue.isEmpty else { return }

        if commandSendQueue[0].remainingChunks.isEmpty {
            let finished = commandSendQueue.removeFirst()
            finished.continuation.resume()
            drainCommandQueue()
            return
        }

        let next = commandSendQueue[0].remainingChunks[0]
        rodPeripheral.writeValue(next, for: commandCharacteristic, type: .withResponse)
    }

    private func failAllQueuedSends(with error: Error) {
        let queued = commandSendQueue
        commandSendQueue.removeAll()
        for item in queued {
            item.continuation.resume(throwing: error)
        }
    }
}

// `@preconcurrency`: callbacks arrive on the main queue.
extension TransportHost: @preconcurrency CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        #if DEBUG
        print("[HOST] Bluetooth state -> \(central.state.rawValue)")
        #endif
        switch central.state {
        case .poweredOn:
            if wantsToScan { onStateChange?(.searching) }
            startScanningIfPossible()
        case .poweredOff, .unauthorized, .unsupported:
            // CoreBluetooth doesn't call `didDisconnectPeripheral` here.
            stopScanning()
            tearDownConnection()
            onStateChange?(.failed)
        default:
            break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard rodPeripheral == nil else { return }
        let name = advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? peripheral.name ?? "Rod"
        #if DEBUG
        print("[HOST] Discovered \(name): \(peripheral.identifier)")
        #endif
        discovery.record(peripheral, name: name)
        evaluateDiscoveredRods()
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        #if DEBUG
        print("[HOST] Connected: \(peripheral.identifier)")
        #endif
        peripheral.discoverServices([serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        #if DEBUG
        print("========== CONNECT FAILED ==========")
        if let error { print(error) }
        #endif
        guard peripheral.identifier == rodPeripheral?.identifier else { return }
        tearDownConnection()
        onStateChange?(.disconnected)
        startScanningIfPossible()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        #if DEBUG
        print("[HOST] Disconnected: \(peripheral.identifier)")
        #endif
        // Ignore late callbacks from a previous Rod.
        guard peripheral.identifier == rodPeripheral?.identifier else { return }
        tearDownConnection()
        onStateChange?(.disconnected)
        startScanningIfPossible()
    }
}

extension TransportHost: @preconcurrency CBPeripheralDelegate {

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else {
            onStateChange?(.failed)
            return
        }
        for service in services where service.uuid == serviceUUID {
            peripheral.discoverCharacteristics([stateUUID, reliableOutUUID, commandUUID], for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil, let characteristics = service.characteristics else {
            onStateChange?(.failed)
            return
        }
        for characteristic in characteristics {
            switch characteristic.uuid {
            case stateUUID, reliableOutUUID:
                peripheral.setNotifyValue(true, for: characteristic)
            case commandUUID:
                commandCharacteristic = characteristic
            default:
                break
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, characteristic.isNotifying else { return }
        if characteristic.uuid == stateUUID { isStateSubscribed = true }
        if characteristic.uuid == reliableOutUUID { isReliableInSubscribed = true }
        if isStateSubscribed, isReliableInSubscribed, commandCharacteristic != nil {
            onStateChange?(.ready)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, let value = characteristic.value else { return }

        let messages: [Data]
        switch characteristic.uuid {
        case stateUUID:
            messages = stateReassembler.feed(value)
        case reliableOutUUID:
            messages = reliableInReassembler.feed(value)
        default:
            return
        }

        for messageData in messages {
            do {
                let message = try decoder.decode(NetworkMessage.self, from: messageData)
                confirmConnection(to: peripheral)
                onMessage?(message)
            } catch {
                #if DEBUG
                print("[HOST] Failed to decode incoming message (\(messageData.count) bytes): \(error)")
                #endif
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == commandUUID, !commandSendQueue.isEmpty else { return }

        if let error {
            let failed = commandSendQueue.removeFirst()
            failed.continuation.resume(throwing: error)
            drainCommandQueue()
            return
        }

        commandSendQueue[0].remainingChunks.removeFirst()
        drainCommandQueue()
    }
}
