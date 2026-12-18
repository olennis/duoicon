import AppKit
import SwiftUI

/// Nothing here is thrown by the user, so springs are critically damped and never
/// overshoot. Reduce Motion swaps them for a short opacity-friendly ease instead of
/// cutting, so large surfaces do not pop in.
enum Motion {
    static let springResponse = 0.35
    static let snapResponse = 0.28
    static let damping = 1.0
    static let reducedDuration = 0.15

    static func spring(_ reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: reducedDuration)
            : .spring(response: springResponse, dampingFraction: damping)
    }

    static func snap(_ reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeOut(duration: reducedDuration)
            : .spring(response: snapResponse, dampingFraction: damping)
    }

    /// Scale of a hidden surface. Reduce Motion keeps it at full size and only fades.
    static func hiddenScale(_ reduceMotion: Bool) -> CGFloat { reduceMotion ? 1 : 0.88 }

    /// Moving content in from an edge becomes a plain fade under Reduce Motion.
    static func reveal(_ reduceMotion: Bool, edge: Edge = .top) -> AnyTransition {
        reduceMotion ? .opacity : .opacity.combined(with: .move(edge: edge))
    }
}

enum PanelTiming {
    /// How long the refresh check stays; the button never locks out another press.
    static let refreshCheck: TimeInterval = 0.8
    /// Press needed to quit from the panel.
    static let holdToQuit: TimeInterval = 0.6
}

/// Reduce Transparency and Increase Contrast: semi-transparent fills on top of the
/// material get more opaque, and card edges get a visible border.
struct Look: DynamicProperty {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var boosted: Bool { contrast == .increased || reduceTransparency }
    var highContrast: Bool { contrast == .increased }

    /// Opacity for "off" ticks, tracks and bars.
    static func inactive(_ base: Double, boosted: Bool) -> Double { boosted ? max(base, 0.55) : base }
    /// Opacity of the small tile behind card glyphs and shortcut hints.
    static func tile(boosted: Bool) -> Double { boosted ? 0.16 : 0.07 }
    /// Card border opacity.
    static func border(highContrast: Bool) -> Double { highContrast ? 0.25 : 0.05 }

    func inactive(_ base: Double) -> Double { Self.inactive(base, boosted: boosted) }
    var tileFill: Color { Color.primary.opacity(Self.tile(boosted: boosted)) }
}

/// Immediate pressed state for custom buttons: highlight and a slight shrink on
/// mouse-down, before the action runs on release.
struct PressableStyle: ButtonStyle {
    var radius: CGFloat = 8
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        PressableBody(configuration: configuration, radius: radius, scale: scale)
    }

    private struct PressableBody: View {
        let configuration: ButtonStyleConfiguration
        let radius: CGFloat
        let scale: CGFloat
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let pressed = configuration.isPressed && isEnabled
            configuration.label
                .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.primary.opacity(pressed ? 0.06 : 0)))
                .scaleEffect(pressed && !reduceMotion ? scale : 1)
                .animation(.easeOut(duration: 0.1), value: pressed)
        }
    }
}

/// One surface that is hidden, a compact volume island, or the full panel.
/// Switching between island and panel morphs the same rounded shape.
struct SurfaceView: View {
    static let margin = EdgeInsets(top: 6, leading: 24, bottom: 34, trailing: 24)
    static let panelWidth: CGFloat = 300
    static let islandSize = CGSize(width: 236, height: 48)
    static var windowWidth: CGFloat { panelWidth + margin.leading + margin.trailing }

    @ObservedObject var model: PanelModel
    var onHeight: (CGFloat) -> Void = { _ in }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let look = Look()

    /// Grows out of the menu bar icon: x is the icon's position across the surface.
    static func scaleAnchor(offset: CGFloat, surfaceWidth: CGFloat) -> UnitPoint {
        UnitPoint(x: max(0, min(1, 0.5 + offset / max(1, surfaceWidth))), y: 0)
    }

