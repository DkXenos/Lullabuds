//
//  GestureRecognizer.swift
//  Lullabud
//
//  Gesture-only by design: no click fallbacks, no keyboard shortcuts.
//  Trackpad swipes, accumulated from scroll deltas.
//

import AppKit

enum SwipeDirection {
    case up, down, left, right
}

/// Accumulates scroll deltas into a single directional swipe per finger-down.
/// Momentum scrolling arrives as a long tail of events after the fingers lift;
/// the armed flag makes sure that tail cannot fire the same gesture twice.
@MainActor
final class GestureRecognizer {

    var onSwipe: ((SwipeDirection) -> Void)?

    private var accumulatedX: CGFloat = 0
    private var accumulatedY: CGFloat = 0
    private var armed = true
    private var rearm: DispatchWorkItem?

    func handle(_ event: NSEvent) {
        switch event.phase {
        case .began:
            reset()
            armed = true
        case .cancelled:
            reset()
        default:
            break
        }

        // Once the fingers lift, everything left is momentum. Ignore it.
        guard event.momentumPhase == [] else { return }
        guard armed else { return }

        // Measure physical finger travel, not content travel, so the gesture
        // means the same thing whether or not natural scrolling is on.
        let sign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        accumulatedX += event.scrollingDeltaX * sign
        accumulatedY += event.scrollingDeltaY * sign

        let magX = abs(accumulatedX)
        let magY = abs(accumulatedY)

        if magX >= Tuning.swipeThreshold, magX > magY * Tuning.axisDominance {
            fire(accumulatedX > 0 ? .right : .left)
        } else if magY >= Tuning.swipeThreshold, magY > magX * Tuning.axisDominance {
            fire(accumulatedY > 0 ? .down : .up)
        }

        if event.phase == .ended {
            reset()
        }
    }

    private func fire(_ direction: SwipeDirection) {
        armed = false
        reset()
        onSwipe?(direction)

        rearm?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.armed = true }
        rearm = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Tuning.gestureRearmDelay, execute: work)
    }

    private func reset() {
        accumulatedX = 0
        accumulatedY = 0
    }
}
