# Lullabud — Master Build Spec

You are building **Lullabud**, a macOS app. This document is the source of truth. Read it fully before writing any code. If something here conflicts with your instincts about "how macOS apps are usually built," this document wins.

---

## 0. Read this first — hard constraints

These are not preferences. Violating any of them means the build is wrong.

1. **This is a personal hobby app for one user.** Not commercial, not App Store, not multi-user. Do not add onboarding flows, telemetry, crash reporting, analytics, auto-update, licensing, feature flags, or "settings for other people." Tailor aggressively to the single documented use case.
2. **No networking of any kind.** The app never makes an HTTP request. There is no backend. If you find yourself writing `URLSession`, stop.
3. **No WKWebView.** A design file in HTML will be provided (see §9). It is a *visual reference*. You will read it and translate it into native SwiftUI/AppKit. You will not embed it, render it, or ship a web view. This app runs 24/7; a WebView is unacceptable overhead.
4. **No polling loops.** Every piece of state comes from a registered notification or callback. If you write a `Timer` that checks Bluetooth or audio state on an interval, you have made a mistake. The one exception is a debounce/dwell timer for cursor hover (§5).
5. **Never block the main thread on Bluetooth.** Connection calls can hang for many seconds. All Bluetooth I/O goes to a background queue with an explicit timeout.
6. **Capability-driven UI, always.** A control for a feature the connected device does not support must be **absent from the layout**, not greyed out, not disabled, not a no-op. See §4.
7. **Stop at every milestone checkpoint.** You cannot test Bluetooth hardware. The user must verify on real hardware before you proceed. See §11.

---

## 1. What the app is

A control panel for Bluetooth audio devices that lives hidden in the **top-left corner of the main screen**. It replaces the macOS Bluetooth menu bar item for the user's daily flow: connecting earbuds and controlling them.

The core problem it solves: the user's Galaxy Buds auto-connect to their Galaxy phone. To move audio to the Mac, they currently have to click the Bluetooth menu bar icon (a small, precise target) and press Connect. Lullabud replaces that with a corner throw and a swipe — a corner is an infinitely large mouse target, so the interaction requires no precision.

**Name meaning (for copy, comments, and asset naming):** Lullabud = lullaby + bud. The visual identity is storybook / dreamy / illustrated. Keep that voice in any user-facing string. No corporate or "system utility" phrasing.

---

## 2. Xcode project shape

- macOS App, SwiftUI lifecycle, Swift.
- `LSUIElement` (Application is agent) = **YES**. No Dock icon, no app menu.
- **App Sandbox = OFF.** The app uses private `IOBluetoothDevice` properties and raw RFCOMM; sandbox will break both.
- Hardened Runtime off is fine for local builds.
- `NSBluetoothAlwaysUsageDescription` present in Info.plist.
- Link `IOBluetooth.framework`, `CoreAudio`, `AppKit`, `SwiftUI`.
- **Zero third-party dependencies.** No SPM packages. Everything needed is a system framework.

Suggested structure:

```
Lullabud/
  App/            LullabudApp.swift, AppDelegate.swift
  Window/         CornerPanel.swift, HoverZone.swift, GestureRecognizer.swift
  Views/          PeekView.swift, ExpandedView.swift, DeviceRow.swift, Components/
  Theme/          Theme.swift, Assets.xcassets
  Bluetooth/      BluetoothMonitor.swift, DeviceStore.swift, DeviceIdentity.swift
  Drivers/        BudsDriver.swift, DriverRegistry.swift, GenericDriver.swift, SamsungDriver.swift
  Audio/          AudioController.swift, MediaKeys.swift
  Models/         AudioDevice.swift, Capability.swift, NoiseMode.swift
```

---

## 3. Bluetooth layer

### 3.1 Device discovery

Use `IOBluetoothDevice.pairedDevices()`. **Do not** use `IOBluetoothDeviceInquiry` anywhere in this app — earbuds that are connected to a phone are non-discoverable and inquiry will never find them. Presence detection is impossible on this platform and is explicitly out of scope.

Filter to audio devices using Class of Device:

- Major class `0x04` (Audio/Video) is required.
- Minor class `0x01` (wearable headset), `0x02` (hands-free), `0x06` (headphones) → treat as **earbuds/headphones**.
- Minor class `0x0A` (loudspeaker) → treat as **speaker**, hidden by default behind a toggle.
- Anything else → excluded entirely.

