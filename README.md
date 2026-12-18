# DuoIcon

<p align="center">
  <img src="Assets/icon.svg" width="160" alt="DuoIcon icon">
</p>

A macOS menu bar app that shows battery, Wi-Fi, and volume status in a single icon.

## Features

- Top arc shows the battery level
- The arc turns red at 10% battery or below
- A green dot appears at the right end of the arc while the power adapter is connected
- The macOS Wi-Fi symbol sits in the center, changes across 3 levels with signal strength, and shows a slash when disconnected
- Four dots at the bottom show the volume in 25% steps, and all turn off when muted
- Clicking the icon opens a panel with volume, Wi-Fi, and battery cards
- Pressing a volume key shows a compact volume island right below the app icon; clicking it expands into the full panel
- Shortcuts to the Battery, Wi-Fi, Sound, and Accessibility panes of System Settings
- The panel shows the name of the connected Wi-Fi network (requires the macOS Location Services permission)
- The expanded Wi-Fi card lists nearby networks and joins one when you tap it
- The expanded battery card has a Low Power Mode switch

## Status display

| Area | State | How it is shown |
| --- | --- | --- |
| Top arc | Battery | Fills from the left in proportion to the charge level |
| Top arc | 10% or below | Red |
| Right end of the arc | Power connected | Green dot |
| Center | Wi-Fi connected | `wifi` system symbol, 1–3 levels by signal strength (outer arcs are dimmed at weaker levels) |
| Center | Wi-Fi disconnected | `wifi.slash` system symbol |
| Center | Volume changed | Speaker system symbol for 2 seconds |
| Center | Battery drops to 10% or below | Red battery symbol for 3 seconds |
| Center | AirPods are the current output | `airpods` system symbol while they stay connected, unless a warning or volume change takes the center |
| Bottom dots | Volume | 0–4 dots, in 25% steps |

The center symbol shows, in order of priority: the low-battery warning, a volume change, a Wi-Fi disconnection, the AirPods output, then Wi-Fi. It cross-fades over 180 ms, or 120 ms when macOS **Reduce Motion** is enabled. With **Increase Contrast**, the off volume dots and the arc track are drawn more strongly. Wi-Fi signal strength is based on RSSI: level 3 at -60 dBm or above, level 2 at -72 dBm or above, and level 1 below that, with a 3 dB margin so it does not flicker at the boundaries. A Wi-Fi disconnection is only reflected once it has lasted at least 1 second, to avoid flicker from transient lookup failures.

## Panel

Clicking the icon opens a panel below it. Right-clicking (or Control-clicking) shows a short menu with **Refresh** and **Quit DuoIcon** instead.

