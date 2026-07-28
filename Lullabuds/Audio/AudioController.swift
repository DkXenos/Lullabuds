//
//  AudioController.swift
//  Lullabud
//
//  Mic mute and output volume, straight at the CoreAudio HAL.
//
//  Mic mute here is the hardware mute on the input device, which silences it
//  for every application at once — not a per-app courtesy that Zoom can ignore.
//
//  Nothing polls. The HAL posts property-changed notifications when the default
//  device changes or someone else moves the volume, and those drive the UI.
//

import CoreAudio
import Foundation

@MainActor
final class AudioController {

    /// Fired when mute or volume changed underneath us — by another app, by the
    /// keyboard, or by the default device switching to the buds.
    var onChange: (() -> Void)?

    private var listeners: [(AudioObjectID, AudioObjectPropertyAddress)] = []
    private var listenerBlock: AudioObjectPropertyListenerBlock?

    init() {
        installDefaultDeviceListeners()
    }

    deinit {
        // Listener blocks are torn down explicitly by `stop()`; deinit cannot
        // hop to the main actor to do it.
    }

    // MARK: - Devices

    private var defaultInput: AudioObjectID? { defaultDevice(.input) }
    private var defaultOutput: AudioObjectID? { defaultDevice(.output) }

    private enum Direction {
        case input, output

        var selector: AudioObjectPropertySelector {
            self == .input ? kAudioHardwarePropertyDefaultInputDevice
                           : kAudioHardwarePropertyDefaultOutputDevice
        }

        var scope: AudioObjectPropertyScope {
            self == .input ? kAudioDevicePropertyScopeInput : kAudioDevicePropertyScopeOutput
        }
    }

    private func defaultDevice(_ direction: Direction) -> AudioObjectID? {
        var address = AudioObjectPropertyAddress(
            mSelector: direction.selector,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var device = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &device
        )
        guard status == noErr, device != kAudioObjectUnknown else { return nil }
        return device
    }

    // MARK: - Mic mute

    /// The true current state, read from the hardware. Never assumed — the mic
    /// may well have been muted before Lullabud launched.
    var isMicMuted: Bool {
        guard let device = defaultInput else { return false }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var muted: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        let status = AudioObjectGetPropertyData(device, &address, 0, nil, &size, &muted)
        return status == noErr && muted == 1
    }

    /// `false` if the input device has no mute property at all — some USB
    /// interfaces don't. The capability is withheld in that case rather than
    /// offering a toggle that does nothing.
    var supportsMicMute: Bool {
        guard let device = defaultInput else { return false }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        return AudioObjectHasProperty(device, &address)
    }

    @discardableResult
    func setMicMuted(_ muted: Bool) -> Bool {
        guard let device = defaultInput else { return false }
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var value: UInt32 = muted ? 1 : 0
        let status = AudioObjectSetPropertyData(
            device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value
        )
        return status == noErr
    }

    // MARK: - Output volume

    var outputVolume: Float? {
        guard let device = defaultOutput else { return nil }
        // Prefer the main element. Plenty of devices — Bluetooth ones very much
        // included — expose no main volume and only answer per channel, so fall
        // back to the left channel, which is what the system slider reads too.
        for element in volumeElements {
            var address = volumeAddress(element)
            guard AudioObjectHasProperty(device, &address) else { continue }
            var volume: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, &volume) == noErr else { continue }
            return volume
        }
        return nil
    }

    @discardableResult
    func setOutputVolume(_ volume: Float) -> Bool {
        guard let device = defaultOutput else { return false }
        var value = Float32(min(max(volume, 0), 1))
        var wroteAny = false

        for element in volumeElements {
            var address = volumeAddress(element)
            guard AudioObjectHasProperty(device, &address) else { continue }

            var settable = DarwinBoolean(false)
            guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr,
                  settable.boolValue else { continue }

            guard AudioObjectSetPropertyData(
                device, &address, 0, nil, UInt32(MemoryLayout<Float32>.size), &value
            ) == noErr else { continue }

            wroteAny = true
            // The main element covers the whole device. Per-channel writes do
            // not, so those keep going through the rest of the channels.
            if element == kAudioObjectPropertyElementMain { break }
        }
        return wroteAny
    }

    /// Main first, then the stereo pair.
    private var volumeElements: [AudioObjectPropertyElement] {
        [kAudioObjectPropertyElementMain, 1, 2]
    }

    private func volumeAddress(_ element: AudioObjectPropertyElement) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyVolumeScalar,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: element
        )
    }

    // MARK: - Listeners

    private func installDefaultDeviceListeners() {
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            Task { @MainActor in self?.onChange?() }
        }
        listenerBlock = block

        // The default device changing is the important one: it is what happens
        // the moment the buds become the output.
        for selector in [
            kAudioHardwarePropertyDefaultInputDevice,
            kAudioHardwarePropertyDefaultOutputDevice
        ] {
            var address = AudioObjectPropertyAddress(
                mSelector: selector,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let system = AudioObjectID(kAudioObjectSystemObject)
            if AudioObjectAddPropertyListenerBlock(system, &address, nil, block) == noErr {
                listeners.append((system, address))
            }
        }
    }

    func stop() {
        guard let block = listenerBlock else { return }
        for (object, address) in listeners {
            var address = address
            AudioObjectRemovePropertyListenerBlock(object, &address, nil, block)
        }
        listeners.removeAll()
        listenerBlock = nil
    }
}
