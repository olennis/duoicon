# Changelog

## Unreleased

- Accessibility card: the first view shows only the reason with **Later** and **Allow Access**. If access is still missing about 5 seconds after asking, the card becomes a warning that reveals the remove-and-re-add steps, the Accessibility settings shortcut, and **Try Again**, instead of staying on "Waiting for permission…".
- The menu bar center symbol puts the low-battery warning first, then volume changes, a Wi-Fi disconnection, AirPods, and Wi-Fi. AirPods no longer hide a warning or a disconnection.
- Panel and island springs are critically damped, so nothing overshoots. Reduce Motion now gives short fades without scaling instead of instant jumps, and the menu bar symbol cross-fades in 120 ms.
- Card headers, network rows, links, the scan, refresh, and mute buttons, and the island show a pressed state as soon as they are pressed.
- **Refresh** updates at once and shows a check for 0.8 seconds, without the fake spinner or the lock against pressing again.
- Quitting from the panel needs a 0.6-second press instead of 1.1 seconds.
- Grabbing the volume thumb keeps it under the pointer instead of jumping the value; a click on the track still jumps there.
- Cards are nearly opaque on the panel material, and the island and panel cast shadows that match their size. Reduce Transparency and Increase Contrast make cards, tiles, and off ticks more opaque and add a visible card border. In the menu bar, Increase Contrast strengthens the off dots and the arc track.
- Panel text uses macOS text styles, and the volume and battery numbers share one size.
- The scan button and links have larger click targets.
- Near a screen edge, the panel grows out of the menu bar icon instead of its own center.
- After closing the panel with Esc or ⌘W, clicking the icon reopens it at once. Only an outside click still blocks the immediate reopen.
- With "Play feedback when volume is changed" on, the volume keys play the macOS feedback sound with the island.
- Removed unused strings ("Settings…", "Refreshing").
- New app icon: the menu bar glyph (battery arc, Wi-Fi fan, four volume dots) in white on a dark charcoal rounded square that follows the macOS icon grid. The 16 and 32 px sizes use simplified, heavier glyphs so they stay legible, and the favicon and README image use the same design. `swift scripts/render-app-icon.swift` regenerates `Assets/icon.svg`, `icon-source.png`, `AppIcon.icns`, and `favicon-source.svg`.
- A full battery on the power adapter reads `Charged` instead of `Not charging` in the panel, tooltip, and VoiceOver label.
- DuoIcon no longer shows the Accessibility system dialog at every launch. It asks only when you click **Allow Access** in the panel or the right-click menu item.
- The Accessibility card explains how to fix a stale entry after a rebuild (remove DuoIcon with −, add it again, relaunch) and links to Accessibility settings.
- The Wi-Fi network name is cached and re-read every 10 seconds while the panel is closed, and on every refresh while it is open. The menu bar icon is redrawn only when what it shows changes. This cuts the app's idle work.
- The slashed Wi-Fi and speaker symbols in the menu bar use a lighter weight so the slash stays legible at icon size.
- VoiceOver reads the menu bar item as "Muted" instead of "Volume 0%" while muted, and the mute button as "Mute, On/Off".
- `build-app.sh` replaces the previous app bundle and signs with the first Apple Development certificate in the keychain, so the Accessibility permission survives rebuilds. It falls back to ad-hoc signing with a warning when none is found, and `DUOICON_SIGN_IDENTITY` overrides the choice (`-` forces ad-hoc). Switching from an ad-hoc build needs one last remove-and-re-add in the Accessibility list.
- The Location permission text mentions the nearby network list. Korean wording for signal strength and secured networks is shorter and more natural, and the right-click menu item reads **Enable Volume HUD Below Icon…**.
- At 100% on the power adapter, the battery arc returns to the neutral color with the green plug dot. macOS keeps reporting charging while it finishes the charge, which kept the arc green.
- Clicking inside the panel no longer closes it, so cards can be expanded. The surface height was never reported, so every click counted as outside.
- The expanded Wi-Fi card lists nearby networks. Tap one to join it; a secured network the Mac has not joined before asks for its password inline. Listing networks needs Location access.
- The expanded battery card has a Low Power Mode switch. Changing it asks for an administrator password and applies to both battery and power adapter.
- Clicking the icon now opens a panel with volume, Wi-Fi, and battery cards in place of the menu. Cards expand for details, and transitions use springs that respect Reduce Motion.
- The volume slider has 16 notches and snaps to the nearest step on release.
- The volume key HUD is now a compact island below the icon that expands into the panel when clicked.
- Quitting from the panel needs a press (now 0.6 seconds); `⌘Q` and the right-click menu still quit at once.
- When Accessibility access is missing, the panel explains why it is needed before asking.
- DuoIcon now follows macOS language preferences, with English and Korean interfaces and English as the fallback. Per-app language settings take effect after relaunch.
- Menus, status messages, settings, tooltips, and accessibility text use the selected language.
- Built apps keep their translations when moved or installed on another Mac.
- The README is available in English and explains language selection.
