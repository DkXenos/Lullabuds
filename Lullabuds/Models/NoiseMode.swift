//
//  NoiseMode.swift
//  Lullabud
//

import Foundation

enum NoiseMode: String, Codable, CaseIterable, Identifiable {
    case off
    case noiseCancelling
    case transparency

    var id: String { rawValue }

    var label: String {
        switch self {
        case .off: "Off"
        case .noiseCancelling: "Hush"
        case .transparency: "Listen"
        }
    }

    /// Bar heights for the three-pip indicator in the peek row.
    /// Straight off the mockup: 7 / 15 / 10 at full ANC.
    var pips: [CGFloat] {
        switch self {
        case .off: [4, 4, 4]
        case .noiseCancelling: [7, 15, 10]
        case .transparency: [11, 6, 13]
        }
    }
}
