# Restpad

English | [简体中文](README.zh-CN.md)

Native macOS (**Swift 6 / SwiftUI, zero third-party dependencies**) PS5 DualSense controller-to-desktop studio. Rest your hands comfortably in your lap and drive global mouse cursor movement, smooth scrolling, pinch-to-zoom, and custom keyboard shortcuts over **USB or Bluetooth** — a modern Apple Silicon alternative to legacy Intel/32-bit mappers like *Enjoyable*, *ControllerMate*, and *Joystick Mapper*.

<p align="center">
  <img src="docs/images/stage-wilderness-isolines.png" alt="Restpad 3D DualSense spatial stage with Wilderness Atlas skin" width="760" />
</p>

<details>
<summary>More @2x screenshots (Arcane Astrolabe skin &amp; Settings modal)</summary>

<p align="center">
  <img src="docs/images/stage-arcane-astrolabe.png" alt="Restpad Arcane Astrolabe 5-layer stage skin" width="760" />
</p>
<p align="center">
  <img src="docs/images/stage-settings-modal-en.png" alt="Restpad Settings modal in English" width="760" />
</p>

</details>

---

## Install (macOS 14+, Apple Silicon)

### Option 1: Homebrew (Recommended)

```sh
brew install --cask tetracoralla/tap/restpad
```

### Option 2: Prebuilt Release (No Xcode Needed)

Download `Restpad-v0.5.0-macos-arm64.zip` from [GitHub Releases](https://github.com/tetracoralla/restpad/releases/latest), unzip it, and move `Restpad.app` into `/Applications` or `~/Applications`.

*(Prebuilt releases are ad-hoc signed rather than notarized with a paid Apple Developer certificate. If you unzip manually outside Homebrew and macOS Gatekeeper blocks first launch, run `xattr -dr com.apple.quarantine /Applications/Restpad.app` or allow it once in System Settings → Privacy & Security.)*

### Option 3: Build from Source (Swift 6)

```sh
./scripts/check.sh                # Build, run 800+ checks, package dist/Restpad Dev.app & @2x screenshots
./scripts/build-app.sh --install  # Atomically sign & install ~/Applications/Restpad.app
```

Grant **Accessibility** permission on first launch (Restpad guides you with a floating drag-and-drop capsule directly into System Settings).

---

## Highlights

- **120Hz Background Kernel HID (`IOHIDManager`) & Direct-HID Lightbar**: Reads DualSense sticks, triggers, buttons, and touchpad directly over USB-C and Bluetooth regardless of the focused app, while driving the DualSense lightbar over direct HID output reports (`0x02` USB / `0x31` Bluetooth + CRC-32) so Gear 1 / Gear 2 lightbar feedback stays live across every background window.
- **Zero-Config Auto-Yield in Games**: Automatically yields desktop interception and hands lightbar control cleanly to foreground macOS games (App Store / Steam / emulators), with 1-click **Pause Here / Allow Here** overrides right in the menu bar popover.
- **In-Place Universal Shortcut Recording & 2-Stage Gears**: Click any physical control on the 3D stage to record mouse buttons, modifier holds, double-tap `fn` / `⌥` / `⌘`, or system-intercepted shortcuts (including `⌘Space`) across Base, Gear 1 (orange `L2`), and Gear 2 (violet `R2`) layers. Configure each Gear's scroll stick independently as **Trackpad Pinch Zoom**, **Scaled Scroll**, or **`⌘ + Wheel`**.
- **Pure-White 3D Spatial Stage & 15 Built-In Skins**: Procedurally generated vector DualSense line-art with pointer-tracking 3D parallax, exact `3×3` planar homography hit-testing, 15 physics & game-realm skins (*Ripple*, *Dipole*, *Orbits*, *Prism*, *Arcana*, *Outlands*, and more), and **`⌘\` Zen Mode**.
- **Live Bilingual UI (English / 中文)**: Automatically follows macOS language (`zh*` / `yue*` → Chinese; all other languages → English) and switches live in Settings.

---

## Design Custom Skins with Your AI Agent

Restpad hot-reloads custom W3C `.svg` themes from `~/Library/Application Support/Restpad/Themes/<skin-id>/`. You can install the bundled authoring skill directly into Claude Code, Codex, Antigravity, or any Agent Skills client:

```sh
npx skills add tetracoralla/restpad
```

Or click the top-right **shirt icon** in Restpad and copy the built-in spec to ask your own AI agent to craft a new minimalist `backdrop.svg` + `halo.svg` skin. See [`skills/restpad-theme-author/SKILL.md`](skills/restpad-theme-author/SKILL.md) for the exact contract.

---

## License & Trademark

Licensed under the **Apache License, Version 2.0** (see [LICENSE](LICENSE) and [NOTICE](NOTICE)). Embedded UI icons use verbatim upstream Lucide `24×24` paths under the ISC License.

Restpad is an independent open-source project and is not affiliated with, endorsed by, or sponsored by Sony Interactive Entertainment Inc. "PlayStation", "PS5", and "DualSense" are trademarks or registered trademarks of Sony Interactive Entertainment Inc., referenced solely to describe hardware compatibility.
