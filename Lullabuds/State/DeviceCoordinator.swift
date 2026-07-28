//
//  DeviceCoordinator.swift
//  Lullabud
//
//  Holds the Bluetooth monitor, the connector, the audio controller and the
//  per-device drivers, and keeps `PanelModel` describing what is actually true.
//
//  Every path in here starts at a callback. Nothing in this file runs on a
//  schedule.
//

import AppKit
import Foundation
import IOBluetooth

@MainActor
final class DeviceCoordinator {

    private let model: PanelModel
    private let store = DeviceStore()
    private let monitor = BluetoothMonitor()
    private let connector = BluetoothConnector()
    private let audio = AudioController()

    /// One driver per connected device, built by the registry.
    private var drivers: [String: any BudsDriver] = [:]

    private var failureReset: DispatchWorkItem?

    init(model: PanelModel) {
        self.model = model

        model.showsSpeakers = store.state.showsSpeakers
        monitor.delegate = self

        audio.onChange = { [weak self] in self?.syncAudio() }

        monitor.start(lastConnected: store.timestamps)
        syncAudio()
    }

    func stop() {
        monitor.stop()
        audio.stop()
        drivers.values.forEach { $0.disconnect() }
        drivers.removeAll()
    }

    // MARK: - Connecting

    /// Swipe right on the peek row: take the most-recently-connected device.
    func connectFocused() {
        guard let address = model.focused?.address else { return }
        connect(to: address)
    }

    func connect(to address: String) {
        guard let device = monitor.handle(for: address) else { return }
        guard model.focused?.connection != .connected || model.focused?.address != address else { return }

        failureReset?.cancel()
        model.setConnection(.connecting, for: address)
        model.swapWithinPeek(to: .connecting)

        Task { [weak self] in
            guard let self else { return }
            let outcome = await self.connector.connect(to: device)

            switch outcome {
            case .connected:
                self.model.setConnection(.connected, for: address)
                self.model.swapWithinPeek(to: .peek)
                self.openDriver(for: device, address: address)
                self.monitor.refresh()

            case .failed, .timedOut:
                self.model.setConnection(.failed, for: address)
                self.model.swapWithinPeek(to: .failed)
                self.scheduleFailureReset(for: address)
            }
        }
    }

    /// The shrug is shown for a beat and then forgotten. No dialog, no
    /// notification, no log the user has to go and dismiss.
    private func scheduleFailureReset(for address: String) {
        failureReset?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.model.setConnection(.disconnected, for: address)
            if self.model.state == .failed {
                self.model.swapWithinPeek(to: .peek)
            }
        }
        failureReset = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Tuning.failureDwell, execute: work)
    }

    // MARK: - Drivers

    private func openDriver(for device: IOBluetoothDevice, address: String) {
        guard drivers[address] == nil else { return }
        var driver = DriverRegistry.makeDriver(for: device)
        driver.onUpdate = { [weak self] in self?.syncDriver(address) }
        drivers[address] = driver

        Task { [weak self] in
            // A side channel that refuses to open is not an error the user
            // needs to see: the device simply keeps the generic capability set
            // and the extra controls never appear.
            try? await driver.connect()
            self?.syncDriver(address)
        }
    }

    private func syncDriver(_ address: String) {
        guard let driver = drivers[address] else { return }
        model.setCapabilities(effectiveCapabilities(of: driver), for: address)

        if let samsung = driver as? SamsungDriver {
            model.setBattery(samsung.battery, for: address)
            model.setNoiseMode(samsung.noiseMode, for: address)
        }
    }

    /// What a driver claims, intersected with what this Mac can currently do.
    /// A driver declaring `.micMute` means "the concept applies"; whether the
    /// current input device actually has a mute property is a separate
    /// question, and if the answer is no the toggle must not be drawn.
    private func effectiveCapabilities(of driver: any BudsDriver) -> Set<Capability> {
        var caps = driver.capabilities
        if !audio.supportsMicMute { caps.remove(.micMute) }
        if audio.outputVolume == nil { caps.remove(.systemVolume) }
        return caps
    }

    // MARK: - Controls

    func toggleMicMute() {
        audio.setMicMuted(!audio.isMicMuted)
        syncAudio()
    }

    func setVolume(_ volume: Double) {
        audio.setOutputVolume(Float(volume))
        model.outputVolume = volume
    }

    func press(_ key: MediaKey) {
        MediaKeys.press(key)
    }

    func setNoiseMode(_ mode: NoiseMode) {
        guard let address = model.focused?.address, let driver = drivers[address] else { return }
        model.setNoiseMode(mode, for: address)     // optimistic: the buds confirm on their own channel
        Task { try? await driver.setNoiseMode(mode) }
    }

    func setANCStrength(_ level: Int) {
        guard let address = model.focused?.address, let driver = drivers[address] else { return }
        model.ancStrength = level
        Task { try? await driver.setANCStrength(level) }
    }

    func setShowsSpeakers(_ shows: Bool) {
        model.showsSpeakers = shows
        store.setShowsSpeakers(shows)
    }

    private func syncAudio() {
        model.isMicMuted = audio.isMicMuted
        model.outputVolume = Double(audio.outputVolume ?? 0)
        if let address = model.focused?.address, let driver = drivers[address] {
            model.setCapabilities(effectiveCapabilities(of: driver), for: address)
        }
    }
}

// MARK: - Bluetooth

extension DeviceCoordinator: BluetoothMonitorDelegate {

    func bluetoothDidUpdateDevices(_ devices: [AudioDevice]) {
        model.apply(devices: devices, hidden: store.state.hidden)
        store.remember(devices)

        // A device that dropped off takes its side channel with it.
        for (address, driver) in drivers where !devices.contains(where: {
            $0.address == address && $0.connection == .connected
        }) {
            driver.disconnect()
            drivers.removeValue(forKey: address)
        }

        // Anything connected without us — the system reconnected it, or the
        // user did it from the Bluetooth menu — still deserves its driver.
        for device in devices where device.connection == .connected {
            if let handle = monitor.handle(for: device.address) {
                openDriver(for: handle, address: device.address)
            }
        }
    }
}
