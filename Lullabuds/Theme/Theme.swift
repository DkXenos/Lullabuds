//
//  Theme.swift
//  Lullabud
//
//  Every visual constant lives here, lifted from Lullabud.dc.html.
//  Nothing in the views hardcodes a colour, a radius, or a duration.
//

import SwiftUI

enum Theme {

    // MARK: - Geometry
    //
    // The tab is flush against the top and left screen edges: its top-left
    // corner traces the display's own bezel radius so it disappears into the
    // machine, and only the bottom-right corner is its own. The right and
    // bottom edges sit in a dark recess (the `rim`), so the tab reads as an
    // inlay in the screen rather than a sticker on it.

    enum Metric {
        /// DORMANT — nothing at all. The panel is ordered out; only the
        /// invisible corner catch zone remains.
        static let dormantSize = CGSize(width: 1, height: 1)
        /// PEEK — name · battery · noise mode.
        static let peekSize = CGSize(width: 260, height: 64)
        /// EXPANDED — icon rail plus one section panel.
        static let expandedSize = CGSize(width: 340, height: 480)

        /// Dark recess along the right and bottom edges.
        static let rim: CGFloat = 9

        /// Bottom-right corner. The top-left corner is not a constant — it
        /// comes from the display, see `ScreenGeometry`.
        static let peekRadius: CGFloat = 18
        static let expandedRadius: CGFloat = 20

        /// Inner content inset of the peek row: `padding:0 12px 0 13px`.
        static let peekLeading: CGFloat = 13
        static let peekTrailing: CGFloat = 12
        /// `gap:9px`
        static let rowGap: CGFloat = 9

        static let statusDot: CGFloat = 9
        static let specularWidth: CGFloat = 1.5

        /// Transparent slack the window keeps below and to the right of the
        /// tab, so the gel can overshoot past its resting edges without being
        /// clipped by the window frame. Transparent pixels pass clicks through,
        /// so this costs the desktop nothing.
        static let gelHeadroom: CGFloat = 20
    }

    // MARK: - Palette
    //
    // Black, in every appearance, on every wallpaper.
    //
    // The mockup carried a light and a dark variant that each tinted toward the
    // desktop behind them. Both are gone. The tab is the same object the
    // Dynamic Island is: an unlit void cut into the machine, which reads as
    // hardware precisely because it never adapts to what is behind it. A tab
    // that turns pale over a pale wallpaper is a window; a tab that stays black
    // is part of the display.
    //
    // Nothing here takes a `ColorScheme`, and no view should ask for one.

    enum Palette {
        /// The recess around the free edges. Blacker than the glass, so the tab
        /// still reads as inlaid rather than painted on.
        static let rim = Color.black

        /// The tab body. Not fully opaque: a trace of the wallpaper's luminance
        /// comes through the frost, which is what keeps it looking like a
        /// physical smoked pane instead of a filled rectangle.
        static let glass = Color.black.opacity(0.80)

        /// Ink. `#f5f5f7`
        static let ink = Color(red: 0.961, green: 0.961, blue: 0.969)

        /// The one calm accent. `#0a84ff`
        static let accent = Color(red: 0.039, green: 0.518, blue: 1.0)
        /// Connected. `#30d158`
        static let live = Color(red: 0.188, green: 0.820, blue: 0.345)
        /// Not reporting / asleep.
        static let dim = Color(white: 0.42)

        /// Fills, on black. Everything raised off the substrate is white at a
        /// low alpha — never a grey, which would flatten against the glass the
        /// moment a bright wallpaper lifted it.
        static let fillLow = Color.white.opacity(0.05)
        static let fillMid = Color.white.opacity(0.09)
        static let fillHigh = Color.white.opacity(0.14)
        /// Hairlines and dividers.
        static let hairline = Color.white.opacity(0.08)

        static let inkSecondary = Color.white.opacity(0.52)
        static let inkTertiary = Color.white.opacity(0.32)

        /// Specular rim. It runs along the right and bottom edges only — the
        /// two edges that face the desktop. The top and left edges get nothing,
        /// because a highlight there would draw a seam exactly where the tab is
        /// meant to vanish into the bezel.
        ///
        /// On black this is the only thing separating the tab from its own
        /// recess, so it is brighter than the mockup's dark variant: one clean
        /// lit edge, the way an anodised bevel catches a room.
        static let specular = LinearGradient(
            colors: [.white.opacity(0.34), .white.opacity(0.10)],
            startPoint: .topTrailing,
            endPoint: .bottomLeading
        )
    }

    // MARK: - Type
    //
    // Scale straight off the mockup. SF, tight tracking on the name, tabular
    // figures anywhere a number changes in place.

