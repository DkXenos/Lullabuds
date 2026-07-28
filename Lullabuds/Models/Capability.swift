//
//  Capability.swift
//  Lullabud
//
//  There is no Bluetooth standard for ANC, transparency, ANC strength or EQ.
//  Every vendor speaks its own protocol over its own RFCOMM channel, so the
//  app ships one driver per vendor and the UI renders from what the driver
//  declares it can do.
//
//  The rule: a control for something the connected device cannot do is ABSENT
//  from the layout. Never greyed out, never a no-op.
//

import Foundation

enum Capability: Hashable, Codable, CaseIterable {
    case transport          // play/pause, next, previous
    case systemVolume
    case micMute
    case combinedBattery
    case perBudBattery
    case caseBattery
    case noiseModeToggle    // off / ANC / transparency
    case ancStrength
    case equalizer
    case inEarDetection
}

extension Set where Element == Capability {
    /// Does this device have anything worth putting on the sound rail?
    /// No ANC support drops the equalizer icon entirely and the rail reflows
    /// to two — nothing should read as missing.
    var hasSoundSection: Bool {
        contains(.noiseModeToggle) || contains(.ancStrength) || contains(.equalizer)
    }

    var reportsAnyBattery: Bool {
        contains(.combinedBattery) || contains(.perBudBattery) || contains(.caseBattery)
    }
}
