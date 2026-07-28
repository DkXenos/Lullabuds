//
//  BluetoothMonitor.swift
//  Lullabud
//
//  The paired-device list and its live connection state.
//
//  Two rules run through this whole file:
//
//  1. Never poll. Every state change arrives on an IOBluetooth notification.
//  2. Never inquire. `IOBluetoothDeviceInquiry` appears nowhere in this app —
//     earbuds that are connected to a phone are non-discoverable, so inquiry
//     would never find the one device the user actually cares about. Presence
//     detection is impossible on this platform and is out of scope.
//

import Foundation
import IOBluetooth

@MainActor
protocol BluetoothMonitorDelegate: AnyObject {
    func bluetoothDidUpdateDevices(_ devices: [AudioDevice])
}

@MainActor
final class BluetoothMonitor: NSObject {

    weak var delegate: (any BluetoothMonitorDelegate)?

    /// Live IOBluetooth objects, keyed by address. The `AudioDevice` structs
    /// handed to the UI are snapshots; this is where the real handles live.
    private(set) var handles: [String: IOBluetoothDevice] = [:]

    private var connectNotification: IOBluetoothUserNotification?
    private var disconnectNotifications: [String: IOBluetoothUserNotification] = [:]

    /// Last-connected timestamps, restored from disk so ordering survives a
    /// relaunch. Bluetooth itself does not remember this.
    private var lastConnected: [String: Date] = [:]

    // MARK: - Lifecycle

    /// Registration is deliberately not done inline.
    ///
    /// `registerForConnectNotifications` brings up IOBluetooth's CoreBluetooth
    /// coordinator behind a `dispatch_once`, and that wait does not complete
    /// while the main thread is parked inside `applicationDidFinishLaunching`
    /// — the app hangs on launch with the runloop not yet turning. Waking the
    /// coordinator on a background queue first lets the once-token settle
    /// while the main thread stays free; by the time we register, there is
    /// nothing left to wait for.
    ///
    /// This is a single hop, not a poll. It happens once, at launch.
    func start(lastConnected: [String: Date]) {
        self.lastConnected = lastConnected

        DispatchQueue.global(qos: .userInitiated).async {
            // Touching the paired list is enough to force the coordinator up.
            _ = IOBluetoothDevice.pairedDevices()

            Task { @MainActor [weak self] in
                guard let self else { return }
                // Notifications are delivered on the runloop of the thread that
                // registers, so this has to happen back on the main thread.
                self.connectNotification = IOBluetoothDevice.register(
                    forConnectNotifications: self,
                    selector: #selector(BluetoothMonitor.deviceConnected(_:device:))
                )
                self.refresh()
            }
        }
    }

    func stop() {
        connectNotification?.unregister()
        connectNotification = nil
        disconnectNotifications.values.forEach { $0.unregister() }
        disconnectNotifications.removeAll()
    }

    deinit {
        // Notifications hold this object; tearing them down here would need
        // main-actor hops from a nonisolated context. `stop()` is called from
        // the app delegate instead.
    }

    // MARK: - The list

    /// Reads `pairedDevices()` and filters by Class of Device. Called on launch
    /// and whenever a connect or disconnect tells us something moved.
    func refresh() {
        let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] ?? []

        var snapshots: [AudioDevice] = []
        var live: [String: IOBluetoothDevice] = [:]

        for device in paired {
            guard let kind = DeviceIdentity.kind(of: device),
                  let address = device.addressString else { continue }

            // `pairedDevices()` really does hand back the same device twice —
            // observed on Galaxy Buds2 Pro and on a generic set of buds, both
            // of which publish more than one record. The address is the
            // identity, so the second sighting is dropped.
            guard live[address] == nil else { continue }
            live[address] = device
            let connected = device.isConnected()

            if connected {
                lastConnected[address] = Date()
                registerDisconnect(for: device, address: address)
            }

            snapshots.append(
                AudioDevice(
                    address: address,
                    name: DeviceIdentity.displayName(of: device),
                    kind: kind,
                    connection: connected ? .connected : .disconnected,
                    battery: connected ? BatteryProbe.read(device) : BatteryReport(),
                    capabilities: DriverRegistry.capabilities(for: device),
                    lastConnected: lastConnected[address]
                )
            )
        }

        handles = live

        // Most-recently-connected first; anything never connected sorts to the
        // bottom in a stable, alphabetical order rather than at random.
        snapshots.sort { lhs, rhs in
            switch (lhs.lastConnected, rhs.lastConnected) {
            case let (l?, r?): return l > r
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
        }

        delegate?.bluetoothDidUpdateDevices(snapshots)
    }

    func handle(for address: String) -> IOBluetoothDevice? {
        handles[address]
    }

    func timestamps() -> [String: Date] { lastConnected }

    // MARK: - Notifications

    /// Class-wide: fires for any device connecting, including ones connected by
    /// the system rather than by us.
    @objc fileprivate func deviceConnected(
        _ notification: IOBluetoothUserNotification,
        device: IOBluetoothDevice
    ) {
        guard DeviceIdentity.kind(of: device) != nil else { return }
        if let address = device.addressString {
            lastConnected[address] = Date()
            registerDisconnect(for: device, address: address)
        }
        refresh()
    }

    @objc private func deviceDisconnected(
        _ notification: IOBluetoothUserNotification,
        device: IOBluetoothDevice
    ) {
        if let address = device.addressString {
            // Disconnect notifications are one-shot; the registration is spent.
            disconnectNotifications.removeValue(forKey: address)
        }
        refresh()
    }

    /// Per-device, and re-registered on every connect because IOBluetooth
    /// consumes the registration when it fires.
    private func registerDisconnect(for device: IOBluetoothDevice, address: String) {
        guard disconnectNotifications[address] == nil else { return }
        disconnectNotifications[address] = device.register(
            forDisconnectNotification: self,
            selector: #selector(deviceDisconnected(_:device:))
        )
    }
}