    var body: some View {
        let island = model.shape == .island
        let shape = RoundedRectangle(cornerRadius: island ? 24 : 18, style: .continuous)
        let surfaceWidth = island ? Self.islandSize.width : Self.panelWidth
        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                if island {
                    IslandView(model: model).transition(.opacity)
                } else {
                    PanelContentView(model: model).transition(.opacity)
                }
            }
            .frame(width: island ? Self.islandSize.width : Self.panelWidth,
                   height: island ? Self.islandSize.height : nil, alignment: .top)
            // Always take the ideal height, even while the window is still catching up.
            .fixedSize(horizontal: false, vertical: true)
            .background(.regularMaterial, in: shape)
            .clipShape(shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(look.highContrast ? 0.3 : 0.12), lineWidth: 0.5))
            // Report the surface height straight to the controller; it sizes the
            // window and hit-tests clicks with it.
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeight($0) }
            // A bigger surface reads as thicker: the panel casts a deeper shadow than the island.
            .shadow(color: .black.opacity(0.26), radius: island ? 10 : 18, y: island ? 6 : 12)
            .scaleEffect(model.mode == .closed ? Motion.hiddenScale(reduceMotion) : 1,
                         anchor: Self.scaleAnchor(offset: model.anchorOffset, surfaceWidth: surfaceWidth))
            .opacity(model.mode == .closed ? 0 : 1)
            Spacer(minLength: 0)
        }
        .padding(Self.margin)
        .frame(width: Self.windowWidth)
        .frame(maxHeight: .infinity, alignment: .top)
        .animation(Motion.spring(reduceMotion), value: model.mode)
        .animation(Motion.spring(reduceMotion), value: model.shape)
        .animation(Motion.spring(reduceMotion), value: model.expanded)
        .animation(Motion.spring(reduceMotion), value: model.showsAccessPrompt)
    }
}

// MARK: - Island (volume key HUD)

private struct IslandView: View {
    @ObservedObject var model: PanelModel

    var body: some View {
        let s = model.snapshot
        let percent = Int((s.volume * 100).rounded())
        Button(action: model.onExpandIsland) {
            HStack(spacing: 12) {
                Image(systemName: speakerSymbol(volume: s.volume, muted: s.isMuted))
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 22)
                MiniTicks(volume: s.volume, muted: s.isMuted)
                RollingText(text: s.isMuted ? L10n.text("Muted") : "\(percent)%", value: Double(percent))
                    .font(.body.weight(.semibold))
                    .frame(minWidth: 44, alignment: .trailing)
            }
            .padding(.leading, 14)
            .padding(.trailing, 16)
            .frame(width: SurfaceView.islandSize.width, height: SurfaceView.islandSize.height)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(radius: 24, scale: 0.98))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("Volume"))
        .accessibilityValue(s.isMuted ? L10n.text("Muted") : "\(percent)%")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { model.onExpandIsland() }
    }
}

private struct MiniTicks: View {
    let volume: Float
    let muted: Bool
    private let look = Look()

    var body: some View {
        let lit = muted ? 0 : Int((volume * 16).rounded())
        HStack(alignment: .center, spacing: 0) {
            ForEach(0..<16, id: \.self) { index in
                Capsule()
                    .fill(index < lit ? Color.primary : Color.secondary.opacity(look.inactive(0.35)))
                    .frame(width: 2, height: index % 4 == 3 ? 12 : 8)
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 18)
        .animation(.easeOut(duration: 0.16), value: lit)
    }
}

// MARK: - Panel

private struct PanelContentView: View {
    @ObservedObject var model: PanelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            if model.showsAccessPrompt {
                AccessCard(model: model)
                    .transition(reduceMotion ? .opacity
                                : .opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            }
            VolumeCard(model: model)
            WiFiCard(model: model)
            BatteryCard(model: model)
            HStack(spacing: 8) {
                RefreshButton(action: model.onRefresh)
                HoldToQuitButton(action: model.onQuit)
            }
        }
        .padding(10)
        .frame(width: SurfaceView.panelWidth)
    }
}

/// Cards sit on the panel's material, so they are nearly opaque rather than another
/// translucent layer; Reduce Transparency makes them fully opaque.
private struct CardBackground: View {
    @Environment(\.colorScheme) private var colorScheme
    private let look = Look()
    var radius: CGFloat = 13

    static func fill(dark: Bool, boosted: Bool) -> Color {
        dark ? Color(white: 0.2).opacity(boosted ? 1 : 0.85)
             : Color.white.opacity(boosted ? 1 : 0.85)
    }

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(Self.fill(dark: colorScheme == .dark, boosted: look.boosted))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Color.primary.opacity(Look.border(highContrast: look.highContrast)), lineWidth: 0.5))
    }
}
private let red = Color(nsColor: .systemRed)
private let orange = Color(nsColor: .systemOrange)
private let green = Color(nsColor: .systemGreen)

