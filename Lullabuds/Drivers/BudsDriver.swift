//
//  BudsDriver.swift
//  Lullabud
//
//  There is no Bluetooth standard for ANC, transparency, ANC strength or EQ.
//  Every vendor invented its own protocol over its own RFCOMM channel, so a
//  universal implementation is not a thing that can exist. One driver per
//  vendor, plus a generic fallback, and the UI renders from what the driver
//  says it can do.
//

import Foundation
import IOBluetooth

enum DriverError: Error {
    case unsupported
    case notConnected
    case timedOut
    case protocolFailure(String)
}

@MainActor
protocol BudsDriver: AnyObject {

    /// Matched on OUI prefix first, name prefix only as a fallback.
    static func matches(_ device: IOBluetoothDevice) -> Bool

    /// Required so the registry can build a matched driver without knowing its
    /// concrete type. Adding a vendor stays a one-line change.
    init(device: IOBluetoothDevice)

    /// The contract with the UI. A control whose capability is absent here must
    /// not exist in the view hierarchy at all.
    var capabilities: Set<Capability> { get }

    var address: String { get }

    /// Called when the device pushes new state. Drivers that have no side
    /// channel never fire it.
    var onUpdate: (() -> Void)? { get set }

    func connect() async throws
    func disconnect()

    func setNoiseMode(_ mode: NoiseMode) async throws
    func setANCStrength(_ level: Int) async throws
    func refreshBattery() async throws -> BatteryReport
}

// Sensible refusals, so a driver only implements what it actually speaks.
extension BudsDriver {
    func setNoiseMode(_ mode: NoiseMode) async throws { throw DriverError.unsupported }
    func setANCStrength(_ level: Int) async throws { throw DriverError.unsupported }
    func disconnect() {}
}