Read via `deviceClassMajor` / `deviceClassMinor` on `IOBluetoothDevice`.

### 3.2 Identity

Identify devices by **MAC address**, never by name. Names change with firmware updates and are user-editable. Use `addressString` as the persistent key; use `name` for display only.

The first three bytes (OUI) identify the vendor. Feed that into the driver registry (§4).

### 3.3 Connecting

Connect with `openConnection()` on the `IOBluetoothDevice` obtained from the paired list.

This works even when the device is actively connected to another host (a phone), because the device keeps page scan enabled. **This is verified working** — the user has confirmed it manually via the macOS Bluetooth menu. Connecting from the Mac steals the device from the phone. **This is intended behavior. Do not try to prevent it, warn about it, or implement multipoint.**

Requirements:

- Run on a background queue. `openConnection()` is synchronous and blocks.
- Hard timeout of **8 seconds**. If the device is in its case or out of range, the page attempt will hang. On timeout, cancel and surface the failure state.
- Report three states to the UI: `idle` → `connecting` → `connected` | `failed`.

### 3.4 State changes

Never poll. Register for:

- `IOBluetoothDevice.register(forConnectNotifications:selector:)` — class-wide connect events.
- `device.register(forDisconnectNotification:selector:)` — per-device, re-registered on each connect.

Drive all UI from these callbacks.

### 3.5 Battery

Read the private KVC properties on `IOBluetoothDevice` via `value(forKey:)`:

- `batteryPercentLeft`, `batteryPercentRight`, `batteryPercentCase` — **AirPods only.** macOS populates these from Apple's proprietary protocol. For Galaxy Buds these will be `0` or absent.
- `batteryPercentSingle` / `batteryPercentCombined` — populated for generic devices from the standard HFP battery report. This is what Galaxy Buds will give you through this path.

Treat `0` and `nil` as **unknown**, not as empty. Render an explicit unknown state; never show "0%" for a device that simply doesn't report.

Per-bud battery for Galaxy Buds comes from the Samsung driver (§8), not from here.

---

## 4. Driver and capability model

This is the architectural spine. Get it right before building any device-specific feature.

There is **no Bluetooth standard for ANC, transparency, ANC strength, or EQ**. Every vendor uses a proprietary protocol over their own RFCOMM channel. A universal implementation is impossible. The app therefore ships one driver per vendor plus a generic fallback, and the UI renders from declared capabilities.

```swift
enum Capability {
    case transport          // play/pause, next, previous
    case systemVolume
    case micMute
    case combinedBattery
    case perBudBattery
    case caseBattery
    case noiseModeToggle    // off / ANC / transparency
    case ancStrength
    case equalizer
    case inEarDetection
}

protocol BudsDriver: AnyObject {
    static func matches(_ device: IOBluetoothDevice) -> Bool
    var capabilities: Set<Capability> { get }
    var state: DeviceState { get }          // observable
    func connect() async throws
    func setNoiseMode(_ mode: NoiseMode) async throws
    func setANCStrength(_ level: Int) async throws
    func refreshBattery() async throws
}
```

`DriverRegistry` tries each registered driver's `matches()` against the device (match on OUI prefix, falling back to name prefix). First match wins. No match → `GenericDriver`.

`GenericDriver.capabilities` = `[.transport, .systemVolume, .micMute, .combinedBattery]`. Nothing else. It uses only the system-level APIs in §3.5 and §5.

**The UI must iterate over `capabilities` to decide what to render.** Do not hardcode any control's presence. When a speaker connects, the ANC section and per-bud battery section must not exist in the view hierarchy at all, and the panel must reflow so it doesn't look broken or empty.

Ship in phase 1 with `GenericDriver` only. `SamsungDriver` comes later (§8) and must slot in without touching any view code. If adding it requires editing views, the capability model was built wrong.

---

## 5. Audio and media control

**Mic mute:** CoreAudio HAL. Get the default input device, set `kAudioDevicePropertyMute` on `kAudioObjectPropertyScopeInput`. This is a hardware-level mute affecting all applications. Reflect the true current state on launch — do not assume unmuted.

**Volume:** `kAudioDevicePropertyVolumeScalar` on the default output device.

**Transport (play/pause, next, previous):** post system-defined `NSEvent`s with `NX_KEYTYPE_PLAY`, `NX_KEYTYPE_NEXT`, `NX_KEYTYPE_PREVIOUS`. Works across all media apps.