/// Expand card: a summary row that reveals details below it.
private struct ExpandCard<Leading: View, Meta: View, Content: View, Details: View>: View {
    @ObservedObject var model: PanelModel
    let section: PanelModel.Section
    let title: String
    let subtitle: String
    @ViewBuilder var leading: Leading
    @ViewBuilder var meta: Meta
    @ViewBuilder var content: Content
    @ViewBuilder var details: Details
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let open = model.expanded == section
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                leading.frame(width: 32, height: 32)
                Button { model.toggle(section) } label: {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(title).font(.body.weight(.semibold))
                            Text(subtitle)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                        Spacer(minLength: 4)
                        meta
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(open ? 90 : 0))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle(radius: 8, scale: 0.99))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isButton)
                .accessibilityValue(open ? L10n.text("Expanded") : L10n.text("Collapsed"))
            }
            .padding(10)
            content
            if open {
                VStack(alignment: .leading, spacing: 6) { details }
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 52)
                    .padding([.trailing, .bottom], 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(Motion.reveal(reduceMotion))
            }
        }
        .background(CardBackground())
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
    }
}

private struct VolumeCard: View {
    @ObservedObject var model: PanelModel

    var body: some View {
        let s = model.snapshot
        let percent = Int((s.volume * 100).rounded())
        ExpandCard(model: model, section: .volume, title: L10n.text("Volume"),
                   subtitle: s.volumeHUDActive ? L10n.text("Volume key HUD on") : L10n.text("Volume key HUD off")) {
            MuteToggle(muted: s.isMuted, level: speakerLevel(volume: s.volume, muted: s.isMuted),
                       enabled: s.canSetMute, action: model.onToggleMute)
        } meta: {
            // Sibling cards share one number style.
            RollingText(text: s.isMuted ? L10n.text("Muted") : "\(percent)%", value: Double(percent))
                .font(.title3.weight(.semibold))
        } content: {
            ExposureSlider(value: s.volume, muted: s.isMuted, enabled: s.canSetVolume,
                           onChange: model.onVolume,
                           onEditing: { model.isDraggingVolume = $0 })
                .padding(.leading, 52)
                .padding(.trailing, 12)
                .padding(.bottom, 10)
        } details: {
            Text(L10n.text("⌥⇧ + volume keys: 1/64 steps"))
            RollLink(title: L10n.text("Open Sound Settings")) { model.onOpenSettings(.volume) }
        }
    }
}

private struct WiFiCard: View {
    @ObservedObject var model: PanelModel
    private let look = Look()

    var body: some View {
        let s = model.snapshot
        ExpandCard(model: model, section: .wifi, title: L10n.text("Wi-Fi"), subtitle: s.wifiTitle) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(s.wifiConnected ? Color.accentColor : look.tileFill)
                Image(systemName: s.wifiConnected ? "wifi" : "wifi.slash")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(s.wifiConnected ? Color.white : Color.primary)
            }
            .animation(.easeOut(duration: 0.2), value: s.wifiConnected)
        } meta: {
            SignalBars(bars: s.wifiConnected ? s.wifiBars : 0)
        } content: {
            EmptyView()
        } details: {
            if s.wifiConnected {
                Text(L10n.format("Signal strength %d of 3", s.wifiBars))
            }
            if s.wifiNeedsLocation {
                Text(L10n.text("Allow Location access to show Wi-Fi name"))
                    .fixedSize(horizontal: false, vertical: true)
            }
            WiFiNetworkList(model: model)
            RollLink(title: L10n.text("Open Wi-Fi Settings")) { model.onOpenSettings(.wifi) }
        }
    }
}

private struct BatteryCard: View {
    @ObservedObject var model: PanelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let look = Look()

