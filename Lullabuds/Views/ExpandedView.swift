//
//  ExpandedView.swift
//  Lullabud
//
//  The unfurled tab. Sections live on an icon rail, not text tabs; the active
//  icon lifts on a glass capsule. A battery glance stays pinned top-right.
//
//  Nothing in here decides for itself whether a control should exist. Every
//  section reads `model.capabilities`, which comes from the driver. A speaker
//  with no ANC drops the sound rail and the whole panel reflows; no view code
//  knows what a speaker is.
//

import SwiftUI

struct ExpandedView: View {

    @Bindable var model: PanelModel
    var actions: PanelActions

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GlassTab(
            bezelRadius: model.bezelRadius,
            radius: Theme.Metric.expandedRadius,
            rim: Theme.Metric.rim
        ) {
            HStack(spacing: 0) {
                IconRail(model: model)

                VStack(alignment: .leading, spacing: 16) {
                    header
                    sectionBody
                    Spacer(minLength: 0)
                }
                .padding(.top, 16)
                .padding(.trailing, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(Theme.Palette.ink(scheme))
            .animation(Theme.Motion.contentSwap, value: model.section)
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.focused?.name ?? "Nothing to sing to yet")
                    .font(.system(size: 16.5, weight: .semibold))
                    .tracking(-0.2)
                    .lineLimit(1)

                Text(subtitle)
                    .font(Theme.Font.hint)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            // Pinned in every section, so battery is never something you have
            // to go looking for.
            if let device = model.focused, case .percent = device.battery.glance {
                Text(device.battery.glance.display)
                    .font(Theme.Font.battery)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Theme.Palette.ink(scheme).opacity(0.08)))
            }
        }
    }

    private var subtitle: String {
        guard let connection = model.focused?.connection else {
            return "Nothing paired that sings"
        }
        switch connection {
        case .connected: return "Listening here"
        case .connecting: return "Waking up"
        case .failed: return "Still asleep"
        case .disconnected: return "Swipe right to bring it over"
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private var sectionBody: some View {
        switch model.section {
        case .play: PlaySection(model: model, actions: actions)
        case .device: DeviceSection(model: model, actions: actions)
        case .sound: SoundSection(model: model, actions: actions)
        }
    }
}

// MARK: - Icon rail

private struct IconRail: View {

    @Bindable var model: PanelModel
    @Environment(\.colorScheme) private var scheme
    @Namespace private var capsule

    var body: some View {
        VStack(spacing: 6) {
            ForEach(model.availableSections) { section in
                let isActive = section == model.section

                Button {
                    withAnimation(Theme.Motion.contentSwap) { model.section = section }
                } label: {
                    Image(systemName: section.symbol)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(
                            isActive ? Theme.Palette.accent
                                     : Theme.Palette.ink(scheme).opacity(0.42)
                        )
                        .frame(width: 38, height: 34)
                        .background {
                            if isActive {
                                // The active icon lifts on its own piece of glass.
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(Theme.Palette.ink(scheme).opacity(scheme == .dark ? 0.16 : 0.10))
                                    .matchedGeometryEffect(id: "rail", in: capsule)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)
        }
        .padding(.top, 16)
        .padding(.horizontal, 8)
        .frame(width: 54)
        .animation(Theme.Motion.contentSwap, value: model.availableSections)
    }
}

// MARK: - Play

private struct PlaySection: View {

    @Bindable var model: PanelModel
    var actions: PanelActions

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if model.capabilities.contains(.transport) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: "Transport")
                    TransportRow(
                        onPrevious: { actions.press(.previous) },
                        onPlayPause: { actions.press(.playPause) },
                        onNext: { actions.press(.next) }
                    )
                }
            }

            if model.capabilities.contains(.systemVolume) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: "Volume")
                    GlassSlider(
                        symbol: "speaker.wave.2.fill",
                        value: Binding(
                            get: { model.outputVolume },
                            set: { actions.setVolume($0) }
                        )
                    )
                }
            }

            if model.capabilities.contains(.micMute) {
                MicMuteButton(isMuted: model.isMicMuted, action: actions.toggleMicMute)
            }
        }
    }
}

// MARK: - Device

private struct DeviceSection: View {

    @Bindable var model: PanelModel
    var actions: PanelActions

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            batteries

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    SectionLabel(text: "Devices")
                    Spacer(minLength: 0)
                    Button {
                        actions.setShowsSpeakers(!model.showsSpeakers)
                    } label: {
                        Image(systemName: model.showsSpeakers ? "hifispeaker.fill" : "hifispeaker")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                VStack(spacing: 5) {
                    ForEach(model.visibleDevices) { device in
                        DeviceRow(device: device) { hovering in
                            actions.setHoveredDevice(hovering ? device.address : nil)
                        }
                    }
                }
            }
        }
    }

    /// Per-bud rings when the buds report per bud; one large ring when all
    /// there is is a single figure. Nothing at all when the device does not
    /// report — a row of dashes is not information.
    @ViewBuilder
    private var batteries: some View {
        let capabilities = model.capabilities
        let battery = model.focused?.battery ?? BatteryReport()

        if capabilities.contains(.perBudBattery) {
            HStack(spacing: 14) {
                BatteryRing(label: "Left", level: battery.left, diameter: 58)
                BatteryRing(label: "Right", level: battery.right, diameter: 58)
                if capabilities.contains(.caseBattery) {
                    BatteryRing(label: "Case", level: battery.case, diameter: 58)
                }
            }
            .frame(maxWidth: .infinity)
        } else if capabilities.contains(.combinedBattery) {
            HStack {
                Spacer(minLength: 0)
                BatteryRing(label: "Device", level: battery.combined, diameter: 84)
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Sound

private struct SoundSection: View {

    @Bindable var model: PanelModel
    var actions: PanelActions

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if model.capabilities.contains(.noiseModeToggle) {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: "Noise")
                    NoiseModePicker(
                        mode: model.focused?.noiseMode ?? .off,
                        onSelect: actions.setNoiseMode
                    )
                }
            }

            // The strength slider only means anything while ANC is actually on,
            // so it leaves with it rather than sitting there inert.
            if model.capabilities.contains(.ancStrength),
               model.focused?.noiseMode == .noiseCancelling {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(text: "Hush strength")
                    GlassSlider(
                        symbol: "waveform",
                        value: Binding(
                            get: { Double(model.ancStrength) / 100 },
                            set: { actions.setANCStrength(Int($0 * 100)) }
                        )
                    )
                }
            }
        }
    }
}