- **Volume**: mute button and a notched slider. Dragging follows the pointer; releasing snaps to the nearest `1/16` (`1/64` with `Shift`). Arrow keys work when the slider has focus.
- **Wi-Fi**: network name, signal level, and a shortcut to Wi-Fi settings. Expanded, it lists nearby networks; tap one to join it. A secured network the Mac has not joined before asks for its password inline. Listing networks needs Location access.
- **Battery**: charge level on the same arc as the menu bar icon, power source, charging state (`Charging`, `Charged` when full on the power adapter, or `Not charging`), a Low Power Mode switch, and a shortcut to Battery settings. Changing Low Power Mode asks for an administrator password.
- Each card expands to show details. One card is open at a time.
- **Refresh** (`⌘R`) re-reads every status. **Quit** needs a 0.6-second press so a stray click cannot quit; `⌘Q` quits at once.
- The panel closes on a click outside it, `Esc`, `⌘W`, or another click on the icon.
- Transitions use critically damped springs (no overshoot) and grow out of the menu bar icon, also near a screen edge. With macOS **Reduce Motion**, they become short fades without scaling or sliding.
- Buttons respond as soon as they are pressed. **Refresh** updates at once and shows a check briefly, and can be pressed again right away.
- With **Reduce Transparency** or **Increase Contrast**, cards, tiles, and off ticks get more opaque and card edges get a visible border.
- While Accessibility access is missing, the panel shows a short card explaining what the volume HUD needs, with **Allow Access** and **Later**. DuoIcon never asks for the permission on its own at launch; only **Allow Access** (or **Enable Volume HUD Below Icon…** in the right-click menu) shows the system dialog. If access still is not granted about 5 seconds after asking, the card turns into a warning with the fix for a stale entry (see [After rebuilding](#after-rebuilding)), a shortcut to Accessibility settings, and **Try Again**.

## Volume key HUD

Pressing the volume or mute keys shows a compact volume island below the DuoIcon icon instead of the default macOS HUD. Clicking the island expands it into the full panel. If the panel is already open, its slider updates instead.

- Normal step: `1/16`
- `Option + Shift` step: `1/64`
- `Option + volume key`: keeps the macOS shortcut that opens Sound settings
- Closes automatically 2.5 seconds after the last interaction
- Stays open while the pointer is over it
- Plays the macOS volume feedback sound when **Play feedback when volume is changed** is on in Sound settings, because DuoIcon consumes the key

The Accessibility permission is required to intercept the volume keys and keep the default macOS HUD from appearing alongside it.

1. Launch the app, open the panel, and click **Allow Access** in the Accessibility card.
2. Go to **System Settings → Privacy & Security → Accessibility** (if access does not arrive, the card's **Open Accessibility Settings** link goes there).
3. Allow **DuoIcon**.

Without the permission, or when the current output device does not support software volume control, the volume keys keep their default macOS behavior.

### After rebuilding

When the app is signed ad-hoc (no Apple Development certificate on the Mac, or `DUOICON_SIGN_IDENTITY=-`), macOS ties the Accessibility permission to that exact build. After a rebuild, DuoIcon can still look allowed in the list while the volume HUD does not work. The same happens once when the signature changes from ad-hoc to a certificate. Turning the switch off and on again is not enough:

1. In **System Settings → Privacy & Security → Accessibility**, select **DuoIcon** and remove it with **−**.
2. Add the app again with **+** and turn it on.
3. Quit and relaunch DuoIcon.

A certificate-signed build (the default when an Apple Development certificate is available, see [Signing](#signing)) keeps the permission across rebuilds.

## Requirements

- macOS 13 Ventura or later
- Apple Silicon or Intel Mac
- Xcode Command Line Tools or Xcode, when building from source

## Build and run

```bash
git clone https://github.com/olennis/duoicon.git
cd duoicon
sh build-app.sh
open "dist/DuoIcon.app"
```

The app runs only in the menu bar, with no Dock icon. To quit, hold **Hold to Quit** in the panel, press `⌘Q` while the panel is open, or right-click the icon and choose **Quit DuoIcon**.

`build-app.sh` builds the release binary and the app icon, replaces any previous `dist/DuoIcon.app`, then signs the app locally. Distributing it to other users requires Apple Developer ID signing and notarization.

### Signing

`build-app.sh` picks the signing identity in this order:

1. `DUOICON_SIGN_IDENTITY`, if set: a name or SHA-1 hash from `security find-identity -v -p codesigning`. Use `-` to force ad-hoc signing.
2. The first **Apple Development** certificate in your keychain, found automatically.
3. Ad-hoc signing, with a warning, when no Apple Development certificate is found.

With a certificate, macOS keeps the Accessibility permission across rebuilds. With ad-hoc signing, the permission has to be granted again after every rebuild (see [After rebuilding](#after-rebuilding)). The script never prints the identity name, because it contains the account email. The first time you sign with a certificate after ad-hoc builds, remove and re-add DuoIcon in the Accessibility list once. The first signing may also ask for keychain access to the certificate's private key; choose **Always Allow** to avoid the prompt on later builds.

```bash
sh build-app.sh                              # Apple Development certificate if available, else ad-hoc
DUOICON_SIGN_IDENTITY=- sh build-app.sh      # force ad-hoc
```

## Testing

```bash
swift run DuoIcon --self-test
```

It checks the following:

- Volume 25% boundary values
- Battery low-power and charging colors
- Battery state text, including `Charged` for a full battery on the power adapter
- Wi-Fi name caching between reads
- Menu bar icon redraws only when what it shows changes
- Center symbol priority (warnings over AirPods) and slashed-symbol weight
- Accessibility request turning into a warning after 5 seconds
- Panel scale anchor near screen edges and the reopen guard
- Springs, press timing, contrast and transparency settings, slider grab offset, volume feedback setting
- Center notification duration and priority
- Interruptible symbol transitions and Reduce Motion
- Wi-Fi signal strength levels and the boundary margin (3 dB)
- Wi-Fi status stabilization
- Panel position, including screen edges
- Panel state: slider readings ignored while dragging, no redraw for identical readings, Accessibility card visibility
- Panel and island rendering

The rendered results are written to `/tmp/duoicon-icons.png`, `/tmp/duoicon-panel.png`, `/tmp/duoicon-panel-dark.png`, `/tmp/duoicon-panel-low.png`, and `/tmp/duoicon-island.png`.

## Icon resources

<p align="center">
  <img src="Assets/favicon.png" width="64" alt="DuoIcon favicon">
</p>

- `Assets/icon-source.png`: source image for the macOS app icon
- `Assets/AppIcon.icns`: the macOS icon included in the app bundle
- `Assets/favicon-source.svg`: square favicon source with equal left and right margins
- `Assets/favicon.png`: 32×32 PNG favicon on a white background
- `Assets/favicon.ico`: 32×32 ICO favicon on a white background

To regenerate the favicons, build the release executable and then run:

```bash
sh build-icons.sh
```

Running `build-app.sh` also regenerates the favicons automatically.

## Project structure

```text
duoicon/
├── Assets/                  # App icon and favicon sources/outputs
├── Sources/DuoIcon/
│   ├── main.swift           # Status readers, app controller, dynamic menu bar icon
│   ├── StatusPanel.swift    # Panel window: placement, opening, closing, island lifetime
│   ├── PanelModel.swift     # Panel display state and actions
│   ├── PanelView.swift      # SwiftUI panel, island, and controls
│   ├── VolumeKeyMonitor.swift # Volume key detection
│   ├── WiFiNetworks.swift   # Nearby Wi-Fi networks, joining, Low Power Mode
│   ├── Localization.swift   # macOS language selection and string lookup
│   └── Resources/          # English/Korean strings and icon references
├── scripts/
│   └── check-localization.py # Translation and language-selection checks
├── Info.plist
├── Package.swift
├── build-app.sh
└── build-icons.sh
```

## Known limitations

- The Wi-Fi status reflects whether the Mac is connected to a network, not whether the internet is reachable.
- The connected Wi-Fi name and the list of nearby networks are shown only if you allow the macOS Location Services permission. Without it, the panel shows just `Connected`, and the permission is requested the first time you open the panel. DuoIcon never looks up location coordinates.
- The network name is re-read every 10 seconds while the panel is closed (and on every refresh while it is open), so the tooltip can show a previous name for a few seconds after switching networks.
- Changing Low Power Mode asks for an administrator password each time.
- Some external audio devices do not expose a system volume property, so the volume may show as 0% or the slider may be disabled.
- On a Mac without a battery, the battery arc is shown as inactive.

## License

Until a separate license is added, all rights are reserved by the repository owner.

## Interface language

The app follows your Mac’s preferred language and supports English and Korean. Other languages fall back to English. You can also choose a language for this app in **System Settings → General → Language & Region → Applications**. Relaunch the app after changing its language.

To verify the localization resources and language selection after a release build:

```sh
python3 scripts/check-localization.py
```

See [CHANGELOG.md](CHANGELOG.md) for changes.
