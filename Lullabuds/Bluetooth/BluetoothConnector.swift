//
//  BluetoothConnector.swift
//  Lullabud
//
//  `openConnection()` is synchronous and it blocks — for many seconds if the
//  buds are in their case or out of range, because the stack keeps paging a
//  device that is not listening. On the main thread that is a frozen cursor
//  across the entire machine, so it never runs there.
//
//  This works even while the buds are actively connected to a phone: they keep
//  page scan enabled, so the Mac can page them and take them. Stealing them
//  from the phone is the entire point of the app. It is not a problem to be
//  warned about, worked around, or solved with multipoint.
//

import Foundation
import IOBluetooth

enum ConnectOutcome {
    case connected
    case failed
    case timedOut
}

@MainActor
final class BluetoothConnector {

    /// Serial: two overlapping page attempts to different devices confuse the
    /// baseband and neither completes.
    private let queue = DispatchQueue(label: "com.jasontio.Lullabud.connect", qos: .userInitiated)

    /// Address currently being paged, if any. A second swipe at the same device
    /// while it is already connecting is a no-op rather than a second attempt.
    private(set) var inFlight: String?

    func connect(to device: IOBluetoothDevice) async -> ConnectOutcome {
        let address = device.addressString ?? ""
        guard inFlight == nil else { return .failed }
        inFlight = address
        defer { inFlight = nil }

        let outcome = await withTaskGroup(of: ConnectOutcome.self, returning: ConnectOutcome.self) { group in
            group.addTask { [queue] in
                await withCheckedContinuation { continuation in
                    queue.async {
                        let result = device.openConnection()
                        continuation.resume(returning: result == kIOReturnSuccess ? .connected : .failed)
                    }
                }
            }

            group.addTask {
                try? await Task.sleep(for: .seconds(Tuning.connectTimeout))
                return .timedOut
            }

            // Whichever answers first wins; the loser is abandoned.
            let first = await group.next() ?? .failed
            group.cancelAll()
            return first
        }

        // The page attempt cannot actually be cancelled — IOBluetooth offers no
        // way to interrupt a blocking openConnection. It is left to finish on
        // its own queue and its result ignored. The UI has already moved on,
        // which is the part that matters.
        return outcome
    }
}