    var body: some View {
        let s = model.snapshot
        let known = s.batteryPercent >= 0
        let low = (0...10).contains(s.batteryPercent) && !s.isCharging
        ExpandCard(model: model, section: .battery, title: L10n.text("Battery"), subtitle: s.powerSource) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(look.tileFill)
                BatteryArc(fraction: 1).stroke(Color.secondary.opacity(look.inactive(0.3)),
                                               style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                    .frame(width: 24, height: 21)
                BatteryArc(fraction: known ? CGFloat(s.batteryPercent) / 100 : 0)
                    .stroke(s.isCharging ? green : low ? red : Color.primary,
                            style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                    .frame(width: 24, height: 21)
                Image(systemName: "bolt.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(green)
                    .scaleEffect(s.isCharging || reduceMotion ? 1 : 0.4)
                    .opacity(s.isCharging ? 1 : 0)
                    .offset(y: 1)
            }
            .animation(Motion.spring(reduceMotion), value: s.batteryPercent)
            .animation(Motion.spring(reduceMotion), value: s.isCharging)
        } meta: {
            RollingText(text: known ? "\(s.batteryPercent)%" : "—", value: Double(s.batteryPercent))
                .font(.title3.weight(.semibold))
                .foregroundStyle(low ? red : Color.primary)
        } content: {
            EmptyView()
        } details: {
            Text(s.batterySummary)
            LowPowerRow(model: model)
            RollLink(title: L10n.text("Open Battery Settings")) { model.onOpenSettings(.battery) }
        }
    }
}

/// Nearby networks inside the expanded Wi-Fi card. Tapping one joins it; a
/// secured network the Mac has not joined before asks for its password inline.
private struct WiFiNetworkList: View {
    @ObservedObject var model: PanelModel
    static let limit = 8

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Text(L10n.text("Networks")).font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                if model.wifiScan == .scanning {
                    ProgressView().controlSize(.mini)
                } else {
                    Button(action: model.onScanWiFi) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .semibold))
                            // The glyph is tiny; the click target is a full 24 pt square.
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PressableStyle(radius: 6, scale: 0.92))
                    .help(L10n.text("Scan Again"))
                    .accessibilityLabel(L10n.text("Scan Again"))
                }
            }
            .frame(height: 24)
            .padding(.trailing, 0)

            switch model.wifiScan {
            case .failed:
                Text(L10n.text("Couldn't scan for networks"))
            case .needsLocation:
                Text(L10n.text("Allow Location access to list Wi-Fi networks"))
                    .fixedSize(horizontal: false, vertical: true)
            case .done where model.wifiNetworks.isEmpty:
                Text(L10n.text("No networks found"))
            default:
                EmptyView()
            }

            ForEach(model.wifiNetworks.prefix(Self.limit)) { network in
                NetworkRow(network: network, joining: model.wifiJoining == network.ssid,
                           busy: model.wifiJoining != nil) {
                    if network.isSecure && !network.isKnown {
                        model.wifiError = nil
                        model.wifiPasswordPrompt = network.ssid
                    } else {
                        model.onJoinWiFi(network, nil)
                    }
                }
                .padding(.leading, -6)
                if model.wifiPasswordPrompt == network.ssid {
                    PasswordRow(busy: model.wifiJoining != nil) { model.onJoinWiFi(network, $0) }
                        .transition(.opacity)
                }
            }

            if let error = model.wifiError {
                Text(error).foregroundStyle(red).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct NetworkRow: View {
    let network: PanelModel.WiFiNetwork
    let joining: Bool
    /// Another network is being joined.
    let busy: Bool
    let action: () -> Void
    @State private var hovering = false

    private var enabled: Bool { !busy && !network.isCurrent }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "wifi", variableValue: Double(network.bars) / 3)
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 16)
                Text(network.ssid)
                    .font(network.isCurrent ? .body.weight(.semibold) : .body)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                if joining {
                    ProgressView().controlSize(.mini)
                } else if network.isCurrent {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .bold))
                        .foregroundStyle(Color.accentColor)
                }
                if network.isSecure {
                    Image(systemName: "lock.fill").font(.system(size: 9)).foregroundStyle(.secondary)
                }
            }
            .foregroundStyle(Color.primary)
            .padding(.horizontal, 6)
            .frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(Color.primary.opacity(hovering && enabled ? 0.07 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(radius: 6, scale: 0.99))
        // The current network stays at full contrast; it just is not tappable.
        .allowsHitTesting(enabled)
        .opacity(busy && !joining ? 0.5 : 1)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(network.ssid)
        .accessibilityValue([network.isCurrent ? L10n.text("Connected") : nil,
                             network.isSecure ? L10n.text("Secured") : nil,
                             L10n.format("Signal strength %d of 3", network.bars)]
            .compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }
}

