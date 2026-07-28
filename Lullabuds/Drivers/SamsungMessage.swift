//
//  SamsungMessage.swift
//  Lullabud
//
//  The two things Lullabud needs off the wire: battery and noise mode.
//
//  Everything else the buds broadcast — touchpad options, equalizer presets,
//  wear detection, firmware trivia — is decoded to `.unhandled` and dropped.
//  Parsing a field this app does not show would only be a way to be wrong about
//  something nobody can see.
//

import Foundation

struct SamsungStatus: Equatable {
    var batteryLeft: Int?
    var batteryRight: Int?
    var batteryCase: Int?
    var noiseMode: NoiseMode?
}

enum SamsungMessage: Equatable {
    case status(SamsungStatus)
    case unhandled(id: UInt8)
}

extension SamsungMessage {

    /// Payload offsets confirmed against GalaxyBudsClient's StatusUpdateDecoder
    /// and ExtendedStatusUpdateDecoder, on the non-first-generation code paths.
    init(frame: SamsungProtocol.Frame) {
        guard let id = SamsungProtocol.MessageID(rawValue: frame.id) else {
            self = .unhandled(id: frame.id)
            return
        }
        let payload = frame.payload

        switch id {
        case .statusUpdated:
            // revision, batteryL, batteryR, coupled, mainConnection,
            // placement, batteryCase, chargingBits
            guard payload.count >= 7 else { self = .unhandled(id: frame.id); return }
            self = .status(
                SamsungStatus(
                    batteryLeft: Int(payload[1]),
                    batteryRight: Int(payload[2]),
                    batteryCase: Int(payload[6]),
                    noiseMode: nil
                )
            )

        case .extendedStatusUpdated:
            // revision, earType, batteryL, batteryR, coupled, mainConnection,
            // placement, batteryCase, … , noiseControlMode at 12
            guard payload.count >= 8 else { self = .unhandled(id: frame.id); return }
            self = .status(
                SamsungStatus(
                    batteryLeft: Int(payload[2]),
                    batteryRight: Int(payload[3]),
                    batteryCase: Int(payload[7]),
                    noiseMode: payload.count > 12 ? NoiseMode(samsungValue: payload[12]) : nil
                )
            )

        case .noiseControlsUpdate:
            guard let first = payload.first,
                  let mode = NoiseMode(samsungValue: first) else {
                self = .unhandled(id: frame.id)
                return
            }
            self = .status(SamsungStatus(noiseMode: mode))

        case .setNoiseControls, .setNoiseReductionLevel:
            // Outbound IDs; anything coming back under them is an ack.
            self = .unhandled(id: frame.id)
        }
    }
}

// MARK: - Outbound

enum SamsungCommand {
    case requestStatus
    case setNoiseMode(NoiseMode)
    case setNoiseReductionHigh(Bool)

    var frame: Data? {
        switch self {
        case .requestStatus:
            // The buds push an extended status of their own accord as soon as
            // the channel opens, so there is nothing to ask for. Asking again
            // only risks confusing firmware that was not expecting a request
            // under a notify-only ID.
            return nil
        case .setNoiseMode(let mode):
            return SamsungProtocol.encode(.setNoiseControls, payload: [mode.samsungValue])
        case .setNoiseReductionHigh(let high):
            return SamsungProtocol.encode(.setNoiseReductionLevel, payload: [high ? 1 : 0])
        }
    }
}
