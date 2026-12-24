//
//  TransportClient.swift
//  Rod
//
//  Created by Calzy Akmal Indyramdhani on 16/07/26.
//

import CoreBluetooth
import Foundation
import Shared

/// Rod is the BLE **peripheral**: it advertises the fishing-rod GATT service and pushes
/// `RodState`/one-shot events to whichever central (World) subscribes, mirroring the previous
/// MultipeerConnectivity "client" role (the side that actively broadcasts itself).
///
/// `@MainActor` because the peripheral manager is constructed with `queue: nil` (main queue),
/// so every CoreBluetooth delegate callback already lands on the main queue — isolating this
/// class to `@MainActor` (matching `RodViewModel`) makes that guarantee explicit and lets
/// `send(_:)`'s mutable send-queue state be touched from both delegate callbacks and direct
/// calls without a separate lock.
@MainActor
final class TransportClient: NSObject, TransportProtocol {

    enum ClientError: Error {
        case notConnected
        case encodingFailed
        case notReady
    }

    private struct QueuedSend {
        var remainingChunks: [Data]
        let continuation: CheckedContinuation<Void, Error>
    }

    private let serviceUUID = CBUUID(string: SessionConfiguration.bleServiceUUID)
    private let stateUUID = CBUUID(string: SessionConfiguration.bleStateCharacteristicUUID)
    private let reliableOutUUID = CBUUID(string: SessionConfiguration.bleReliableOutCharacteristicUUID)
    private let commandUUID = CBUUID(string: SessionConfiguration.bleCommandCharacteristicUUID)

    private var peripheralManager: CBPeripheralManager!
    private var stateCharacteristic: CBMutableCharacteristic?
    private var reliableOutCharacteristic: CBMutableCharacteristic?
    private var commandCharacteristic: CBMutableCharacteristic?

    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let inboundReassembler = BLEMessageReassembler()

    private var subscribedCentral: CBCentral?
    private var wantsToAdvertise = false
    private var isServiceAdded = false
    private var reliableSendQueue: [QueuedSend] = []

    /// The name this Rod advertises, also shown on its own screen.
    let rodName = RodName.displayName(for: RodNumberStore.load())

    var isConnected: Bool { subscribedCentral != nil }

    var onMessage: ((NetworkMessage) -> Void)?
    var onStateChange: ((ConnectionState) -> Void)?

    override init() {
        super.init()
        peripheralManager = CBPeripheralManager(delegate: self, queue: nil)
        #if DEBUG
        print("[CLIENT] Initialized (CoreBluetooth peripheral)")
        #endif
    }

    func connect() async throws {
        #if DEBUG
        print("[CLIENT] Start advertising")
        #endif
        wantsToAdvertise = true
        onStateChange?(.searching)
        startAdvertisingIfPossible()
    }

    func disconnect() {
        wantsToAdvertise = false
        peripheralManager.stopAdvertising()
        dropCentral()
        onStateChange?(.disconnected)
    }

    private func dropCentral() {
        failAllQueuedSends(with: ClientError.notConnected)
        subscribedCentral = nil
        inboundReassembler.reset()
    }

    func send(_ message: NetworkMessage) async throws {
        guard isConnected else { throw ClientError.notConnected }
        guard let data = try? encoder.encode(message) else { throw ClientError.encodingFailed }

        switch message {
        case .state:
            sendUnreliable(data)
        case .discoveryToken, .fishingEvent, .hookPhase, .tutorialState, .caughtSpecies:
            try await sendReliable(data)
        }
    }

    // MARK: - GATT setup

