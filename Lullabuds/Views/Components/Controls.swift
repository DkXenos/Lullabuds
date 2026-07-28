//
//  Controls.swift
//  Lullabud
//
//  The pieces the expanded panel is assembled from.
//
//  Ornament lives in the frame, the dormant state and the margins. Nothing in
//  this file sits behind a value the user needs to read.
//

import SwiftUI

// MARK: - Section heading

struct SectionLabel: View {
    var text: String

    var body: some View {
        Text(text.uppercased())
            .font(Theme.Font.sectionLabel)
            .tracking(Theme.Font.labelTracking)
            .foregroundStyle(.secondary)
    }
}

// MARK: - Battery ring

/// A single battery reading. Unknown draws an empty track and a dash — never a
/// zero, which would read as flat rather than silent.
struct BatteryRing: View {

    var label: String
    var level: BatteryLevel
    var diameter: CGFloat

    @Environment(\.colorScheme) private var scheme

    private var fraction: Double {
        Double(level.value ?? 0) / 100
    }

    private var tint: Color {
        guard let value = level.value else { return Theme.Palette.dim }
        return value <= 15 ? .orange : Theme.Palette.accent
    }

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                Circle()
                    .stroke(Theme.Palette.ink(scheme).opacity(0.12), lineWidth: diameter * 0.09)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(
                        tint,
                        style: StrokeStyle(lineWidth: diameter * 0.09, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                    .animation(Theme.Motion.contentSwap, value: fraction)

                Text(level.display)
                    .font(.system(size: diameter * 0.26, weight: .semibold).monospacedDigit())
            }
            .frame(width: diameter, height: diameter)

            Text(label)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - Transport

struct TransportRow: View {

    var onPrevious: () -> Void
    var onPlayPause: () -> Void
    var onNext: () -> Void

    var body: some View {
        HStack(spacing: 22) {
            key("backward.fill", size: 16, action: onPrevious)
            key("playpause.fill", size: 21, action: onPlayPause)
            key("forward.fill", size: 16, action: onNext)
        }
        .frame(maxWidth: .infinity)
    }

    private func key(_ symbol: String, size: CGFloat, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .medium))
                .frame(width: 44, height: 36)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Mic mute

/// Prominent and unmistakable when active: this is the control the user needs
/// to be able to read the state of from across the room, mid-call.
struct MicMuteButton: View {

    var isMuted: Bool
    var action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: isMuted ? "mic.slash.fill" : "mic.fill")
                    .font(.system(size: 14, weight: .semibold))
                Text(isMuted ? "Muted" : "Mic live")
                    .font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
            }
            .foregroundStyle(isMuted ? Color.white : Theme.Palette.ink(scheme))
            .padding(.horizontal, 13)
            .frame(height: 38)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isMuted ? Color.red : Theme.Palette.ink(scheme).opacity(0.08))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(Theme.Motion.contentSwap, value: isMuted)
    }
}

// MARK: - Slider

struct GlassSlider: View {

    var symbol: String
    var value: Binding<Double>

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 16)

            Slider(value: value, in: 0...1)
                .controlSize(.small)
                .tint(Theme.Palette.accent)
        }
    }
}

// MARK: - Noise mode

struct NoiseModePicker: View {

    var mode: NoiseMode
    var onSelect: (NoiseMode) -> Void

    @Environment(\.colorScheme) private var scheme
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 4) {
            ForEach(NoiseMode.allCases) { candidate in
                let isActive = candidate == mode
                Button {
                    onSelect(candidate)
                } label: {
                    Text(candidate.label)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(isActive ? Color.white : Theme.Palette.ink(scheme).opacity(0.6))
                        .frame(maxWidth: .infinity)
                        .frame(height: 30)
                        .background {
                            if isActive {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(Theme.Palette.accent)
                                    .matchedGeometryEffect(id: "noise", in: pill)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.Palette.ink(scheme).opacity(0.07))
        }
        .animation(Theme.Motion.contentSwap, value: mode)
    }
}

// MARK: - Device row

struct DeviceRow: View {

    var device: AudioDevice
    /// Scroll events are intercepted at the window level, before SwiftUI ever
    /// sees them, so a row cannot recognise its own swipe. Instead it reports
    /// when the cursor is over it, and the controller routes the swipe to
    /// whichever row that was.
    var onHoverChange: (Bool) -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        HStack(spacing: 10) {
            StatusDot(state: device.connection)

            VStack(alignment: .leading, spacing: 1) {
                Text(device.name)
                    .font(.system(size: 13, weight: .semibold))
                    .tracking(Theme.Font.nameTracking)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            if case .percent = device.battery.glance {
                Text(device.battery.glance.display)
                    .font(.system(size: 12.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 11)
        .frame(height: 44)
        .background {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Theme.Palette.ink(scheme).opacity(device.connection == .connected ? 0.09 : 0.04))
        }
        .contentShape(Rectangle())
        .onHover(perform: onHoverChange)
    }

    private var subtitle: String {
        switch device.connection {
        case .connected: "Listening here"
        case .connecting: "Waking up"
        case .failed: "Still asleep"
        case .disconnected: device.kind == .speaker ? "Speaker" : "Swipe right"
        }
    }
}
