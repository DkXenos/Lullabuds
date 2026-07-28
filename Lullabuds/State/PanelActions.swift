//
//  PanelActions.swift
//  Lullabud
//
//  What the views are allowed to do, handed in rather than reached for.
//
//  Keeping this a struct of closures means the view layer never holds the
//  coordinator, never holds an IOBluetoothDevice, and can be looked at in a
//  preview without a Bluetooth stack underneath it.
//

import Foundation

struct PanelActions {
    var connect: (String) -> Void = { _ in }
    var toggleMicMute: () -> Void = {}
    var setVolume: (Double) -> Void = { _ in }
    var press: (MediaKey) -> Void = { _ in }
    var setNoiseMode: (NoiseMode) -> Void = { _ in }
    var setANCStrength: (Int) -> Void = { _ in }
    var setShowsSpeakers: (Bool) -> Void = { _ in }

    /// Which device row the cursor is over. Scroll events are intercepted at
    /// the window level, so this is how a swipe finds its row.
    var setHoveredDevice: (String?) -> Void = { _ in }
}