**Now-playing metadata (track title, artist, artwork): OUT OF SCOPE for v1.** macOS 15.4 added entitlement verification to the `mediaremoted` daemon; unentitled third-party apps are denied now-playing info. Workarounds exist (shelling out to `/usr/bin/perl` via the `mediaremote-adapter` approach) but they are fragile. Do not implement, do not stub, do not design around it. Transport controls are blind — they send commands and show no metadata.

---

## 6. Window and interaction

### 6.1 The panel

- `NSPanel` with `.nonactivatingPanel` style. It must **never** steal focus from the frontmost app.
- `level = .statusBar`, `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]`.
- Positioned at the top-left of `NSScreen.main`. Single-monitor assumption is fine; do not build multi-display handling.
- Fully transparent background; all visual substrate is drawn by the view.

### 6.2 Hover trigger

A separate, invisible, click-through tracking window occupies the **absolute top-left corner, a small zone of roughly 8×8 points**. Use an `NSTrackingArea` on this window rather than a global mouse monitor — no permissions required and no continuous event stream.

- Cursor enters the zone → start a **dwell timer of 400ms**. If the cursor leaves before it fires, cancel silently.
- Dwell completes → transition to **PEEK**.
- Once PEEK is visible, the interactive region **expands to the full bounds of the peek panel**, so the user can move the cursor freely around it without dismissing.
- Cursor leaves the expanded region → 600ms grace period → retract to DORMANT.

The 400ms dwell exists because the top-left corner is contested real estate (Apple menu, close buttons, hot corners). Without it the panel will fire constantly by accident. This value must be a single named constant, easy to tune.

### 6.3 Gestures

**Gesture-only by design. Do not add click fallbacks or keyboard shortcuts.** The user has explicitly ruled these out. Trackpad only.

Handle `NSEvent` scroll/swipe events on the panel:

| Gesture | State | Action |
|---|---|---|
| Swipe **right** | PEEK | Connect to the most-recently-connected known device. Transition to CONNECTING. |
| Swipe **down** | PEEK | Expand to EXPANDED without connecting to anything. |
| Swipe **up** | EXPANDED | Collapse back to PEEK. |
| Swipe **right** on a device row | EXPANDED | Connect to that specific device. |

Recognition: accumulate scroll deltas, require a directional threshold plus dominant axis, and debounce so momentum scrolling doesn't fire twice. Put the threshold in a named constant.

### 6.4 States

Four states. All four exist in the design file.

**DORMANT** — effectively invisible. A hairline or small ornamental detail in the corner. Zero interaction beyond the hover zone.

**PEEK** — approx 260×64pt. Shows the most-recently-connected device: its name, battery if known, and an affordance indicating "swipe right to connect." If a device is already connected, PEEK shows *that* device's live status instead (name, battery, current noise mode) and swipe-right becomes a no-op.

**CONNECTING** — a transient state inside the PEEK footprint. Must exist as its own visual state: the swipe is instant but the connection takes 2–5 seconds, and without feedback the user cannot tell whether it worked. On timeout or failure, show the failure state (a shrug, not an error dialog) for ~2s, then return to PEEK.

**EXPANDED** — approx 340×480pt, unfurling downward. Contents in priority order:

1. Device list — known audio devices, ordered by most-recently-connected. Earbuds/headphones shown by default; a toggle reveals speakers. Each row: name, connection state, battery if known.
2. For the connected device, a control section rendered from its `capabilities`:
   - Battery (per-bud + case, or a single combined figure, or unknown)
   - Noise mode: Off / ANC / Transparency
   - ANC strength slider
   - Transport: previous / play-pause / next
   - Mic mute toggle — prominent, unmistakable active state
   - Output volume

### 6.5 Explicitly out of scope

Do **not** implement a proactive peek on wake, unlock, or audio-device change. The user rejected it. The panel appears **only** on deliberate cursor hover. Nothing happens unprompted, ever.

---

## 7. Persistence

A single small JSON file in Application Support. Contents:

- Known devices: address, display name, last-connected timestamp, last-known capabilities.
- Hidden devices (user-suppressed entries).
- The speakers-visible toggle.

Nothing else persists. No preferences window in v1 — tunables live as named constants in code.

---

## 8. Samsung driver (later phase — do not start until §11 milestone 4)

