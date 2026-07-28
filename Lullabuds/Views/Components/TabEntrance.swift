//
//  TabEntrance.swift
//  Lullabud
//
//  The tab is pulled out of the bezel, not faded in.
//
//  Two springs run at once and deliberately disagree. The body scales from flat
//  against the corner to full size on a tight spring; the silhouette's free
//  edges run on a looser one, so they are still travelling after the body has
//  arrived and overshoot before settling. That disagreement is the gel.
//

import SwiftUI

// MARK: - Stretch, carried down to the shape

private struct TabStretchKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    /// How far the tab's free edges are bulging right now. Read by `GlassTab`
    /// and handed to the silhouette, which is what makes the frosted backdrop
    /// deform along with it.
    var tabStretch: CGFloat {
        get { self[TabStretchKey.self] }
        set { self[TabStretchKey.self] = newValue }
    }
}

// MARK: - The entrance

struct TabEntrance: ViewModifier {

    /// Bumped by PanelController every time the tab wakes from dormant.
    /// Re-entering peek from expanded does not bump it — that is a morph, not
    /// an arrival, and it should not be re-thrown out of the corner.
    var token: Int

    @State private var reveal: CGFloat = 1
    @State private var stretch: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .environment(\.tabStretch, stretch)
            // Anchored to the corner it is being pulled out of, so both axes
            // grow away from the bezel and nothing drifts across the screen
            // edges it is welded to.
            .scaleEffect(
                x: Theme.Motion.entranceScale + (1 - Theme.Motion.entranceScale) * reveal,
                y: Theme.Motion.entranceScale + (1 - Theme.Motion.entranceScale) * reveal,
                anchor: .topLeading
            )
            .opacity(Double(min(reveal * 2.2, 1)))
            .onChange(of: token, initial: true) { _, _ in run() }
    }

    private func run() {
        var flat = Transaction()
        flat.disablesAnimations = true
        withTransaction(flat) {
            reveal = 0
            stretch = Theme.Motion.entranceStretch
        }

        withAnimation(Theme.Motion.dropIn) { reveal = 1 }
        withAnimation(Theme.Motion.gelSettle) { stretch = 0 }
    }
}

extension View {
    func tabEntrance(token: Int) -> some View {
        modifier(TabEntrance(token: token))
    }
}
