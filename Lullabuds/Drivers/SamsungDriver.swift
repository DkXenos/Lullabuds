//
//  SamsungDriver.swift
//  Lullabud
//
//  Galaxy Buds speak a proprietary framed protocol over their own RFCOMM/SPP
//  channel. See SamsungProtocol.swift for the framing and SamsungLink.swift for
//  the channel.
//
//  Capabilities are declared only as each one is proven on hardware. An
//  unverified capability is worse than a missing one: it puts a control in the
//  panel that silently does nothing.
//

import Foundation
import IOBluetooth

@MainActor
final class SamsungDriver: BudsDriver {

    let address: String
    private weak var device: IOBluetoothDevice?
    private var link: SamsungLink?

    private var latestBattery = BatteryReport()
    private var latestNoiseMode: NoiseMode = .off

    /// Fired whenever the buds push something worth redrawing. This is the only
    /// reason the panel ever learns about a per-bud battery change — nothing
    /// asks for one.
    var onUpdate: (() -> Void)?

    // MARK: - Matching

    /// Samsung's IEEE OUI assignments seen on Galaxy Buds hardware.
    private static let ouis: Set<String> = [
        "182654",   // observed on Galaxy Buds2 Pro
        "9C648B", "4C6641", "083AF2", "68F728", "2C0E3D",
        "5CF370", "8CF5A3", "E8FB1C", "D0176A", "A02BB8"
    ]

    /// Names are user-editable and change with firmware, so this is a fallback
    /// only — the address is the identity.
    private static let namePrefixes = ["Galaxy Buds", "Buds3", "Buds2", "Buds Pro", "Buds Live"]

    static func matches(_ device: IOBluetoothDevice) -> Bool {
        if let address = device.addressString,
           let oui = DeviceIdentity.oui(of: address),
           ouis.contains(oui) {
            return true
        }
        guard let name = device.name else { return false }
        return namePrefixes.contains { name.localizedCaseInsensitiveContains($0) }
    }

    required init(device: IOBluetoothDevice) {
        self.device = device
        self.address = device.addressString ?? ""
    }

    // MARK: - Capabilities

    var capabilities: Set<Capability> {
        // Everything the generic path gives, unconditionally.
        var set: Set<Capability> = [.transport, .systemVolume, .micMute]

        // Nothing below is claimed until the buds have actually said it.
        // Before the side channel is open this driver deliberately looks
        // exactly like a generic device, so the panel never renders a control
        // that cannot yet do anything — a dead control is worse than a missing
        // one.
        guard link?.isOpen == true else { return set }

        set.insert(.noiseModeToggle)
        set.insert(.ancStrength)
        if latestBattery.left != .unknown || latestBattery.right != .unknown {
            set.insert(.perBudBattery)
        }
        if latestBattery.case != .unknown {
            set.insert(.caseBattery)
        }
        return set
    }

    // MARK: - Session

    func connect() async throws {
        guard let device else { throw DriverError.notConnected }
        let link = SamsungLink(device: device)
        try await link.open()
        self.link = link

        // Ask once, on connect. Everything after arrives unsolicited on the
        // channel — the buds push status changes, so nothing here polls.
        link.onMessage = { [weak self] message in
            self?.ingest(message)
        }
        try link.send(.requestStatus)
    }

    func disconnect() {
        link?.close()
        link = nil
    }

    // MARK: - Controls

    func setNoiseMode(_ mode: NoiseMode) async throws {
        guard let link, link.isOpen else { throw DriverError.notConnected }
        try link.send(.setNoiseMode(mode))
        latestNoiseMode = mode
    }

    /// These buds expose two ANC strengths, not a continuous scale, so the
    /// slider's range is folded down to the switch the hardware actually has.
    func setANCStrength(_ level: Int) async throws {
        guard let link, link.isOpen else { throw DriverError.notConnected }
        try link.send(.setNoiseReductionHigh(level >= 50))
    }

    func refreshBattery() async throws -> BatteryReport {
        guard let link, link.isOpen else {
            guard let device else { throw DriverError.notConnected }
            return BatteryProbe.read(device)
        }
        try link.send(.requestStatus)
        return latestBattery
    }

    // MARK: - Incoming

    private func ingest(_ message: SamsungMessage) {
        switch message {
        case .status(let status):
            // Merged, never replaced. A noise-control update carries no battery
            // figures at all, and letting it overwrite good readings with
            // nothing would make the panel flicker to "unknown" every time the
            // user touched ANC.
            if let left = status.batteryLeft { latestBattery.left = BatteryLevel(rawPercent: left) }
            if let right = status.batteryRight { latestBattery.right = BatteryLevel(rawPercent: right) }
            if let box = status.batteryCase { latestBattery.case = BatteryLevel(rawPercent: box) }
            if let mode = status.noiseMode { latestNoiseMode = mode }
            onUpdate?()
        case .unhandled:
            break
        }
    }

    var noiseMode: NoiseMode { latestNoiseMode }
    var battery: BatteryReport { latestBattery }
}
