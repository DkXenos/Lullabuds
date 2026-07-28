//
//  Indicators.swift
//  Lullabud
//
//  The read-at-a-glance pieces of the peek row. High contrast, no ornament:
//  decoration lives in the frame and the margins, never over a value.
//

import SwiftUI

/// Connection light. Green when the buds are actually ours.
struct StatusDot: View {

    var state: ConnectionState

    private var color: Color {
        switch state {
        case .connected: Theme.Palette.live
        case .connecting: Theme.Palette.accent
        case .failed, .disconnected: Theme.Palette.dim
        }
    }

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: Theme.Metric.statusDot, height: Theme.Metric.statusDot)
    }
}

/// Three bars, bottom-aligned. Their shape *is* the noise mode — no label
/// needed once you have seen it twice.
struct NoisePips: View {

    var mode: NoiseMode
    var active: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(Array(mode.pips.enumerated()), id: \.offset) { _, height in
                Capsule(style: .continuous)
                    .fill(active ? Theme.Palette.accent : Theme.Palette.dim)
                    .frame(width: 2.5, height: height)
            }
        }
        .frame(height: 15, alignment: .bottom)
        .animation(Theme.Motion.contentSwap, value: mode)
    }
}

/// The swipe-right affordance. A chevron leaning into the direction of travel,
/// breathing just enough to say "this is the thing to do".
struct SwipeHint: View {

    @State private var lean = false

    var body: some View {
        Image(systemName: "chevron.compact.right")
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(Theme.Palette.accent)
            .offset(x: lean ? 2.5 : -2.5)
            .onAppear {
                // Only ever runs while the peek row is on screen; dormant stays
                // animation-free.
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) {
                    lean = true
                }
            }
    }
}