private struct PasswordRow: View {
    let busy: Bool
    let submit: (String) -> Void
    @State private var password = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 6) {
            SecureField(L10n.text("Password"), text: $password)
                .textFieldStyle(.roundedBorder)
                .controlSize(.small)
                .focused($focused)
                .onSubmit(send)
            Button(L10n.text("Join"), action: send)
                .controlSize(.small)
                .disabled(password.isEmpty || busy)
        }
        .padding(.leading, 30)
        .padding(.trailing, 6)
        .padding(.vertical, 2)
        .onAppear { focused = true }
    }

    private func send() {
        guard !password.isEmpty, !busy else { return }
        submit(password)
        password = ""
    }
}

private struct LowPowerRow: View {
    @ObservedObject var model: PanelModel

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(L10n.text("Low Power Mode")).font(.callout).foregroundStyle(Color.primary)
                Text(L10n.text("Requires an administrator password")).font(.caption)
            }
            Spacer(minLength: 4)
            if model.lowPowerBusy { ProgressView().controlSize(.mini) }
            Toggle(L10n.text("Low Power Mode"), isOn: Binding(
                get: { model.snapshot.lowPowerMode },
                set: { model.onSetLowPower($0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.mini)
                .disabled(model.lowPowerBusy)
        }
        .padding(.trailing, 2)
    }
}

/// Explains why Accessibility access is needed before asking for it. The common
/// path shows only the reason and two buttons. If the permission still is not
/// granted a few seconds after asking, the card turns into a warning and reveals
/// the fix for a stale entry, a settings link, and a Try Again button.
private struct AccessCard: View {
    @ObservedObject var model: PanelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let look = Look()

    var body: some View {
        let stalled = model.accessRequest == .stalled
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(stalled ? orange.opacity(0.18) : look.tileFill)
                    Image(systemName: stalled ? "exclamationmark.triangle.fill" : "keyboard")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(stalled ? orange : Color.primary)
                }
                .frame(width: 32, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(stalled ? L10n.text("Accessibility access isn't working yet")
                                 : L10n.text("Volume HUD Below the Icon"))
                        .font(.body.weight(.semibold))
                    Text(L10n.text("Press a volume key to show volume controls right below this icon. Requires Accessibility permission."))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if stalled {
                        // An ad-hoc rebuild leaves a stale entry that looks allowed but is not.
                        Text(L10n.text("Already in the list but not working? Don't just turn it off: remove DuoIcon with −, add it again, then relaunch DuoIcon."))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4)
                            .transition(Motion.reveal(reduceMotion))
                        RollLink(title: L10n.text("Open Accessibility Settings")) { model.onOpenAccessibilitySettings() }
                            .padding(.top, 2)
                            .transition(Motion.reveal(reduceMotion))
                    }
                }
            }
            HStack(spacing: 6) {
                Spacer()
                Button(L10n.text("Later")) { model.accessPromptDismissed = true }
                    .buttonStyle(PillButtonStyle(prominent: false))
                Button {
                    model.beginAccessRequest()
                } label: {
                    switch model.accessRequest {
                    case .idle: Text(L10n.text("Allow Access"))
                    case .waiting: Text(L10n.text("Waiting for permission…"))
                    case .stalled: Text(L10n.text("Try Again"))
                    case .granted: Label(L10n.text("Allowed"), systemImage: "checkmark")
                    }
                }
                .buttonStyle(PillButtonStyle(prominent: true, tint: model.accessRequest == .granted ? green : .accentColor))
                .disabled(model.accessRequest == .waiting || model.accessRequest == .granted)
            }
        }
        .padding(12)
        .background(CardBackground())
        .animation(Motion.spring(reduceMotion), value: stalled)
    }
}

private struct PillButtonStyle: ButtonStyle {
    var prominent: Bool
    var tint: Color = .accentColor

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.callout.weight(.medium))
            .padding(.horizontal, 12)
            .frame(height: 28)
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(prominent ? tint : Color.primary.opacity(0.07)))
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

// MARK: - Controls

/// Exposure slider: 16 notches (every fourth emphasized) that grow near the thumb.
/// It follows the pointer while dragging and springs to the nearest 1/16 on release.
private struct ExposureSlider: View {
    let value: Float
    let muted: Bool
    let enabled: Bool
    let onChange: (Float) -> Void
    let onEditing: (Bool) -> Void

    @State private var dragValue: Float?
    /// Distance between the pointer and the thumb when the drag started on the thumb.
    @State private var grabOffset: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let look = Look()
    private let inset: CGFloat = 7

