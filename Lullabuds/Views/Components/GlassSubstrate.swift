//
//  GlassSubstrate.swift
//  Lullabud
//
//  The frosted pane. Heavy blur so the tab carries its own substrate over any
//  wallpaper, a tint to keep contrast honest, and a thin specular rim in the
//  Tahoe idiom.
//
//  This is `backdrop-filter: blur(5px) saturate(195%)` from the mockup, done
//  the way AppKit actually does it.
//

import AppKit
import SwiftUI

struct BackdropBlur: NSViewRepresentable {

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow          // the most substrate-carrying material
        view.blendingMode = .behindWindow   // samples the wallpaper, not our own view
        view.state = .active                // never fades when the app is inactive
        view.isEmphasized = false
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// A tab-shaped piece of glass, sitting in a dark recess along its right and
/// bottom edges.
///
/// Two corners, two different jobs: the top-left belongs to the display and is
/// handed in from `ScreenGeometry`; the bottom-right belongs to the tab.
struct GlassTab<Content: View>: View {

    var bezelRadius: CGFloat
    var radius: CGFloat
    var rim: CGFloat
    @ViewBuilder var content: Content

    @Environment(\.colorScheme) private var scheme
    @Environment(\.tabStretch) private var stretch

    private var innerRadius: CGFloat { max(radius - rim, 2) }

    private var outerShape: CornerTabShape {
        CornerTabShape(topLeading: bezelRadius, bottomTrailing: radius, stretch: stretch)
    }

    /// The glass is inset from the right and bottom only, so at the top-left it
    /// is still flush with the screen and keeps the full bezel curve. It bows a
    /// touch harder than the recess it sits in, so the dark rim reads as being
    /// squeezed thin at the peak of the stretch.
    private var innerShape: CornerTabShape {
        CornerTabShape(topLeading: bezelRadius, bottomTrailing: innerRadius, stretch: stretch * 1.15)
    }

    var body: some View {
        let shadow = Theme.Shadow.drop(scheme)

        ZStack(alignment: .topLeading) {
            // The recess. Reads as a gap between the tab and the desktop, and
            // gives the glass a hard edge to end on over any wallpaper. It only
            // shows along the right and bottom, where the glass is inset.
            outerShape
                .fill(Theme.Palette.rim)
                .shadow(color: shadow.color, radius: shadow.radius, y: shadow.y)

            ZStack {
                BackdropBlur()
                Theme.Palette.glass(scheme)
                content
            }
            // Stroked at double width and then clipped, so only the inner half
            // survives — a hairline that sits inside the glass, never outside.
            // Traced on the right and bottom edges alone: a highlight along the
            // top or left would draw a seam exactly where the tab is supposed to
            // become the bezel.
            .overlay {
                TabInnerEdge(bottomTrailing: innerRadius, stretch: stretch * 1.15)
                    .stroke(
                        Theme.Palette.specular(scheme),
                        style: StrokeStyle(
                            lineWidth: Theme.Metric.specularWidth * 2,
                            lineCap: .butt,
                            lineJoin: .round
                        )
                    )
            }
            .clipShape(innerShape)
            .padding(.trailing, rim)
            .padding(.bottom, rim)
        }
    }
}
