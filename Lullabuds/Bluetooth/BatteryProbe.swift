//
//  BatteryProbe.swift
//  Lullabud
//
//  macOS knows more about earbud batteries than it admits. The numbers live on
//  IOBluetoothDevice as undeclared KVC properties.
//
//  Every read is guarded: `value(forKey:)` on a key the class does not have
//  raises an Objective-C exception, which Swift cannot catch, so a missing
//  property has to be ruled out before asking rather than after.
//

import Foundation
import IOBluetooth

enum BatteryProbe {

    /// AirPods only. macOS fills these from Apple's proprietary protocol; a
    /// Galaxy bud answers 0 or nothing at all.
    private static let perBudKeys = (
        left: "batteryPercentLeft",
        right: "batteryPercentRight",
        case: "batteryPercentCase"
    )

    /// The standard HFP battery report, which is what a generic device gives.
    private static let combinedKeys = ["batteryPercentCombined", "batteryPercentSingle"]

    static func read(_ device: IOBluetoothDevice) -> BatteryReport {
        BatteryReport(
            combined: BatteryLevel(rawPercent: firstPercent(device, combinedKeys)),
            left: BatteryLevel(rawPercent: percent(device, perBudKeys.left)),
            right: BatteryLevel(rawPercent: percent(device, perBudKeys.right)),
            case: BatteryLevel(rawPercent: percent(device, perBudKeys.case))
        )
    }

    /// Which battery figures this device is actually willing to report. Fed
    /// into the driver's capability set, so a device that reports nothing
    /// renders no battery section at all rather than a row of dashes.
    static func capabilities(of device: IOBluetoothDevice) -> Set<Capability> {
        let report = read(device)
        var found: Set<Capability> = []
        if case .percent = report.combined { found.insert(.combinedBattery) }
        if case .percent = report.left { found.insert(.perBudBattery) }
        if case .percent = report.right { found.insert(.perBudBattery) }
        if case .percent = report.case { found.insert(.caseBattery) }
        return found
    }

    // MARK: - Guarded KVC

    private static func firstPercent(_ device: IOBluetoothDevice, _ keys: [String]) -> Int? {
        for key in keys {
            if let value = percent(device, key) { return value }
        }
        return nil
    }

    private static func percent(_ device: IOBluetoothDevice, _ key: String) -> Int? {
        guard device.responds(to: NSSelectorFromString(key)) else { return nil }
        guard let number = device.value(forKey: key) as? NSNumber else { return nil }
        let value = number.intValue
        // 0 means "not reporting", not "flat". Never render it as 0%.
        return value > 0 ? value : nil
    }
}
