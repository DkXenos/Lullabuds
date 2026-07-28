//
//  DeviceStore.swift
//  Lullabud
//
//  One small JSON file in Application Support. Known devices, hidden devices,
//  and the speakers toggle — nothing else persists. Every other tunable lives
//  as a named constant in code.
//

import Foundation

struct StoredDevice: Codable {
    var address: String
    var name: String
    var lastConnected: Date?
    var capabilities: Set<Capability>
}

struct StoredState: Codable {
    var devices: [StoredDevice] = []
    var hidden: Set<String> = []
    var showsSpeakers = false
}

@MainActor
final class DeviceStore {

    private(set) var state = StoredState()

    private let url: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        return base
            .appendingPathComponent("Lullabud", isDirectory: true)
            .appendingPathComponent("known-devices.json")
    }()

    init() { load() }

    // MARK: - Reading

    func load() {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(StoredState.self, from: data) else { return }
        state = decoded
    }

    var timestamps: [String: Date] {
        state.devices.reduce(into: [:]) { result, device in
            result[device.address] = device.lastConnected
        }
    }

    func isHidden(_ address: String) -> Bool {
        state.hidden.contains(address)
    }

    // MARK: - Writing

    func remember(_ devices: [AudioDevice]) {
        state.devices = devices.map {
            StoredDevice(
                address: $0.address,
                name: $0.name,
                lastConnected: $0.lastConnected,
                capabilities: $0.capabilities
            )
        }
        save()
    }

    func setShowsSpeakers(_ shows: Bool) {
        state.showsSpeakers = shows
        save()
    }

    func setHidden(_ hidden: Bool, for address: String) {
        if hidden {
            state.hidden.insert(address)
        } else {
            state.hidden.remove(address)
        }
        save()
    }

    private func save() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(state) else { return }
        do {
            try FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
        } catch {
            FileHandle.standardError.write(Data("Lullabud: could not make the support folder: \(error)\n".utf8))
            return
        }
        // A failed write costs the ordering of a list on next launch. It is not
        // worth an alert — this app has none — but it is worth saying so where
        // a developer will see it.
        do {
            try data.write(to: url, options: .atomic)
        } catch {
            FileHandle.standardError.write(Data("Lullabud: could not save known devices: \(error)\n".utf8))
        }
    }
}
