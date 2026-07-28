//
//  HoverZone.swift
//  Lullabud
//
//  An invisible catch zone pinned to the absolute top-left of the screen.
//  A tracking area, not a global mouse monitor: no permissions prompt, no
//  continuous event stream, and nothing running while the cursor is elsewhere.
//

import AppKit

@MainActor
protocol HoverZoneDelegate: AnyObject {
    func hoverZoneDidEnter()
    func hoverZoneDidExit()
}

final class HoverZoneView: NSView {

    weak var delegate: (any HoverZoneDelegate)?
    private var tracking: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: bounds,
            // .activeAlways so it works without the app ever being frontmost.
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        tracking = area
    }

    /// Transparent to clicks. The top-left corner belongs to the Apple menu and
    /// the close button; Lullabud only listens, it never intercepts.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func mouseEntered(with event: NSEvent) {
        delegate?.hoverZoneDidEnter()
    }

    override func mouseExited(with event: NSEvent) {
        delegate?.hoverZoneDidExit()
    }
}

/// A borderless, transparent, click-through window that exists only to carry
/// the tracking area.
@MainActor
final class HoverZoneWindow: NSWindow {

    private let zone = HoverZoneView()

    init(delegate: any HoverZoneDelegate) {
        super.init(
            contentRect: .zero,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        zone.delegate = delegate

        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        contentView = zone
    }

    /// Pinned to the absolute corner of the physical screen — `frame`, not
    /// `visibleFrame`, so the menu bar does not push it down.
    func anchor(to screen: NSScreen) {
        let size = Tuning.hoverZoneSize
        setFrame(
            NSRect(x: screen.frame.minX,
                   y: screen.frame.maxY - size,
                   width: size,
                   height: size),
            display: false
        )
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
