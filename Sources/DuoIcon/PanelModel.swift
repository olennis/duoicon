import SwiftUI

/// Display state for the status panel. AppController pushes readings in; the
/// SwiftUI views call back out through the action closures.
final class PanelModel: ObservableObject {
    enum Mode: Equatable { case closed, island, panel }
    enum Section: Equatable { case volume, wifi, battery }
    /// `stalled`: still not trusted a few seconds after asking, so the card turns into a
    /// warning with the remove-and-re-add steps instead of waiting forever.
    enum AccessRequest: Equatable { case idle, waiting, stalled, granted }
    enum WiFiScan: Equatable { case idle, scanning, done, needsLocation, failed }

    struct WiFiNetwork: Identifiable, Equatable {
        var id: String { ssid }
        let ssid: String
        let bars: Int
        let isSecure: Bool
        let isKnown: Bool
        let isCurrent: Bool
    }

    struct Snapshot: Equatable {
        var volume: Float = 0
        var isMuted = false
        var canSetVolume = true
        var canSetMute = true
        var batteryPercent = -1
        var isCharging = false
        var isPluggedIn = false
        var batterySummary = ""
        var powerSource = ""
        var wifiConnected = false
        var wifiTitle = ""
        var wifiBars = 0
        var wifiNeedsLocation = false
        var volumeHUDActive = false
        var lowPowerMode = false
    }

    @Published private(set) var snapshot = Snapshot()
    @Published private(set) var mode: Mode = .closed
    /// The last visible mode, so a closing surface keeps its shape while it fades.
    @Published private(set) var shape: Mode = .panel
    @Published var expanded: Section?
    @Published var accessPromptDismissed = false
    @Published var accessRequest: AccessRequest = .idle
    @Published var wifiNetworks: [WiFiNetwork] = []
    @Published var wifiScan: WiFiScan = .idle
    /// SSID being joined right now.
    @Published var wifiJoining: String?
    /// SSID whose password field is showing.
    @Published var wifiPasswordPrompt: String?
    @Published var wifiError: String?
    @Published var lowPowerBusy = false
    /// Horizontal distance from the surface's center to the menu bar icon, so the
    /// surface grows out of the icon even when it is pushed in from a screen edge.
    @Published var anchorOffset: CGFloat = 0

    static let accessStallDelay: TimeInterval = 5
    private var accessRequestedAt: TimeInterval = 0

    /// While the user drags the slider, timer readings must not move the thumb.
    var isDraggingVolume = false

    var onVolume: (Float) -> Void = { _ in }
    var onToggleMute: () -> Void = {}
    var onOpenSettings: (Section) -> Void = { _ in }
    var onRequestAccess: () -> Void = {}
    var onOpenAccessibilitySettings: () -> Void = {}
    var onRefresh: () -> Void = {}
    var onQuit: () -> Void = {}
    var onExpandIsland: () -> Void = {}
    var onScanWiFi: () -> Void = {}
    var onJoinWiFi: (WiFiNetwork, String?) -> Void = { _, _ in }
    var onSetLowPower: (Bool) -> Void = { _ in }

    var showsAccessPrompt: Bool {
        (!snapshot.volumeHUDActive || accessRequest == .granted) && !accessPromptDismissed
    }

    /// Starts an Accessibility request from the card. Without trust after
    /// `accessStallDelay` seconds, `apply` turns the request into `stalled`.
    func beginAccessRequest(now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        accessRequest = .waiting
        accessRequestedAt = now
        onRequestAccess()
    }

    func apply(_ next: Snapshot, now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
        var next = next
        if isDraggingVolume {
            next.volume = snapshot.volume
            next.isMuted = snapshot.isMuted
        }
        if (accessRequest == .waiting || accessRequest == .stalled) && next.volumeHUDActive {
            accessRequest = .granted
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
                self?.accessRequest = .idle
            }
        } else if accessRequest == .waiting && now - accessRequestedAt >= Self.accessStallDelay {
            accessRequest = .stalled
        }
        guard next != snapshot else { return }
        snapshot = next
    }

    /// Optimistic local update so the slider and labels follow the pointer at once.
    func setLocalVolume(_ value: Float) {
        snapshot.volume = value
        if value > 0 { snapshot.isMuted = false }
    }

    func setMode(_ next: Mode) {
        guard next != mode else { return }
        mode = next
        if next != .closed { shape = next }
    }

    /// Sets the shape without a mode change, for a surface about to appear.
    func prepareShape(_ next: Mode) {
        if next != .closed { shape = next }
    }

    func toggle(_ section: Section) {
        expanded = expanded == section ? nil : section
        if expanded == .wifi {
            onScanWiFi()
        } else {
            wifiPasswordPrompt = nil
            wifiError = nil
        }
    }
}
