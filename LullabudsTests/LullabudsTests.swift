//
//  LullabudsTests.swift
//  LullabudsTests
//
//  The Samsung wire protocol is the one part of this app that can be proven
//  correct without hardware, so it is the part that gets tested. Everything
//  else — paging a device, muting a mic, the corner trigger — is only ever
//  true on a real machine, and is verified by hand.
//

import Testing
@testable import Lullabuds

struct SamsungProtocolTests {

    /// The reference frame documented in GalaxyBudsClient's Crc16.cs, CRC bytes
    /// and all. If this drifts, the framing is wrong and nothing else matters.
    private static let referenceMessage: [UInt8] = [
        0x61, 0x02, 0x00, 0x4B, 0x5F, 0x01, 0x00, 0x00,
        0x00, 0x01, 0x05, 0x00, 0x02, 0x00, 0x13
    ]

    @Test func crcMatchesTheReferenceFrame() {
        #expect(SamsungProtocol.crc16(Self.referenceMessage) == 0xF30F)
    }

    /// Appending the CRC byte-swapped must zero the checksum — the property the
    /// decoder leans on to validate a frame in one pass.
    @Test func crcResidueIsZero() {
        #expect(SamsungProtocol.crc16(Self.referenceMessage + [0xF3, 0x0F]) == 0)
    }

    @Test func encodesAFrameTheReferenceWouldAccept() {
        let frame = [UInt8](SamsungProtocol.encode(.setNoiseControls, payload: [1]))

        #expect(frame.first == 0xFD)
        #expect(frame.last == 0xDD)
        // size = msgId + payload + crc, with the response and fragment bits clear
        #expect(frame[1] == 4)
        #expect(frame[2] == 0)
        #expect(frame[3] == 120)
        #expect(frame[4] == 1)
        #expect(frame.count == 8)
    }

    @Test func roundTripsThroughTheDecoder() throws {
        var buffer = [UInt8](SamsungProtocol.encode(.setNoiseControls, payload: [2]))
        let frames = SamsungProtocol.drain(&buffer)

        #expect(frames.count == 1)
        #expect(frames.first?.id == 120)
        #expect(frames.first?.payload == [2])
        #expect(buffer.isEmpty)
    }

    /// RFCOMM is a byte stream: a frame routinely arrives in two reads, and two
    /// frames routinely arrive in one.
    @Test func reassemblesAFrameSplitAcrossReads() {
        let whole = [UInt8](SamsungProtocol.encode(.setNoiseControls, payload: [1]))
        var buffer = Array(whole.prefix(4))

        #expect(SamsungProtocol.drain(&buffer).isEmpty)   // held, not discarded

        buffer.append(contentsOf: whole.dropFirst(4))
        #expect(SamsungProtocol.drain(&buffer).count == 1)
    }

    @Test func drainsTwoFramesFromOneChunk() {
        var buffer = [UInt8](SamsungProtocol.encode(.setNoiseControls, payload: [0]))
        buffer += [UInt8](SamsungProtocol.encode(.setNoiseReductionLevel, payload: [1]))

        let frames = SamsungProtocol.drain(&buffer)
        #expect(frames.map(\.id) == [120, 131])
    }

    @Test func rejectsACorruptedFrame() {
        var buffer = [UInt8](SamsungProtocol.encode(.setNoiseControls, payload: [1]))
        buffer[4] ^= 0xFF   // flip the payload, leave the CRC stale

        #expect(SamsungProtocol.drain(&buffer).isEmpty)
    }

    @Test func skipsLeadingGarbage() {
        var buffer: [UInt8] = [0x00, 0x11, 0x22]
        buffer += [UInt8](SamsungProtocol.encode(.setNoiseControls, payload: [1]))

        #expect(SamsungProtocol.drain(&buffer).count == 1)
    }
}

struct StatusDecodingTests {

    @Test func readsBatteriesFromAStatusUpdate() {
        // revision, L, R, coupled, mainConnection, placement, case, charging
        let frame = SamsungProtocol.Frame(
            id: 96,
            payload: [1, 82, 79, 1, 0, 0x11, 65, 0],
            isFragment: false
        )

        guard case .status(let status) = SamsungMessage(frame: frame) else {
            Issue.record("Expected a status message")
            return
        }
        #expect(status.batteryLeft == 82)
        #expect(status.batteryRight == 79)
        #expect(status.batteryCase == 65)
    }

    @Test func readsNoiseModeFromAnExtendedStatus() {
        var payload = [UInt8](repeating: 0, count: 13)
        payload[2] = 90    // battery L
        payload[3] = 88    // battery R
        payload[7] = 40    // battery case
        payload[12] = 2    // ambient / transparency

        guard case .status(let status) = SamsungMessage(
            frame: SamsungProtocol.Frame(id: 97, payload: payload, isFragment: false)
        ) else {
            Issue.record("Expected a status message")
            return
        }
        #expect(status.batteryLeft == 90)
        #expect(status.batteryCase == 40)
        #expect(status.noiseMode == .transparency)
    }

    @Test func readsNoiseControlUpdate() {
        guard case .status(let status) = SamsungMessage(
            frame: SamsungProtocol.Frame(id: 119, payload: [1], isFragment: false)
        ) else {
            Issue.record("Expected a status message")
            return
        }
        #expect(status.noiseMode == .noiseCancelling)
        // Carries no battery, which is why the driver merges rather than replaces.
        #expect(status.batteryLeft == nil)
    }

    @Test func ignoresUnknownMessages() {
        let message = SamsungMessage(
            frame: SamsungProtocol.Frame(id: 200, payload: [], isFragment: false)
        )
        #expect(message == .unhandled(id: 200))
    }
}

struct BatteryLevelTests {

    /// Zero means "not reporting", not "flat". Rendering it as 0% would tell
    /// the user their buds are about to die when they simply are not saying.
    @Test func treatsZeroAndNilAsUnknown() {
        #expect(BatteryLevel(rawPercent: 0) == .unknown)
        #expect(BatteryLevel(rawPercent: nil) == .unknown)
        #expect(BatteryLevel(rawPercent: 0).display == "—")
    }

    @Test func clampsImpossibleReadings() {
        #expect(BatteryLevel(rawPercent: 140) == .percent(100))
    }

    /// The glance shows the bud that will die first, since that is the one
    /// worth knowing about.
    @Test func glancePrefersCombinedThenTheLowerBud() {
        var report = BatteryReport(combined: .percent(77))
        #expect(report.glance == .percent(77))

        report = BatteryReport(left: .percent(64), right: .percent(31))
        #expect(report.glance == .percent(31))

        #expect(BatteryReport().glance == .unknown)
    }
}

struct CapabilityTests {

    /// No ANC support drops the sound rail entirely and the rail reflows to
    /// two. Nothing should read as missing.
    @Test func soundSectionRequiresAnActualSoundCapability() {
        let generic: Set<Capability> = [.transport, .systemVolume, .micMute, .combinedBattery]
        #expect(!generic.hasSoundSection)

        let buds: Set<Capability> = generic.union([.noiseModeToggle])
        #expect(buds.hasSoundSection)
    }
}

struct DeviceIdentityTests {

    @Test func extractsTheVendorPrefix() {
        #expect(DeviceIdentity.oui(of: "9c-64-8b-11-22-33") == "9C648B")
        #expect(DeviceIdentity.oui(of: "9C:64:8B:11:22:33") == "9C648B")
        #expect(DeviceIdentity.oui(of: "nonsense") == nil)
    }
}
