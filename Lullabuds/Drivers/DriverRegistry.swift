//
//  DriverRegistry.swift
//  Lullabud
//
//  Tries each registered driver against a device, OUI prefix first. First match
//  wins; no match falls back to GenericDriver.
//
//  Adding a vendor means adding a type to `drivers` and nothing else. If a new
//  driver ever requires editing a view, the capability model was built wrong.
//

import Foundation
import IOBluetooth

@MainActor
enum DriverRegistry {

    /// Order matters only in that the first match wins. Generic is not in this
    /// list — it is what you get when the list runs out.
    private static let drivers: [any BudsDriver.Type] = [
        SamsungDriver.self
    ]

    static func makeDriver(for device: IOBluetoothDevice) -> any BudsDriver {
        for driver in drivers where driver.matches(device) {
            return driver.init(device: device)
        }
        return GenericDriver(device: device)
    }

    /// What the UI should expect from this device, without opening anything.
    /// Used to populate the device list before any connection exists.
    static func capabilities(for device: IOBluetoothDevice) -> Set<Capability> {
        makeDriver(for: device).capabilities
    }
}
