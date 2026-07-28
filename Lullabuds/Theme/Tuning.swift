//
//  Tuning.swift
//  Lullabud
//
//  Behavioural constants. There is no preferences window by design — this file
//  is the preferences window.
//

import Foundation

enum Tuning {

    // MARK: - Corner trigger

    /// The invisible catch zone pinned to the absolute top-left of the screen.
    /// A corner is an infinitely large target, so this only has to be big
    /// enough to catch the throw.
    static let hoverZoneSize: CGFloat = 8

    /// How long the cursor must rest in the corner before Lullabud wakes.
    /// Zero: the throw into the corner is deliberate enough on its own, and any
    /// delay makes the tab feel like it is deciding whether to bother. Raise
    /// this if the corner starts firing by accident.
    static let dwell: TimeInterval = 0

    /// Once visible, how long the cursor may wander off before it retracts.
    static let grace: TimeInterval = 0.60

    // MARK: - Gestures

    /// Accumulated scroll distance, in points, before a swipe is recognised.
    static let swipeThreshold: CGFloat = 34

    /// How much one axis must beat the other for the swipe to count as
    /// directional rather than diagonal drift.
    static let axisDominance: CGFloat = 1.6

    /// A recognised swipe locks out further recognition until the fingers lift,
    /// so momentum scrolling cannot fire the same gesture twice.
    static let gestureRearmDelay: TimeInterval = 0.35

    // MARK: - Geometry

    /// The radius the tab's top-left corner curves to, so it disappears into
    /// the physical bezel instead of cutting across it.
    ///
    /// This is the dial for the single most important thing about how the tab
    /// sits on the machine, and it has to be set by eye: macOS does not expose
    /// the display's corner radius anywhere, and the corner mask is applied
    /// below the framebuffer so a screenshot cannot be measured either. See
    /// `ScreenGeometry`.
    ///
    /// Nudge it a point at a time. Too small leaves a sliver of glass poking
    /// past the bezel curve; too large leaves a wedge of desktop showing
    /// through inside it. A square external monitor wants 0.
    static let bezelRadius: CGFloat = 12

    // MARK: - Bluetooth (used from Milestone 3)

    /// `openConnection()` blocks. If the buds are in their case it will hang
    /// until the stack gives up, which is far longer than anyone will wait.
    static let connectTimeout: TimeInterval = 8.0

    /// How long the shrug stays up before returning to peek.
    static let failureDwell: TimeInterval = 2.0
}
