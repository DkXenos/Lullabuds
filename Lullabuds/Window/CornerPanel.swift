//
//  CornerPanel.swift
//  Lullabud
//
//  The panel itself: a non-activating NSPanel flush against the top-left of the
//  screen. It must never steal focus from whatever the user is actually doing.
//

import AppKit

@MainActor
protocol CornerPanelDelegate: AnyObject {
    func panelDidReceiveScroll(_ event: NSEvent)
    func panelMouseDidEnter()
    func panelMouseDidExit()
}

/// Sits over the hosted SwiftUI content purely to own a tracking area.
/// `hitTest` returns nil so it never swallows anything.
final class PanelTrackingView: NSView {

    weak var delegate: (any CornerPanelDelegate)?
    private var tracking: NSTrackingArea?

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self
        )
        addTrackingArea(area)
        tracking = area
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func mouseEntered(with event: NSEvent) {
        delegate?.panelMouseDidEnter()
    }

    override func mouseExited(with event: NSEvent) {
        delegate?.panelMouseDidExit()
    }
}

@MainActor
final class CornerPanel: NSPanel {

    weak var panelDelegate: (any CornerPanelDelegate)?

    init(content: NSView) {
        super.init(
            contentRect: NSRect(origin: .zero, size: Theme.Metric.dormantSize),
            // .nonactivatingPanel is the whole point: the panel can be used
            // without the frontmost app ever losing focus.
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false          // the view draws its own recess and shadow
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isReleasedWhenClosed = false
        animationBehavior = .none

        let container = NSView()
        let tracker = PanelTrackingView()
        container.addSubview(content)
        container.addSubview(tracker)
        contentView = container

        // Constraints rather than autoresizing masks: the window changes size
        // by a lot between states and springs must not leave the content
        // trailing behind its frame.
        for view in [content, tracker] {
            view.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                view.leadingAnchor.constraint(equalTo: container.leadingAnchor),
                view.trailingAnchor.constraint(equalTo: container.trailingAnchor),
                view.topAnchor.constraint(equalTo: container.topAnchor),
                view.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            ])
        }

        self.tracker = tracker
    }

    private var tracker: PanelTrackingView?

    func bindDelegate(_ delegate: any CornerPanelDelegate) {
        panelDelegate = delegate
        tracker?.delegate = delegate
    }

    /// Intercepted before AppKit dispatches, so the hosted SwiftUI view can
    /// never eat a swipe on its way past.
    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel {
            panelDelegate?.panelDidReceiveScroll(event)
            return
        }
        super.sendEvent(event)
    }

    /// Flush with the physical top-left. `frame`, not `visibleFrame` — the tab
    /// sits over the menu bar, it does not tuck under it.
    func anchor(to screen: NSScreen, size: CGSize, animated: Bool, duration: TimeInterval) {
        let target = NSRect(
            x: screen.frame.minX,
            y: screen.frame.maxY - size.height,
            width: size.width,
            height: size.height
        )
        guard animated else {
            setFrame(target, display: true)
            return
        }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = duration
            context.timingFunction = CAMediaTimingFunction(name: .easeOut)
            context.allowsImplicitAnimation = true
            animator().setFrame(target, display: true)
        }
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