    var body: some View {
        let shown = dragValue ?? value
        GeometryReader { proxy in
            let width = max(1, proxy.size.width - inset * 2)
            let mid = proxy.size.height / 2
            let position = Double(shown) * 16
            ZStack(alignment: .topLeading) {
                ZStack(alignment: .topLeading) {
                    ForEach(0...16, id: \.self) { index in
                        let near = max(0, 1 - abs(Double(index) - position) / 2.6)
                        let on = Double(index) <= position + 0.001
                        Capsule()
                            .fill(on && !muted ? Color.accentColor : Color.secondary)
                            .opacity(on ? (muted ? 0.55 : 0.95) : look.inactive(0.3) + near * 0.4)
                            .frame(width: 2, height: (index % 4 == 0 ? 10 : 6) + near * 10)
                            .position(x: inset + width * CGFloat(index) / 16, y: mid)
                    }
                }
                .mask(LinearGradient(stops: [
                    .init(color: .black.opacity(0.5), location: 0),
                    .init(color: .black, location: 0.07),
                    .init(color: .black, location: 0.93),
                    .init(color: .black.opacity(0.5), location: 1)
                ], startPoint: .leading, endPoint: .trailing))
                RoundedRectangle(cornerRadius: 2)
                    .fill(Color.primary)
                    .frame(width: 4, height: 26)
                    .position(x: inset + width * CGFloat(shown), y: mid)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    guard enabled else { return }
                    if dragValue == nil {
                        // Grabbing the thumb keeps it under the pointer; a click on the
                        // track still jumps there, as macOS sliders do.
                        grabOffset = sliderGrabOffset(start: gesture.startLocation.x, value: value,
                                                      inset: inset, width: width)
                        onEditing(true)
                    }
                    let fraction = sliderFraction(x: gesture.location.x, grabOffset: grabOffset,
                                                  inset: inset, width: width)
                    dragValue = fraction
                    onChange(fraction)
                }
                .onEnded { _ in
                    guard enabled, let current = dragValue else { return }
                    let steps: Float = NSEvent.modifierFlags.contains(.shift) ? 64 : 16
                    onChange((current * steps).rounded() / steps)
                    onEditing(false)
                    withAnimation(Motion.snap(reduceMotion)) { dragValue = nil }
                })
        }
        .frame(height: 34)
        .opacity(enabled ? 1 : 0.4)
        .animation(dragValue == nil ? Motion.snap(reduceMotion) : nil, value: value)
        .accessibilityElement()
        .accessibilityLabel(L10n.text("Output volume"))
        .accessibilityValue(muted ? L10n.text("Muted") : "\(Int((value * 100).rounded()))%")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: step(1)
            case .decrement: step(-1)
            @unknown default: break
            }
        }
        .focusable(enabled)
        .onMoveCommand { direction in
            switch direction {
            case .right, .up: step(1)
            case .left, .down: step(-1)
            @unknown default: break
            }
        }
    }

    private func step(_ direction: Float) {
        guard enabled else { return }
        let steps: Float = NSEvent.modifierFlags.contains(.shift) ? 64 : 16
        onChange(min(1, max(0, ((value * steps).rounded() + direction) / steps)))
    }
}

/// Music toggle: the speaker's waves retract and a slash draws in when muted.
private struct MuteToggle: View {
    let muted: Bool
    let level: Int
    let enabled: Bool
    let action: () -> Void

    private let look = Look()

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(muted ? red.opacity(0.16) : look.tileFill)
                SpeakerGlyph(level: level, muted: muted)
                    .foregroundStyle(muted ? red : Color.primary)
                    .frame(width: 20, height: 20)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(radius: 9, scale: 0.9))
        .disabled(!enabled)
        .help(L10n.text("Mute / Unmute"))
        // Read as a switch: "Mute, On" or "Mute, Off".
        .accessibilityLabel(L10n.text("Mute"))
        .accessibilityValue(muted ? L10n.text("On") : L10n.text("Off"))
        .animation(.easeOut(duration: 0.2), value: muted)
    }
}

private struct SpeakerGlyph: View {
    let level: Int
    let muted: Bool

    var body: some View {
        ZStack {
            SpeakerBody().fill()
            ForEach(1...3, id: \.self) { index in
                SpeakerWave(index: index)
                    .trim(from: 0, to: !muted && level >= index ? 1 : 0)
                    .stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                    .animation(.easeOut(duration: 0.24).delay(Double(index - 1) * 0.04), value: level)
                    .animation(.easeOut(duration: 0.24), value: muted)
            }
            SpeakerSlash()
                .trim(from: 0, to: muted ? 1 : 0)
                .stroke(style: StrokeStyle(lineWidth: 1.8, lineCap: .round))
                .animation(.easeOut(duration: 0.24).delay(muted ? 0.06 : 0), value: muted)
        }
    }
}

