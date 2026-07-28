//
//  PanelModel.swift
//  Lullabud
//
//  The single observable the views read from. Nothing here polls; every value
//  is written by a callback or a gesture.
//

import Observation
import SwiftUI

@MainActor
@Observable
final class PanelModel {

    private(set) var state: PanelState = .dormant

    /// Every known audio device, most-recently-connected first.
    private(set) var devices: [AudioDevice] = []

    /// Speakers are hidden until asked for.
    var showsSpeakers = false

    /// Which rail section the expanded panel is on.
    var section: RailSection = .play

    /// The display's own corner radius, so the tab's top-left corner can trace
    /// the bezel instead of cutting across it. Written by PanelController when
    /// the screen configuration changes; never polled.
    var bezelRadius: CGFloat = 0

    /// Bumped every time the tab wakes from dormant, and only then. Drives the
    /// entrance animation. Coming back to peek from expanded is a morph, not an
    /// arrival, so it deliberately does not bump.
    private(set) var wakeToken = 0

    func markWoken() { wakeToken &+= 1 }

    // MARK: - System audio

    /// The device row the cursor is currently over, if any. Set by the view,
    /// read by the controller when a swipe lands.
    var hoveredDevice: String?

    var isMicMuted = false
    var outputVolume: Double = 0
    var ancStrength: Int = 50

    // MARK: - Focus

    /// The device the peek row is talking about: the connected one if there is
    /// one, otherwise the most recently connected known device.
    var focused: AudioDevice? {
        devices.first { $0.connection == .connected }
            ?? devices.first { $0.connection == .connecting }
            ?? visibleDevices.first
    }

    var isFocusedConnected: Bool {
        focused?.connection == .connected
    }

    // MARK: - Device list

    func apply(devices incoming: [AudioDevice], hidden: Set<String>) {
        var merged = incoming.filter { !hidden.contains($0.address) }

        // Carry forward anything a driver told us that the paired-device scan
        // cannot know: per-bud battery, noise mode, side-channel capabilities.
        for index in merged.indices {
            guard let existing = devices.first(where: { $0.address == merged[index].address }),
                  merged[index].connection == .connected else { continue }

            merged[index].noiseMode = existing.noiseMode
            merged[index].capabilities.formUnion(existing.capabilities)
            if case .unknown = merged[index].battery.left { merged[index].battery.left = existing.battery.left }
            if case .unknown = merged[index].battery.right { merged[index].battery.right = existing.battery.right }
            if case .unknown = merged[index].battery.case { merged[index].battery.case = existing.battery.case }
        }

        devices = merged
        clampSection()
    }

    func setConnection(_ connection: ConnectionState, for address: String) {
        mutate(address) { $0.connection = connection }
    }

    func setBattery(_ battery: BatteryReport, for address: String) {
        mutate(address) { $0.battery = battery }
    }

    func setNoiseMode(_ mode: NoiseMode, for address: String) {
        mutate(address) { $0.noiseMode = mode }
    }

    func setCapabilities(_ capabilities: Set<Capability>, for address: String) {
        mutate(address) { $0.capabilities = capabilities }
        clampSection()
    }

    private func mutate(_ address: String, _ change: (inout AudioDevice) -> Void) {
        guard let index = devices.firstIndex(where: { $0.address == address }) else { return }
        change(&devices[index])
    }

    // MARK: - Transitions

    func transition(to next: PanelState) {
        guard next != state else { return }
        withAnimation(next == .dormant ? Theme.Motion.retract : Theme.Motion.unfurl) {
            state = next
        }
    }

    /// Applied without resizing the footprint, for swaps inside peek.
    func swapWithinPeek(to next: PanelState) {
        guard next.isPeekFootprint, state.isPeekFootprint else { return }
        withAnimation(Theme.Motion.contentSwap) { state = next }
    }

    // MARK: - Derived

    var visibleDevices: [AudioDevice] {
        showsSpeakers ? devices : devices.filter { !$0.kind.isHiddenByDefault }
    }

    var capabilities: Set<Capability> { focused?.capabilities ?? [] }

    /// Rail sections the connected device actually justifies. No ANC support
    /// drops the sound icon entirely and the rail reflows to two — nothing
    /// should read as missing.
    var availableSections: [RailSection] {
        var sections: [RailSection] = []
        if !capabilities.isDisjoint(with: [.transport, .systemVolume, .micMute]) {
            sections.append(.play)
        }
        sections.append(.device)
        if capabilities.hasSoundSection {
            sections.append(.sound)
        }
        return sections
    }

    /// Keeps the rail from pointing at a section that no longer exists — which
    /// is exactly what happens the moment a speaker becomes the focused device.
    private func clampSection() {
        let available = availableSections
        guard !available.contains(section), let first = available.first else { return }
        section = first
    }
}
