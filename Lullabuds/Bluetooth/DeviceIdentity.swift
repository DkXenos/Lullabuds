//
//  DeviceIdentity.swift
//  Lullabud
//
//  Who a device is, decided from Class of Device and MAC address — never from
//  its name. Names change with firmware updates and the user can edit them.
//

import Foundation
import IOBluetooth

enum DeviceIdentity {

    // MARK: - Class of Device

    /// Audio/Video. Anything else is not this app's business.
    private static let majorAudio: UInt32 = 0x04

    private enum Minor {
        static let wearableHeadset: UInt32 = 0x01
        static let handsFree: UInt32 = 0x02
        static let headphones: UInt32 = 0x06
        static let loudspeaker: UInt32 = 0x0A
    }

    /// `nil` means "not an audio device Lullabud should ever show".
    static func kind(of device: IOBluetoothDevice) -> DeviceKind? {
        guard device.deviceClassMajor == majorAudio else { return nil }
        switch device.deviceClassMinor {
        case Minor.wearableHeadset, Minor.handsFree:
            return .earbuds
        case Minor.headphones:
            return .headphones
        case Minor.loudspeaker:
            return .speaker
        default:
            return nil
        }
    }

    // MARK: - Vendor

    /// The first three bytes of the MAC address: the IEEE Organisationally
    /// Unique Identifier, which is what the driver registry matches on.
    ///
    /// Returned uppercase and colon-free — `"9C:64:8B:…"` becomes `"9C648B"`.
    static func oui(of addressString: String) -> String? {
        let bytes = addressString
            .split(whereSeparator: { $0 == ":" || $0 == "-" })
            .prefix(3)
        guard bytes.count == 3 else { return nil }
        return bytes.joined().uppercased()
    }

    /// Display name, falling back to the address when a device has never told
    /// us one. Never blank — a nameless row is unusable.
    static func displayName(of device: IOBluetoothDevice) -> String {
        let name = device.name ?? device.nameOrAddress
        guard let name, !name.trimmingCharacters(in: .whitespaces).isEmpty else {
            return device.addressString ?? "Unknown bud"
        }
        return name
    }
}