/// Shapes below are drawn on a 24×24 grid and scaled to their frame.
private struct SpeakerBody: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 24
        var path = Path()
        path.move(to: CGPoint(x: 4 * s, y: 9.5 * s))
        path.addLine(to: CGPoint(x: 7 * s, y: 9.5 * s))
        path.addLine(to: CGPoint(x: 11.5 * s, y: 5.7 * s))
        path.addLine(to: CGPoint(x: 11.5 * s, y: 18.3 * s))
        path.addLine(to: CGPoint(x: 7 * s, y: 14.5 * s))
        path.addLine(to: CGPoint(x: 4 * s, y: 14.5 * s))
        path.closeSubpath()
        return path
    }
}

private struct SpeakerWave: Shape {
    let index: Int

    func path(in rect: CGRect) -> Path {
        let s = rect.width / 24
        // start x, half chord, bulge control x (twice the sagitta of the circular arc)
        let (x, half, control): (CGFloat, CGFloat, CGFloat) = [
            (14.5, 2.4, 16.67), (16.8, 4.6, 20.79), (19.1, 6.8, 24.92)
        ][index - 1]
        var path = Path()
        path.move(to: CGPoint(x: x * s, y: (12 - half) * s))
        path.addQuadCurve(to: CGPoint(x: x * s, y: (12 + half) * s), control: CGPoint(x: control * s, y: 12 * s))
        return path
    }
}

private struct SpeakerSlash: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 24
        var path = Path()
        path.move(to: CGPoint(x: 3.5 * s, y: 3.5 * s))
        path.addLine(to: CGPoint(x: 20.5 * s, y: 20.5 * s))
        return path
    }
}

/// The menu bar icon's battery arc: 240° over the top, on the same 28×24 grid.
struct BatteryArc: Shape {
    var fraction: CGFloat

    var animatableData: CGFloat {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let scale = min(rect.width / 28, rect.height / 24)
        let origin = CGPoint(x: rect.midX - 14 * scale, y: rect.midY - 12 * scale)
        let clamped = max(0, min(1, fraction))
        var path = Path()
        guard clamped > 0 else { return path }
        let steps = max(2, Int(60 * clamped))
        for step in 0...steps {
            let angle = (150 + 240 * clamped * CGFloat(step) / CGFloat(steps)) * .pi / 180
            let point = CGPoint(x: origin.x + (14 + 10.2 * cos(angle)) * scale,
                                y: origin.y + (12 + 10.2 * sin(angle)) * scale)
            step == 0 ? path.move(to: point) : path.addLine(to: point)
        }
        return path
    }
}

private struct SignalBars: View {
    let bars: Int
    private let look = Look()

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<3, id: \.self) { index in
                RoundedRectangle(cornerRadius: 1)
                    .fill(index < bars ? Color.primary : Color.secondary.opacity(look.inactive(0.3)))
                    .frame(width: 3, height: [5, 9, 13][index])
            }
        }
        .animation(.easeOut(duration: 0.2), value: bars)
        .accessibilityHidden(true)
    }
}

/// Stat card digits: rolls on macOS 14 and later, cross-fades on macOS 13.
private struct RollingText: View {
    let text: String
    let value: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if #available(macOS 14.0, *) {
                Text(text).monospacedDigit().contentTransition(.numericText(value: value))
            } else {
                Text(text).monospacedDigit()
            }
        }
        .animation(Motion.spring(reduceMotion), value: text)
    }
}

/// Roll link: the label rolls up to a copy of itself on hover.
private struct RollLink: View {
    let title: String
    let action: () -> Void
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Reduce Motion keeps the label still instead of rolling it.
        let roll = hovering && !reduceMotion
        Button(action: action) {
            HStack(spacing: 4) {
                ZStack {
                    Text(title).offset(y: roll ? -17 : 0)
                    Text(title).offset(y: roll ? 0 : 17)
                }
                .frame(height: 17)
                .clipped()
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 9, weight: .semibold))
                    .offset(x: roll ? 2 : 0, y: roll ? -2 : 0)
            }
            .font(.callout)
            .foregroundStyle(Color.accentColor)
            // A taller target than the 17 pt label.
            .frame(minHeight: 24)
            .padding(.horizontal, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(radius: 5, scale: 0.98))
        .padding(.horizontal, -2)
        .onHover { inside in
            withAnimation(Motion.snap(reduceMotion)) { hovering = inside }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isLink)
        .accessibilityAction { action() }
    }
}

