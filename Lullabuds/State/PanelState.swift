//
//  PanelState.swift
//  Lullabud
//

import Foundation
import SwiftUI

enum PanelState: Equatable {
    /// Nothing on screen at all. The panel window is ordered out; the only
    /// thing left in the corner is the invisible catch zone.
    case dormant
    /// Name · battery · noise mode, and an affordance saying "swipe right".
    case peek
    /// Transient, inside the peek footprint. The swipe is instant; the
    /// connection takes seconds. Without this the user cannot tell it worked.
    case connecting
    /// A shrug, not an error. Shown briefly, then forgotten.
    case failed
    /// Unfurled downward: icon rail, device list, controls.
    case expanded

    /// Every state that is drawn inside the peek footprint.
    var isPeekFootprint: Bool {
        switch self {
        case .peek, .connecting, .failed: true
        case .dormant, .expanded: false
        }
    }

    /// What the tab actually draws.
    var tabSize: CGSize {
        switch self {
        case .dormant: Theme.Metric.dormantSize
        case .peek, .connecting, .failed: Theme.Metric.peekSize
        case .expanded: Theme.Metric.expandedSize
        }
    }

    /// What the window occupies: the tab plus transparent slack below and to
    /// the right, so the gel can overshoot without the window frame clipping
    /// it. Those pixels stay fully transparent, and the window server routes
    /// clicks on transparent pixels straight through to the desktop.
    var footprint: CGSize {
        guard isVisible else { return Theme.Metric.dormantSize }
        let tab = tabSize
        return CGSize(
            width: tab.width + Theme.Metric.gelHeadroom,
            height: tab.height + Theme.Metric.gelHeadroom
        )
    }

    /// The tab's own bottom-right corner. The top-left corner is never a
    /// constant — it comes from the display, see `ScreenGeometry`.
    var cornerRadius: CGFloat {
        switch self {
        case .dormant: 0
        case .peek, .connecting, .failed: Theme.Metric.peekRadius
        case .expanded: Theme.Metric.expandedRadius
        }
    }

    var rim: CGFloat { Theme.Metric.rim }

    /// Nothing is drawn when dormant, so the corner belongs entirely to the
    /// Apple menu again.
    var isVisible: Bool { self != .dormant }
}

/// Which rail section the expanded panel is showing.
enum RailSection: String, CaseIterable, Identifiable {
    case play
    case device
    case sound

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .play: "play.fill"
        case .device: "airpods.gen3"
        case .sound: "slider.horizontal.3"
        }
    }
}