Galaxy Buds expose a proprietary RFCOMM/SPP channel. Open it with `IOBluetoothRFCOMMChannel` and speak Samsung's framed message protocol: start-of-message byte, header carrying fragment flag / response flag / payload size, message ID, payload, CRC16, end-of-message byte.

Reference implementation for the protocol and message IDs: **GalaxyBudsClient** by timschneeb. Read its protocol layer, do not shell out to it — Lullabud is a single self-contained app bundle with no .NET runtime dependency.

**Important:** the Buds3 generation uses revised framing compared to Buds2 and earlier. Verify against the newer code paths in that repo, not against older wiki documentation.

This driver supplies: per-bud battery, case battery, noise mode, ANC strength, in-ear detection. Declare those capabilities and nothing more until each is verified working on hardware.

---

## 9. The design file

An HTML mockup produced in Claude Design is in the project directory. Treat it as the **visual source of truth** and nothing more.

Do this:

- Read it and extract the palette, typography scale, spacing rhythm, corner radii, shadows, and animation timings into `Theme/Theme.swift` as named constants.
- Extract illustrated assets into `Assets.xcassets`.
- Reproduce the four states natively in SwiftUI, matching the mockup's composition.

Do not do this:

- Do not embed the HTML in a web view.
- Do not simplify the visual design "for performance." The maximalist storybook aesthetic is the point of the app, not decoration to be optimized away.
- Do not let ornament sit behind or overlap a value the user needs to read. In the mockup, decoration lives in the frame, the dormant state, and the margins — the controls themselves stay high-contrast. Preserve that discipline when translating.

---

## 10. Performance

This app runs 24/7 on battery. Non-negotiable:

- Idle CPU at effectively zero in DORMANT. No timers, no runloop churn, no animations.
- All views for PEEK and EXPANDED constructed lazily on first use, then retained.
- No continuous global event monitors.
- Bluetooth and audio state driven entirely by callbacks.

If a profiling pass in DORMANT shows measurable CPU, something in the design was violated. Find it.

---

## 11. Build order — stop at every checkpoint

You cannot test Bluetooth hardware. At each checkpoint, **stop, state exactly what you need the user to verify, and wait.** Do not continue to the next milestone on your own.

**Milestone 1 — Shell.** Xcode project configured per §2. Corner hover zone, dwell timer, DORMANT and PEEK states with placeholder content, retract behavior. No Bluetooth at all.
→ *Checkpoint: does the corner trigger feel right? Is the 400ms dwell correct? Does it conflict with the Apple menu or hot corners in practice?*

**Milestone 2 — Device list.** `pairedDevices()`, CoD filtering, connect/disconnect notifications, EXPANDED state showing the real device list with live connection state. Still no connecting.
→ *Checkpoint: do the right devices appear? Is anything wrongly filtered in or out?*

**Milestone 3 — Connect.** `openConnection()` on a background queue with an 8s timeout. Swipe-right on PEEK and on device rows. CONNECTING and failure states. Combined battery via KVC.
→ *Checkpoint: does swipe-right steal the buds from the phone as expected? How long does it take? Does the timeout fire cleanly when the buds are in the case?*

**Milestone 4 — Generic controls.** Mic mute, volume, transport keys. `GenericDriver` with real capabilities. Verify a speaker renders a correctly reflowed panel with no ANC section.
→ *Checkpoint: does mic mute actually silence the mic in a call? Does the speaker panel look intentional rather than empty?*

**Milestone 5 — Design pass.** Full translation of the mockup. All four states, all transitions, all assets.
→ *Checkpoint: does it match the mockup? Is anything illegible?*

**Milestone 6 — Samsung driver.** §8. Per-bud battery first, then noise mode, then ANC strength. Verify each on hardware before adding the next.

---

## 12. Things you must not do

- Do not add a preferences window, menu bar item, or Dock icon.
- Do not add click or keyboard fallbacks for gestures.
- Do not implement multipoint or warn the user about disconnecting from their phone.
- Do not implement device discovery/inquiry or any form of proximity detection.
- Do not implement now-playing metadata.
- Do not grey out unsupported controls — remove them.
- Do not introduce SPM dependencies.
- Do not "helpfully" add error dialogs, alerts, or notifications. Failures are expressed inside the panel, visually, and then forgotten.
- Do not proceed past a checkpoint without hardware verification.