private struct ShortcutHint: View {
    let text: String
    private let look = Look()

    var body: some View {
        Text(text)
            .font(.subheadline)
            .padding(.horizontal, 5)
            .padding(.vertical, 1)
            .background(RoundedRectangle(cornerRadius: 4).fill(look.tileFill))
            .accessibilityHidden(true)
    }
}

/// Refreshing is synchronous, so the button refreshes at once and shows a check
/// for a moment. Pressing again during the check refreshes again.
private struct RefreshButton: View {
    let action: () -> Void
    @State private var done = false
    @State private var generation = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            action()
            generation += 1
            let current = generation
            withAnimation(Motion.snap(reduceMotion)) { done = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + PanelTiming.refreshCheck) {
                guard current == generation else { return }
                withAnimation(.easeOut(duration: 0.2)) { done = false }
            }
        } label: {
            HStack(spacing: 6) {
                ZStack {
                    if done {
                        Image(systemName: "checkmark")
                            .foregroundStyle(green)
                            .transition(reduceMotion ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .frame(width: 15, height: 15)
                Text(done ? L10n.text("Updated") : L10n.text("Refresh"))
                    .foregroundStyle(done ? green : Color.primary)
                ShortcutHint(text: "⌘R")
            }
            .font(.body.weight(.medium))
            .frame(maxWidth: .infinity)
            .frame(height: 36)
            .background(CardBackground(radius: 10))
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle(radius: 10, scale: 0.98))
        .keyboardShortcut("r", modifiers: .command)
        .accessibilityLabel(L10n.text("Refresh"))
    }
}

/// Hold button: quitting needs a short press, so a stray click cannot quit.
/// ⌘Q still quits immediately.
private struct HoldToQuitButton: View {
    let action: () -> Void
    @State private var progress: CGFloat = 0
    @State private var holding = false

    var body: some View {
        HStack(spacing: 6) {
            Text(holding ? L10n.text("Keep holding") : L10n.text("Hold to Quit"))
            ShortcutHint(text: "⌘Q")
        }
        .font(.body.weight(.medium))
        .foregroundStyle(holding ? red : Color.primary)
        .frame(maxWidth: .infinity)
        .frame(height: 36)
        .background(alignment: .leading) {
            GeometryReader { proxy in
                Rectangle().fill(red.opacity(0.16)).frame(width: proxy.size.width * progress)
            }
        }
        .background(CardBackground(radius: 10))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: PanelTiming.holdToQuit, maximumDistance: 40) {
            holding = false
            progress = 0
            action()
        } onPressingChanged: { pressing in
            holding = pressing
            // The fill is the timer itself, so it stays even with Reduce Motion.
            withAnimation(pressing ? .linear(duration: PanelTiming.holdToQuit) : .easeOut(duration: 0.25)) {
                progress = pressing ? 1 : 0
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.text("Quit DuoIcon"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { action() }
    }
}

// MARK: - Helpers

/// Offset to keep when a drag starts on the volume thumb (within 8 pt); zero when
/// it starts elsewhere on the track, which jumps to the pointer.
func sliderGrabOffset(start: CGFloat, value: Float, inset: CGFloat, width: CGFloat) -> CGFloat {
    let thumb = inset + width * CGFloat(max(0, min(1, value)))
    let offset = start - thumb
    return abs(offset) <= 8 ? offset : 0
}

func sliderFraction(x: CGFloat, grabOffset: CGFloat, inset: CGFloat, width: CGFloat) -> Float {
    Float(min(1, max(0, (x - grabOffset - inset) / max(1, width))))
}

func speakerLevel(volume: Float, muted: Bool) -> Int {
    muted || volume <= 0 ? 0 : volume <= 0.33 ? 1 : volume <= 0.66 ? 2 : 3
}

func speakerSymbol(volume: Float, muted: Bool) -> String {
    ["speaker.slash.fill", "speaker.wave.1.fill", "speaker.wave.2.fill", "speaker.wave.3.fill"][
        speakerLevel(volume: volume, muted: muted)]
}
