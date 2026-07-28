//
//  AppDelegate.swift
//  Lullabud
//

import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {

    private let model = PanelModel()
    private var coordinator: DeviceCoordinator?
    private var controller: PanelController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Belt and braces with LSUIElement: no Dock icon, no app menu, and the
        // app never becomes frontmost.
        NSApp.setActivationPolicy(.accessory)

        let coordinator = DeviceCoordinator(model: model)
        self.coordinator = coordinator

        controller = PanelController(
            model: model,
            actions: PanelActions(
                connect: { [weak coordinator] in coordinator?.connect(to: $0) },
                toggleMicMute: { [weak coordinator] in coordinator?.toggleMicMute() },
                setVolume: { [weak coordinator] in coordinator?.setVolume($0) },
                press: { [weak coordinator] in coordinator?.press($0) },
                setNoiseMode: { [weak coordinator] in coordinator?.setNoiseMode($0) },
                setANCStrength: { [weak coordinator] in coordinator?.setANCStrength($0) },
                setShowsSpeakers: { [weak coordinator] in coordinator?.setShowsSpeakers($0) },
                setHoveredDevice: { [weak model] in model?.hoveredDevice = $0 }
            )
        )
    }

    func applicationWillTerminate(_ notification: Notification) {
        // Registrations outlive the objects that own them; tear them down here
        // rather than leaning on deinit, which cannot hop to the main actor.
        coordinator?.stop()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }
}
