//
//  CornerTabShape.swift
//  Lullabud
//
//  The tab's silhouette.
//
//  Its top-left corner is NOT square: it traces the physical corner radius of
//  the display, so the glass sits inside the bezel curve rather than running
//  past it. That single curve is what makes the tab read as part of the
//  machine instead of a rectangle parked near the corner.
//
//  Only two corners are ever rounded — top-left to the bezel, bottom-right to
//  itself. The top and left edges run dead straight into the screen edges.
//
//  The `stretch` parameter deforms the two free edges. Doing the warp in the
//  silhouette rather than in a pixel shader matters: the frosted backdrop is
//  clipped by this shape, so the frost deforms with it. A shader could not
//  touch the frost at all — it is composited by the window server, not drawn by
//  us.
//

import SwiftUI

struct CornerTabShape: Shape {

    /// Matches the display's own corner radius.
    var topLeading: CGFloat
    /// The tab's own soft corner, reaching into the desktop.
    var bottomTrailing: CGFloat
    /// How far the free edges bulge outward, in points. Negative sucks them in.
    var stretch: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(bottomTrailing, stretch) }
        set {
            bottomTrailing = newValue.first
            stretch = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let limit = min(rect.width, rect.height)
        let tl = max(min(topLeading, limit), 0)
        let br = max(min(bottomTrailing, limit), 0)

        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + tl))
        // The bezel curve. A quarter-arc, because that is what the display is.
        path.addArc(
            center: CGPoint(x: rect.minX + tl, y: rect.minY + tl),
            radius: tl,
            startAngle: .degrees(180),
            endAngle: .degrees(270),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        TabEdges.trace(&path, in: rect, bottomTrailing: br, stretch: stretch)
        path.closeSubpath()
        return path
    }
}

/// An open path tracing only the right and bottom edges of the tab.
///
/// The specular line belongs here and nowhere else: a highlight along the top
/// or left would draw a seam exactly where the tab is meant to disappear into
/// the bezel.
struct TabInnerEdge: Shape {

    var bottomTrailing: CGFloat
    var stretch: CGFloat = 0

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(bottomTrailing, stretch) }
        set {
            bottomTrailing = newValue.first
            stretch = newValue.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let br = max(min(bottomTrailing, min(rect.width, rect.height)), 0)
        var path = Path()
        path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
        TabEdges.trace(&path, in: rect, bottomTrailing: br, stretch: stretch)
        return path
    }
}

// MARK: - The two free edges

private enum TabEdges {

    /// Traces the right edge downward, around the bottom-right corner, and back
    /// along the bottom edge to the screen's left edge. Assumes the path is
    /// already at the top-right point.
    ///
    /// Under stretch, each edge bows outward — most in the middle, tapering to
    /// nothing where it meets the bezel. That taper is the whole trick: the two
    /// edges welded to the screen never move, so the tab deforms like something
    /// anchored to the machine rather than a floating blob.
    static func trace(_ path: inout Path, in rect: CGRect, bottomTrailing br: CGFloat, stretch: CGFloat) {
        // The corner is the far end of both edges, so it takes the bulge twice
        // over; softening it there keeps the corner from ballooning.
        let side = stretch * 0.62
        let cornerX = rect.maxX + side * 0.5
        let cornerY = rect.maxY + side * 0.5

        // Right edge, bowing to the right.
        path.addQuadCurve(
            to: CGPoint(x: cornerX, y: rect.maxY - br),
            control: CGPoint(x: rect.maxX + stretch, y: rect.midY)
        )
        // The tab's own corner.
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX - br, y: cornerY),
            control: CGPoint(x: cornerX, y: cornerY)
        )
        // Bottom edge, bowing downward, back to the bezel where it flattens.
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY),
            control: CGPoint(x: rect.midX, y: rect.maxY + stretch)
        )
    }
}