    private func setUpServiceIfNeeded() {
        guard !isServiceAdded else { return }

        let state = CBMutableCharacteristic(type: stateUUID, properties: [.notify], value: nil, permissions: [])
        let reliableOut = CBMutableCharacteristic(type: reliableOutUUID, properties: [.indicate], value: nil, permissions: [])
        let command = CBMutableCharacteristic(type: commandUUID, properties: [.write], value: nil, permissions: [.writeable])
        stateCharacteristic = state
        reliableOutCharacteristic = reliableOut
        commandCharacteristic = command

        let service = CBMutableService(type: serviceUUID, primary: true)
        service.characteristics = [state, reliableOut, command]
        peripheralManager.add(service)
    }

    private func startAdvertisingIfPossible() {
        guard wantsToAdvertise, isServiceAdded, peripheralManager.state == .poweredOn else { return }
        guard !peripheralManager.isAdvertising else { return }
        peripheralManager.startAdvertising([
            CBAdvertisementDataServiceUUIDsKey: [serviceUUID],
            CBAdvertisementDataLocalNameKey: rodName
        ])
    }

    // MARK: - Sending

    /// Bytes available per packet for the currently subscribed central — `BLEFraming` accounts
    /// for its own header within this budget.
    private func chunkBudget() -> Int {
        guard let central = subscribedCentral else { return 20 }
        return max(BLEFraming.headerSize + 1, central.maximumUpdateValueLength)
    }

    /// Restricts every notify/indicate send to the connected World (`nil` would mean "every
    /// subscribed central," including a second Mac this Rod turned away — see `didSubscribeTo`).
    private var sendTargets: [CBCentral]? {
        subscribedCentral.map { [$0] }
    }

    /// Never fragments: a `.state` sample that doesn't fit in one packet is dropped outright
    /// rather than risking a desynced multi-chunk stream on a channel with no delivery
    /// guarantee — see `SessionConfiguration.bleStateCharacteristicUUID`'s doc comment. A fresher
    /// sample is always ~33 ms away, so silently dropping one oversized sample is the same
    /// semantics `NetworkMessage.requiresReliableDelivery` already documents for this path. This
    /// used to fail with zero signal (ADR-063: `RodState.CodingKeys` exists specifically to keep
    /// a populated-`castSolution` payload safely under one chunk) — logged now so a future field
    /// addition that creeps back over budget shows up immediately instead of silently dropping
    /// every affected message.
    private func sendUnreliable(_ data: Data) {
        guard let stateCharacteristic else { return }
        let framed = BLEFraming.chunks(for: data, maxChunkSize: chunkBudget())
        guard framed.count == 1 else {
            #if DEBUG
            print("[CLIENT] .state dropped: \(data.count) bytes exceeds one-chunk budget of \(chunkBudget())")
            #endif
            return
        }
        let sent = peripheralManager.updateValue(framed[0], for: stateCharacteristic, onSubscribedCentrals: sendTargets)
        #if DEBUG
        if !sent {
            print("[CLIENT] .state updateValue returned false (send queue full), \(data.count) bytes")
        }
        #endif
    }

    /// Fragments if needed and queues behind any send already in flight, so overlapping calls
    /// (e.g. two `.fishingEvent`s sent close together) don't clobber each other's chunk lists —
    /// each waits its turn via CoreBluetooth's own indicate backpressure
    /// (`updateValue` returning `false` until `peripheralManagerIsReady` fires).
    private func sendReliable(_ data: Data) async throws {
        let chunks = BLEFraming.chunks(for: data, maxChunkSize: chunkBudget())
        try await withCheckedThrowingContinuation { continuation in
            reliableSendQueue.append(QueuedSend(remainingChunks: chunks, continuation: continuation))
            if reliableSendQueue.count == 1 {
                drainReliableQueue()
            }
        }
    }

    private func drainReliableQueue() {
        guard let reliableOutCharacteristic else {
            failAllQueuedSends(with: ClientError.notReady)
            return
        }

        while var current = reliableSendQueue.first {
            while !current.remainingChunks.isEmpty {
                let next = current.remainingChunks[0]
                let sent = peripheralManager.updateValue(next, for: reliableOutCharacteristic, onSubscribedCentrals: sendTargets)
                guard sent else {
                    reliableSendQueue[0] = current
                    return
                }
                current.remainingChunks.removeFirst()
            }
            reliableSendQueue.removeFirst()
            current.continuation.resume()
        }
    }

