//
//  PanelRootView.swift
//  Lullabud
//
//  Everything the panel window draws.
//
//  The window is slightly larger than the tab — see `PanelState.footprint` —
//  so the gel has room to overshoot. The tab is pinned to the window's
//  top-left; the slack below and to the right stays transparent.
//

import SwiftUI

struct PanelRootView: View {

    @Bindable var model: PanelModel
    var actions: PanelActions

    var body: some View {
        Group {
            switch model.state {
            case .dormant:
                // Nothing. The window itself is ordered out; this case only
                // exists for the instant between the state change and that.
                Color.clear
            case .peek, .connecting, .failed:
                PeekView(model: model)
            case .expanded:
                ExpandedView(model: model, actions: actions)
            }
        }
        .frame(
            width: model.state.tabSize.width,
            height: model.state.tabSize.height,
            alignment: .topLeading
        )
        .tabEntrance(token: model.wakeToken)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
