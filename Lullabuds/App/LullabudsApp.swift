//
//  LullabudsApp.swift
//  Lullabud — lullaby + bud
//
//  A control panel for Bluetooth audio that lives hidden in the top-left
//  corner. No Dock icon, no menu bar item, no windows of its own.
//

import SwiftUI

@main
struct LullabudsApp: App {

    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // An agent app has no scenes to show. `Settings` is the quietest
        // possible placeholder: it creates nothing until something asks for it,
        // and nothing ever asks.
        Settings { EmptyView() }
    }
}
