//
//  SamsungLink.swift
//  Lullabud
//
//  The RFCOMM side channel to a pair of Galaxy Buds.
//
//  Everything here is asynchronous. `openRFCOMMChannelSync` and `writeSync` are
//  the obvious calls to reach for and both are wrong: they block until the
//  baseband answers, which on the main thread is a frozen cursor across the
//  whole machine. The async variants hand their result to the delegate instead,
//  and this class bridges that to `async`.
//
//  The channel ID is not a constant either — it is looked up from the device's
//  SDP record by service UUID, because it differs between models and firmware.
//  Hardcoding it would work on exactly one pair of buds.
//
//  Nothing polls. Once the channel is open the buds push their own status
//  changes and Lullabud simply listens.
//

import Foundation
import IOBluetooth

@MainActor
final class SamsungLink: NSObject {

    private weak var device: IOBluetoothDevice?
    private var channel: IOBluetoothRFCOMMChannel?

    /// RFCOMM is a byte stream with no message boundaries — a frame regularly
    /// arrives split across two reads, and two frames regularly arrive in one.
    private var inbound: [UInt8] = []

    /// Resumed by `rfcommChannelOpenComplete`.
    private var openContinuation: CheckedContinuation<Void, any Error>?

    var onMessage: ((SamsungMessage) -> Void)?

    var isOpen: Bool { channel?.isOpen() ?? false }

    init(device: IOBluetoothDevice) {
        self.device = device
        super.init()
    }

    // MARK: - Opening

    func open() async throws {
        guard let device else { throw DriverError.notConnected }
        guard openContinuation == nil else { throw DriverError.protocolFailure("Already opening") }
        guard let channelID = Self.channelID(for: device) else {
            throw DriverError.protocolFailure("No Samsung SPP service in the SDP record")
        }

        try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { @MainActor [weak self] in
                try await withCheckedThrowingContinuation { continuation in
                    guard let self else {
                        continuation.resume(throwing: DriverError.notConnected)
                        return
                    }
                    self.openContinuation = continuation

                    var opened: IOBluetoothRFCOMMChannel?
                    let result = device.openRFCOMMChannelAsync(
                        &opened, withChannelID: channelID, delegate: self
                    )
                    guard result == kIOReturnSuccess else {
                        self.openContinuation = nil
                        continuation.resume(
                            throwing: DriverError.protocolFailure(
                                "RFCOMM channel \(channelID) refused (\(result))"
                            )
                        )
                        return
                    }
                    self.channel = opened
                }
            }

            // The buds can simply never answer — in the case, out of range, or
            // busy with the phone. Without this the task would wait forever.
            group.addTask {
                try await Task.sleep(for: .seconds(Tuning.connectTimeout))
                throw DriverError.timedOut
            }

            defer { group.cancelAll() }
            try await group.next()
        }
    }

    func close() {
        openContinuation?.resume(throwing: DriverError.notConnected)
        openContinuation = nil
        channel?.setDelegate(nil)
        channel?.close()
        channel = nil
        inbound.removeAll()
    }

    /// The RFCOMM channel ID published under Samsung's custom SPP UUID. The
    /// standard serial-port UUID is deliberately not tried as a fallback — on
    /// these buds it belongs to a different, older protocol, and speaking the
    /// wrong dialect into it is worse than not opening it at all.
    private static func channelID(for device: IOBluetoothDevice) -> BluetoothRFCOMMChannelID? {
        guard let uuid = UUID(uuidString: SamsungProtocol.serviceUUID) else { return nil }
        var bytes = uuid.uuid
        let sdpUUID = withUnsafeBytes(of: &bytes) {
            IOBluetoothSDPUUID(bytes: $0.baseAddress, length: 16)
        }

        guard let record = device.getServiceRecord(for: sdpUUID) else { return nil }
        var channelID: BluetoothRFCOMMChannelID = 0
        guard record.getRFCOMMChannelID(&channelID) == kIOReturnSuccess else { return nil }
        return channelID
    }

    // MARK: - Sending

    func send(_ command: SamsungCommand) throws {
        guard let frame = command.frame else { return }
        guard let channel, channel.isOpen() else { throw DriverError.notConnected }

        var bytes = [UInt8](frame)
        // Async: the write is handed to the stack and completion comes back on
        // the delegate. Nothing here waits on the radio.
        let result = bytes.withUnsafeMutableBufferPointer { buffer in
            channel.writeAsync(buffer.baseAddress, length: UInt16(buffer.count), refcon: nil)
        }
        guard result == kIOReturnSuccess else {
            throw DriverError.protocolFailure("RFCOMM write refused (\(result))")
        }
    }
}

// MARK: - Channel delegate

extension SamsungLink: IOBluetoothRFCOMMChannelDelegate {

    nonisolated func rfcommChannelOpenComplete(
        _ rfcommChannel: IOBluetoothRFCOMMChannel!,
        status error: IOReturn
    ) {
        Task { @MainActor [weak self] in
            guard let self, let continuation = self.openContinuation else { return }
            self.openContinuation = nil
            if error == kIOReturnSuccess {
                self.channel = rfcommChannel
                continuation.resume()
            } else {
                self.channel = nil
                continuation.resume(
                    throwing: DriverError.protocolFailure("RFCOMM open failed (\(error))")
                )
            }
        }
    }

    nonisolated func rfcommChannelData(
        _ rfcommChannel: IOBluetoothRFCOMMChannel!,
        data dataPointer: UnsafeMutableRawPointer!,
        length dataLength: Int
    ) {
        let chunk = [UInt8](
            UnsafeBufferPointer(
                start: dataPointer.assumingMemoryBound(to: UInt8.self),
                count: dataLength
            )
        )
        Task { @MainActor [weak self] in
            self?.ingest(chunk)
        }
    }

    nonisolated func rfcommChannelClosed(_ rfcommChannel: IOBluetoothRFCOMMChannel!) {
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.openContinuation?.resume(throwing: DriverError.notConnected)
            self.openContinuation = nil
            self.channel = nil
            self.inbound.removeAll()
        }
    }

    private func ingest(_ chunk: [UInt8]) {
        inbound.append(contentsOf: chunk)

        // A desynchronised stream must not be allowed to grow without bound.
        // The largest legal frame is well under a kilobyte.
        if inbound.count > 4096 {
            inbound.removeFirst(inbound.count - 1024)
        }

        for frame in SamsungProtocol.drain(&inbound) {
            // Fragmented messages carry firmware transfers, which this app does
            // not do. Dropping them is correct, not a shortcut.
            guard !frame.isFragment else { continue }
            onMessage?(SamsungMessage(frame: frame))
        }
    }
}