    enum Font {
        static let deviceName = SwiftUI.Font.system(size: 13.5, weight: .semibold)
        static let battery = SwiftUI.Font.system(size: 15, weight: .semibold).monospacedDigit()
        /// Section headings. Small, wide-tracked, quiet — they organise the
        /// panel without competing with anything in it.
        static let sectionLabel = SwiftUI.Font.system(size: 10, weight: .semibold)
        static let hint = SwiftUI.Font.system(size: 11.5, weight: .medium)

        /// Expanded header.
        static let title = SwiftUI.Font.system(size: 17, weight: .semibold)
        static let subtitle = SwiftUI.Font.system(size: 11.5, weight: .medium)
        /// Row-level type.
        static let rowName = SwiftUI.Font.system(size: 13, weight: .medium)
        static let rowMeta = SwiftUI.Font.system(size: 11, weight: .medium)
        /// Anything that changes in place gets tabular figures, so the layout
        /// never twitches as a number counts.
        static let readout = SwiftUI.Font.system(size: 12.5, weight: .semibold).monospacedDigit()

        static let nameTracking: CGFloat = -0.135   // -.01em at 13.5pt
        static let titleTracking: CGFloat = -0.34   // -.02em at 17pt
        static let labelTracking: CGFloat = 0.9     //  .09em at 10pt
    }

    // MARK: - Motion

    enum Motion {

        // MARK: Entrance
        //
        // The tab does not fade in, it is *pulled* out of the bezel: squashed
        // flat against the top-left corner, then stretched down and inward into
        // place. Two springs, deliberately mismatched — the silhouette settles
        // slower than the body, so the free edges lag behind and wobble like
        // gel before they come to rest.

        /// Body: scale from flat to full. Bouncy enough to read as elastic.
        static let dropIn = Animation.spring(response: 0.38, dampingFraction: 0.66)
        /// Silhouette: the lagging edge. Looser, so it is still moving after
        /// the body has arrived.
        static let gelSettle = Animation.spring(response: 0.52, dampingFraction: 0.42)
        /// How far the free edges bulge past their resting position, in points.
        static let entranceStretch: CGFloat = 22
        /// How flat the tab starts against the corner.
        static let entranceScale: CGFloat = 0.12

        /// Unfurl and retract. Storybook, not springy-cartoonish.
        static let unfurl = Animation.spring(response: 0.34, dampingFraction: 0.86)
        static let retract = Animation.easeInOut(duration: 0.22)
        /// Content swaps inside a footprint that isn't changing size.
        static let contentSwap = Animation.easeInOut(duration: 0.18)

        /// Matching durations for the AppKit window animations, which cannot
        /// take a SwiftUI `Animation`.
        static let unfurlDuration: TimeInterval = 0.30
        static let retractDuration: TimeInterval = 0.22
        /// Coming up from nothing. Short enough to read as instant, long enough
        /// that the glass does not pop.
        static let wakeDuration: TimeInterval = 0.14
    }

    // MARK: - Shadow

    enum Shadow {
        /// `0 8px 22px rgba(0,0,0,.4)`. One shadow, cast down and to the right,
        /// away from the two edges welded to the bezel.
        static let dropColor = Color.black.opacity(0.55)
        static let dropRadius: CGFloat = 14
        static let dropY: CGFloat = 8
    }

    // MARK: - Warp
    //
    // The reality warp: when the tab arrives, the desktop around it is pulled
    // toward the corner. Same language as holding Camera Control on an iPhone —
    // the thing you summoned stays perfectly sharp and everything around it
    // stops being solid for a moment.
    //
    // See `WarpField` for what is real here and what is drawn. Short version:
    // the blur and the darkening are genuinely applied to the desktop by the
    // window server; the ripple, the chromatic fringe and the glitch slicing
    // are rendered on top, because displacing real desktop pixels would mean
    // capturing the screen and this app does not ask for that.

    enum Warp {
        /// How far past the tab the disturbance reaches, in points. The field
        /// only ever extends right and down — the other two sides are off the
        /// edge of the display.
        static let bleed: CGFloat = 190

        /// The burst, on arrival. Runs once and stops; nothing here loops, so
        /// an open panel is not a permanent animation.
        static let burst: TimeInterval = 0.85
        /// A shorter one when the tab changes size under the cursor.
        static let morphBurst: TimeInterval = 0.55

        /// Peak displacement of the rendered ripple, in points.
        static let amplitude: Float = 26
        /// How far the ripple has travelled outward by the end of the burst,
        /// as a fraction of `bleed`.
        static let travel: Float = 1.15
        /// Peak darkening of the desktop immediately around the tab.
        static let shade: CGFloat = 0.46
        /// What is left once the burst has settled: enough that the tab is not
        /// sitting on raw wallpaper, little enough to read as a shadow.
        static let restingShade: CGFloat = 0.12
        /// Frames per second while a burst is running.
        static let frameRate: Double = 60
    }
}
