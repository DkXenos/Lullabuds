//
//  AudioDevice.swift
//  Lullabud
//
//  Devices are identified by MAC address, never by name. Names change with
//  firmware updates and the user can edit them; the address does not move.
//

import Foundation

enum DeviceKind: String, Codable {
    case earbuds
    case headphones
    case speaker

    /// Speakers are hidden behind a toggle; buds are the daily flow.
    var isHiddenByDefault: Bool { self == .speaker }
}

enum ConnectionState: Equatable {
    case disconnected
    case connecting
    case connected
    case failed
}

/// A battery reading. `0` and `nil` from the Bluetooth stack both mean the
/// device simply isn't reporting — never render that as "0%".
enum BatteryLevel: Equatable {
    case unknown
    case percent(Int)

    init(rawPercent: Int?) {
        guard let rawPercent, rawPercent > 0 else { self = .unknown; return }
        self = .percent(min(rawPercent, 100))
    }

    var display: String {
        switch self {
        case .unknown: "—"
        case .percent(let p): "\(p)%"
        }
    }

    var value: Int? {
        if case .percent(let p) = self { return p }
        return nil
    }
}

struct BatteryReport: Equatable {
    var combined: BatteryLevel = .unknown
    var left: BatteryLevel = .unknown
    var right: BatteryLevel = .unknown
    var `case`: BatteryLevel = .unknown

    /// The single figure worth showing in the peek row: the combined reading
    /// if there is one, otherwise the lower of the two buds — the one that
    /// will die first is the one worth knowing about.
    var glance: BatteryLevel {
        if case .percent = combined { return combined }
        let buds = [left.value, right.value].compactMap { $0 }
        guard let low = buds.min() else { return .unknown }
        return .percent(low)
    }
}

struct AudioDevice: Identifiable, Equatable {
    /// MAC address string. The persistent key.
    let address: String
    var name: String
    var kind: DeviceKind
    var connection: ConnectionState = .disconnected
    var battery = BatteryReport()
    var noiseMode: NoiseMode = .off
    var capabilities: Set<Capability> = []
    var lastConnected: Date?

    var id: String { address }
}
