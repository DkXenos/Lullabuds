//
//  GenericDriver.swift
//  Lullabud
//
//  What every audio device can do, using only system-level APIs: transport
//  keys, system volume, hardware mic mute, and whatever battery the standard
//  HFP report happens to carry.
//
//  Nothing else. No ANC, no EQ, no in-ear detection — those are vendor
//  protocols, and guessing at them would put dead controls in the panel.
//

import Foundation
import IOBluetooth

@MainActor
final class GenericDriver: BudsDriver {

    let address: String
    /// Never fired: there is no side channel to hear anything on.
    var onUpdate: (() -> Void)?
    private weak var device: IOBluetoothDevice?
    private let reportsBattery: Set<Capability>

    /// The fallback. It matches nothing, because the registry falls back to it
    /// rather than selecting it.
    static func matches(_ device: IOBluetoothDevice) -> Bool { false }

    required init(device: IOBluetoothDevice) {
        self.device = device
        self.address = device.addressString ?? ""
        // Battery capability is discovered, not assumed: a device that reports
        // nothing must render no battery section rather than a row of dashes.
        self.reportsBattery = BatteryProbe.capabilities(of: device)
    }

    var capabilities: Set<Capability> {
        var set: Set<Capability> = [.transport, .systemVolume, .micMute]
        // Only the combined figure — per-bud and case readings through this
        // path are an AirPods-only trick and are not this driver's to claim.
        if reportsBattery.contains(.combinedBattery) {
            set.insert(.combinedBattery)
        }
        return set
    }

    func connect() async throws {
        // Connecting is the monitor's job; there is no side channel to open.
    }

    func refreshBattery() async throws -> BatteryReport {
        guard let device else { throw DriverError.notConnected }
        return BatteryProbe.read(device)
    }
}
