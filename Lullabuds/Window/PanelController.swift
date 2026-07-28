//
//  PanelController.swift
//  Lullabud
//
//  Owns the two windows and the state machine between them.
//
//  Nothing here polls. The only timers in the app are the dwell and the grace
//  period, both one-shot, both cancelled the moment they stop being relevant.
//

import AppKit
import SwiftUI

@MainActor
final class PanelController: NSObject {

    private let model: PanelModel
    private let actions: PanelActions
    private var panel: CornerPanel!
    private var hoverZone: HoverZoneWindow!
    private let gestures = GestureRecognizer()

    private var dwell: DispatchWorkItem?
    private var grace: DispatchWorkItem?

    private var screen: NSScreen {
        NSScreen.main ?? NSScreen.screens.first!
    }

    init(model: PanelModel, actions: PanelActions) {
        self.model = model
        self.actions = actions
        super.init()

        let root = NSHostingView(rootView: PanelRootView(model: model, actions: actions))
        root.frame = NSRect(origin: .zero, size: Theme.Metric.expandedSize)

        panel = CornerPanel(content: root)
        panel.bindDelegate(self)

        hoverZone = HoverZoneWindow(delegate: self)

        gestures.onSwipe = { [weak self] in self?.handle(swipe: $0) }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )

        model.bezelRadius = ScreenGeometry.cornerRadius(of: screen)
        hoverZone.anchor(to: screen)
        hoverZone.orderFront(nil)
        // Nothing is shown until the corner is touched. The panel is not merely
        // transparent when dormant — it is not on screen at all.
    }

    // MARK: - Layout

    private func layout(for state: PanelState, animated: Bool) {
        hoverZone.anchor(to: screen)
        guard state.isVisible else { return }
        panel.anchor(
            to: screen,
            size: state.footprint,
            animated: animated,
            duration: Theme.Motion.unfurlDuration
        )
    }

    @objc private func screenParametersChanged() {
        model.bezelRadius = ScreenGeometry.cornerRadius(of: screen)
        layout(for: model.state, animated: false)
    }

    // MARK: - State machine

    private func show(_ state: PanelState) {
        cancelGrace()
        let wasHidden = !model.state.isVisible

        // Size the window before it is seen, so the tab arrives already whole
        // rather than growing into place from whatever it was last.
        layout(for: state, animated: !wasHidden)
        model.transition(to: state)

        if wasHidden {
            model.markWoken()
            // No window-level fade: the tab's own entrance is the arrival,
            // and cross-fading it would only mute the stretch.
            panel.alphaValue = 1
            panel.orderFront(nil)
        }
    }

    private func retract() {
        cancelDwell()
        cancelGrace()
        guard model.state.isVisible else { return }
        model.transition(to: .dormant)

        NSAnimationContext.runAnimationGroup { context in
            context.duration = Theme.Motion.retractDuration
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        } completionHandler: { [weak self] in
            guard let self, !self.model.state.isVisible else { return }
            // Off screen entirely: no window, no layer, nothing to composite.
            self.panel.orderOut(nil)
        }
    }

    private func handle(swipe: SwipeDirection) {
        switch (swipe, model.state) {
        case (.down, .peek):
            show(.expanded)
        case (.up, .expanded):
            show(.peek)
        case (.right, .peek):
            // Take the most-recently-connected device. If it is already ours
            // there is nothing to take, and the swipe is a no-op.
            if let focused = model.focused, focused.connection != .connected {
                actions.connect(focused.address)
            }
        case (.right, .expanded):
            // Same gesture, aimed at whichever row the cursor is over — one
            // thing to learn, not two.
            if let hovered = model.hoveredDevice {
                actions.connect(hovered)
            }
        default:
            break
        }
    }

    // MARK: - Timers

    /// With `Tuning.dwell` at zero this is not a timer at all — the tab is up
    /// on the same runloop pass the cursor reaches the corner. The timer path
    /// stays for the case where the corner needs calming down again.

    private func startDwell() {
        cancelDwell()
        guard Tuning.dwell > 0 else {
            show(.peek)
            return
        }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.model.state == .dormant else { return }
            self.show(.peek)
        }
        dwell = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Tuning.dwell, execute: work)
    }

    private func cancelDwell() {
        dwell?.cancel()
        dwell = nil
    }

    private func startGrace() {
        cancelGrace()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.model.state != .dormant else { return }
            self.retract()
        }
        grace = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Tuning.grace, execute: work)
    }

    private func cancelGrace() {
        grace?.cancel()
        grace = nil
    }
}

// MARK: - Hover zone

extension PanelController: HoverZoneDelegate {

    func hoverZoneDidEnter() {
        guard model.state == .dormant else { return }
        startDwell()
    }

    func hoverZoneDidExit() {
        cancelDwell()
        guard model.state.isVisible else { return }
        // The panel now appears directly under a cursor that may not move
        // again, so its own mouseEntered cannot be relied on to have fired.
        // Leaving the catch zone is the one moment we are certain to hear
        // about, so decide from the cursor position rather than from tracking.
        if !panelContainsCursor {
            startGrace()
        }
    }

    /// A single read of the cursor, on an event we already received — not a
    /// poll, and nothing is left running afterwards.
    private var panelContainsCursor: Bool {
        panel.isVisible && panel.frame.contains(NSEvent.mouseLocation)
    }
}

// MARK: - Panel

extension PanelController: CornerPanelDelegate {

    /// Once the panel is visible the interactive region is the whole panel, so
    /// the cursor can move freely over it without dismissing.
    func panelMouseDidEnter() {
        cancelGrace()
    }

    func panelMouseDidExit() {
        guard model.state != .dormant else { return }
        startGrace()
    }

    func panelDidReceiveScroll(_ event: NSEvent) {
        gestures.handle(event)
    }
}
