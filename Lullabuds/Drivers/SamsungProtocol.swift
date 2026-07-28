//
//  SamsungProtocol.swift
//  Lullabud
//
//  Samsung's framed message protocol, as spoken by Galaxy Buds+ and later.
//
//  Frame layout:
//
//      FD | header (2, LE) | msgId (1) | payload (n) | crc16 (2, LE) | DD
//
//  The header's low 10 bits carry the size, counted as msgId + payload + crc —
//  not the payload alone. Bit 12 marks a response, bit 13 a fragment; a request
//  leaves both clear.
//
//  CRC-16/XMODEM (poly 0x1021, init 0, MSB-first), taken over the message ID
//  and payload only — not the header, not the framing bytes.
//
//  Framing verified against timschneeb/GalaxyBudsClient's SppMessage.Encode
//  and the per-model device specs. The first-generation Buds use different
//  framing bytes (FE/EE) and a different header; Lullabud does not speak to
//  them, and says so rather than sending frames they would not understand.
//

import Foundation

enum SamsungProtocol {

    static let startOfMessage: UInt8 = 0xFD
    static let endOfMessage: UInt8 = 0xDD

    /// The custom SPP service published by Buds+ and later. Not the standard
    /// serial-port UUID — that one belongs to the first-generation Buds.
    static let serviceUUID = "2E73A4AD-332D-41FC-90E2-16BEF06523F2"

    private static let responseFlag: UInt16 = 0x1000
    private static let fragmentFlag: UInt16 = 0x2000
    private static let sizeMask: UInt16 = 0x03FF

    /// Message IDs. Only the handful Lullabud actually uses.
    enum MessageID: UInt8 {
        case statusUpdated = 96
        case extendedStatusUpdated = 97
        case noiseControlsUpdate = 119
        case setNoiseControls = 120
        case setNoiseReductionLevel = 131
    }

    // MARK: - Encoding

    static func encode(_ id: MessageID, payload: [UInt8] = []) -> Data {
        // msgId + payload + crc.
        let size = UInt16(1 + payload.count + 2)
        precondition(size <= sizeMask, "Payload too large for a single frame")

        var frame = Data()
        frame.append(startOfMessage)
        frame.append(UInt8(size & 0xFF))
        frame.append(UInt8((size >> 8) & 0xFF))   // request: response and fragment bits clear
        frame.append(id.rawValue)
        frame.append(contentsOf: payload)

        let crc = crc16(([id.rawValue] + payload))
        frame.append(UInt8(crc & 0xFF))
        frame.append(UInt8((crc >> 8) & 0xFF))
        frame.append(endOfMessage)
        return frame
    }

    // MARK: - Decoding

    struct Frame {
        var id: UInt8
        var payload: [UInt8]
        var isFragment: Bool
    }

    /// Pulls every complete frame out of a rolling buffer, leaving any partial
    /// tail behind for the next chunk. RFCOMM gives no message boundaries, so
    /// a frame routinely arrives split across two reads.
    ///
    /// A frame that fails its checks is not skipped byte-by-byte in the hope of
    /// resyncing — it is dropped up to the next start byte, which is the only
    /// place a real frame can begin.
    static func drain(_ buffer: inout [UInt8]) -> [Frame] {
        var frames: [Frame] = []

        while true {
            guard let start = buffer.firstIndex(of: startOfMessage) else {
                buffer.removeAll()
                break
            }
            if start > 0 { buffer.removeFirst(start) }
            // SOM + header + id + crc + EOM
            guard buffer.count >= 6 else { break }

            let header = UInt16(buffer[1]) | (UInt16(buffer[2]) << 8)
            let size = Int(header & sizeMask)
            guard size >= 3 else {
                buffer.removeFirst()
                continue
            }

            let total = 1 + 2 + size + 1
            guard buffer.count >= total else { break }   // wait for the rest

            let payloadCount = size - 3
            let id = buffer[3]
            let payload = Array(buffer[4..<(4 + payloadCount)])
            let crcLow = buffer[4 + payloadCount]
            let crcHigh = buffer[5 + payloadCount]
            let stated = UInt16(crcLow) | (UInt16(crcHigh) << 8)
            let eom = buffer[total - 1]

            guard eom == endOfMessage, stated == crc16([id] + payload) else {
                buffer.removeFirst()   // not a frame after all; look for the next start
                continue
            }

            frames.append(Frame(id: id, payload: payload, isFragment: header & fragmentFlag != 0))
            buffer.removeFirst(total)
        }

        return frames
    }

    // MARK: - CRC-16/XMODEM

    static func crc16(_ bytes: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0
        for byte in bytes {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 {
                crc = (crc & 0x8000) != 0 ? (crc << 1) ^ 0x1021 : crc << 1
            }
        }
        return crc
    }
}

// MARK: - Noise modes on the wire

extension NoiseMode {

    /// Samsung's encoding. `3` is Adaptive, which Lullabud does not offer —
    /// three modes on a swipe is already one more than anyone wants.
    var samsungValue: UInt8 {
        switch self {
        case .off: 0
        case .noiseCancelling: 1
        case .transparency: 2
        }
    }

    init?(samsungValue: UInt8) {
        switch samsungValue {
        case 0: self = .off
        case 1: self = .noiseCancelling
        case 2: self = .transparency
        case 3: self = .noiseCancelling   // adaptive reads closest to ANC
        default: return nil
        }
    }
}
