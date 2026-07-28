//
//  ScreenGeometry.swift
//  Lullabud
//
//  The tab has to know the shape of the machine it is sitting in.
//

import AppKit

enum ScreenGeometry {

    /// The physical corner radius of the display, in points.
    ///
    /// macOS does not tell anyone this. `NSScreen` carries no accessor for it
    /// on macOS 26 — the only private corner-radius calls in AppKit and
    /// SkyLight describe *windows*, and the display override plists don't hold
    /// it either. The corner mask lives below the framebuffer, so it cannot be
    /// measured from a screenshot.
    ///
    /// So it is a hand-set constant, `Tuning.bezelRadius`. The runtime probe
    /// below costs nothing and means the app picks the real number up for free
    /// on the day Apple exposes one.
    static func cornerRadius(of screen: NSScreen) -> CGFloat {
        for key in ["_cornerRadius", "displayCornerRadius", "cornerRadius"] {
            guard screen.responds(to: NSSelectorFromString(key)) else { continue }
            if let value = screen.value(forKey: key) as? NSNumber, value.doubleValue > 0 {
                return CGFloat(value.doubleValue)
            }
        }
        return Tuning.bezelRadius
    }
}