    private func failAllQueuedSends(with error: Error) {
        let queued = reliableSendQueue
        reliableSendQueue.removeAll()
        for item in queued {
            item.continuation.resume(throwing: error)
        }
    }
}

// `@preconcurrency`: `CBPeripheralManagerDelegate` (Objective-C, unisolated) is called by
// CoreBluetooth on the queue passed to `CBPeripheralManager(delegate:queue:)` — `nil` here means
// the main queue, matching this class's own `@MainActor` isolation in practice even though the
// protocol itself carries no such guarantee statically. This is the standard bridge for
// implementing an unisolated ObjC delegate protocol from an actor-isolated Swift type.
extension TransportClient: @preconcurrency CBPeripheralManagerDelegate {

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        #if DEBUG
        print("[CLIENT] Bluetooth state -> \(peripheral.state.rawValue)")
        #endif
        switch peripheral.state {
        case .poweredOn:
            if wantsToAdvertise { onStateChange?(.searching) }
            setUpServiceIfNeeded()
            startAdvertisingIfPossible()
        case .poweredOff, .unauthorized, .unsupported:
            // CoreBluetooth drops the central here without calling `didUnsubscribeFrom`.
            dropCentral()
            onStateChange?(.failed)
        default:
            break
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: Error?) {
        guard error == nil else {
            #if DEBUG
            print("========== ADD SERVICE FAILED ==========")
            print(error!)
            #endif
            onStateChange?(.failed)
            return
        }
        isServiceAdded = true
        startAdvertisingIfPossible()
    }

    func peripheralManagerDidStartAdvertising(_ peripheral: CBPeripheralManager, error: Error?) {
        guard let error else { return }
        #if DEBUG
        print("========== ADVERTISING FAILED ==========")
        print(error)
        #endif
        onStateChange?(.failed)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        guard characteristic.uuid == stateUUID else { return }
        // World chooses the Rod (`RodPairingPolicy`); a free Rod accepts whichever World connects.
        // Keeping a second allowlist here used to leave the two sides disagreeing: World showed
        // "connected" while Rod silently ignored it. Only a Rod already in use turns a Mac away.
        if let subscribedCentral, central.identifier != subscribedCentral.identifier {
            #if DEBUG
            print("[CLIENT] Busy, ignoring central: \(central.identifier)")
            #endif
            return
        }
        #if DEBUG
        print("[CLIENT] Central subscribed: \(central.identifier)")
        #endif
        subscribedCentral = central
        // Hidden from other Macs until this one lets go.
        peripheralManager.stopAdvertising()
        onStateChange?(.ready)
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        guard characteristic.uuid == stateUUID, central.identifier == subscribedCentral?.identifier else { return }
        #if DEBUG
        print("[CLIENT] Central unsubscribed: \(central.identifier)")
        #endif
        dropCentral()
        onStateChange?(.disconnected)
        startAdvertisingIfPossible()
    }

    func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        drainReliableQueue()
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            guard request.characteristic.uuid == commandUUID, let value = request.value else { continue }
            let messages = inboundReassembler.feed(value)
            for messageData in messages {
                do {
                    let message = try decoder.decode(NetworkMessage.self, from: messageData)
                    onMessage?(message)
                } catch {
                    // Was a silent `try?` — a schema mismatch (e.g. only one of Rod/World rebuilt
                    // after a `RodState`/`NetworkMessage` field change) previously dropped every
                    // message with zero signal, reading as "connected but nothing ever happens."
                    #if DEBUG
                    print("[CLIENT] Failed to decode incoming message (\(messageData.count) bytes): \(error)")
                    #endif
                }
            }
            peripheral.respond(to: request, withResult: .success)
        }
    }
}
