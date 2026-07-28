//
//  PeekView.swift
//  Lullabud
//
//  Name · battery · noise mode, and an affordance saying "swipe right".
//  Connecting and the shrug live in the same footprint, so the tab never
//  changes size while the user is waiting on it.
//

import SwiftUI

struct PeekView: View {

    @Bindable var model: PanelModel
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GlassTab(
            bezelRadius: model.bezelRadius,
            radius: Theme.Metric.peekRadius,
            rim: Theme.Metric.rim
        ) {
            Group {
                switch model.state {
                case .connecting: connecting
                case .failed: shrug
                default: row
                }
            }
            .padding(.leading, Theme.Metric.peekLeading)
            .padding(.trailing, Theme.Metric.peekTrailing)
            .foregroundStyle(Theme.Palette.ink(scheme))
        }
    }

    // MARK: - The resting row

    @ViewBuilder
    private var row: some View {
        if let device = model.focused {
            HStack(spacing: Theme.Metric.rowGap) {
                StatusDot(state: device.connection)

                Text(device.name)
                    .font(Theme.Font.deviceName)
                    .tracking(Theme.Font.nameTracking)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)

                if device.connection == .connected {
                    Text(device.battery.glance.display)
                        .font(Theme.Font.battery)
                    NoisePips(mode: device.noiseMode, active: true)
                } else {
                    // Nothing is known until we own the device, so the row
                    // offers the action instead of pretending to have data.
                    SwipeHint()
                }
            }
        } else {
            empty
        }
    }

    // MARK: - Nothing paired yet

    private var empty: some View {
        HStack(spacing: Theme.Metric.rowGap) {
            StatusDot(state: .disconnected)
            Text("Nothing to sing to yet")
                .font(Theme.Font.deviceName)
                .tracking(Theme.Font.nameTracking)
                .opacity(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Connecting
    //
    // The swipe is instant, the connection takes two to five seconds. Without
    // this the user cannot tell whether anything happened.

    private var connecting: some View {
        HStack(spacing: Theme.Metric.rowGap) {
            StatusDot(state: .connecting)
            Text(model.focused.map { "Waking \($0.name)" } ?? "Waking")
                .font(Theme.Font.deviceName)
                .tracking(Theme.Font.nameTracking)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.8)
        }
    }

    // MARK: - Failure
    //
    // A shrug, not an error dialog. Shown briefly, then forgotten.

    private var shrug: some View {
        HStack(spacing: Theme.Metric.rowGap) {
            StatusDot(state: .failed)
            Text("Still asleep")
                .font(Theme.Font.deviceName)
                .tracking(Theme.Font.nameTracking)
                .frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "zzz")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.Palette.dim)
        }
    }
}
