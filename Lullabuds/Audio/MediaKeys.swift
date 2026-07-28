//
//  MediaKeys.swift
//  Lullabud
//
//  Transport control by synthesising the same system-defined events the media
//  keys on the keyboard post. Every media app already listens for these, so it
//  works everywhere without knowing what is playing.
//
//  And it is blind in the other direction: Lullabud sends commands and gets
//  nothing back. Now-playing metadata is deliberately out of scope — macOS 15.4
//  added entitlement checks to `mediaremoted`, and unentitled apps are simply
//  refused. The transport buttons show no title, no artist, no artwork, because
//  there is no honest way to get them.
//

import AppKit

enum MediaKey {
    case playPause
    case next
    case previous

    /// From IOKit's `ev_keymap.h`. Not exposed to Swift, so they live here.
    var code: Int32 {
        switch self {
        case .playPause: 16   // NX_KEYTYPE_PLAY
        case .next: 17        // NX_KEYTYPE_NEXT
        case .previous: 18    // NX_KEYTYPE_PREVIOUS
        }
    }
}

enum MediaKeys {

    /// Media keys are only honoured as a matched down/up pair — a press alone
    /// leaves the key stuck as far as the receiving app is concerned.
    static func press(_ key: MediaKey) {
        post(key, down: true)
        post(key, down: false)
    }

    private static func post(_ key: MediaKey, down: Bool) {
        let data1 = Int((key.code << 16) | ((down ? 0x0A : 0x0B) << 8))

        guard let event = NSEvent.otherEvent(
            with: .systemDefined,
            location: .zero,
            modifierFlags: down ? NSEvent.ModifierFlags(rawValue: 0xA00) : NSEvent.ModifierFlags(rawValue: 0xB00),
            timestamp: 0,
            windowNumber: 0,
            context: nil,
            subtype: 8,          // NX_SUBTYPE_AUX_CONTROL_BUTTONS
            data1: data1,
            data2: -1
        ) else { return }

        event.cgEvent?.post(tap: .cghidEventTap)
    }
}
