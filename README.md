# Restpad

A native macOS PS5 DualSense controller-to-desktop studio — rest your hands comfortably in your lap and drive global cursor movement, smooth scrolling, pinch zoom, and custom keyboard shortcuts over **USB or Bluetooth**.

原生 macOS PS5 DualSense 手柄桌面键鼠与通用快捷键控制台——双手自然垂放在扶手或腿上，通过 **USB 或蓝牙无线** 即可驱动全局光标、丝滑滚屏、无极缩放与任意键盘快捷键。

---

## Highlights · 核心能力

- **Background Kernel HID (`IOHIDManager`)**: Reads DualSense sticks, triggers, buttons, and touchpad directly at 120Hz across USB and Bluetooth regardless of the focused app.
  后台直读内核 HID，USB 与蓝牙无缝切换，不挑前台应用窗口，120Hz 实时响应。
- **In-Place Universal Shortcut Recording & 2-Stage Gears**: Click any physical control on the 3D stage to record mouse actions, modifier holds, double-tap `fn` / `⌥` / `⌘`, or system shortcuts (including `⌘Space`) across Base, Gear 1 (orange), and Gear 2 (violet) layers, plus configurable Gear scroll-stick modes (Trackpad Pinch Zoom / Scaled Scroll / `⌘ + Wheel`).
  画布就地录入任意鼠标动作、修饰键按住/连按与系统热键（支持 `⌘Space`），自带默认 / 一档 / 二档三层速度与滚屏杆模式。
- **Pure-White 3D Spatial Stage & 15 Built-In Skins**: Procedurally generated vector DualSense line-art with 3D pointer-tracking parallax, exact `3×3` planar homography hit-testing, 15 minimalist physics & game-realm stage skins, hot-reloaded custom W3C `.svg` themes under `Themes/`, and **`⌘\` Zen Mode**.
  纯程序矢量手柄线稿与 3D 视差舞台，内置 15 套物理与游境极简皮肤、支持 `Themes/` 目录热加载自定义 SVG 皮肤，以及 `⌘\` 一键清屏。
- **Bilingual UI (English / 中文)**: Automatically follows macOS language (Simplified/Traditional Chinese -> Chinese; all other languages -> English) and switches live in Settings.
  原生中英双语界面，默认跟随系统语言，并可在设置内随时切换。

---

## Build & Install · 构建与安装

Requires **macOS 14+** and **Swift 6** (Apple Silicon). Development builds (`dev.openadam.restpad.dev`) are isolated from the installed app (`dev.openadam.restpad`) and its `config.json`.

```sh
./scripts/check.sh                # Build, run unit checks, package dist/Restpad Dev.app & @2x screenshots
./scripts/build-app.sh            # Build isolated development app (dist/Restpad Dev.app)
./scripts/build-app.sh --install  # Atomically sign & install to ~/Applications/Restpad.app
```

---

## License & Trademark · 开源协议与商标声明

Licensed under the **Apache License, Version 2.0** (see [LICENSE](LICENSE) and [NOTICE](NOTICE)). Embedded UI icons use verbatim upstream Lucide `24×24` paths under the ISC License.

Restpad is an independent open-source project and is not affiliated with, endorsed by, or sponsored by Sony Interactive Entertainment Inc. "PlayStation", "PS5", and "DualSense" are trademarks or registered trademarks of Sony Interactive Entertainment Inc., referenced solely to describe hardware compatibility.
