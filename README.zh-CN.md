# Restpad

[English](README.md) | 简体中文

原生 macOS（**Swift 6 / SwiftUI，零第三方依赖**）PS5 DualSense 手柄桌面键鼠与通用快捷键控制台。双手自然垂放在扶手或腿上，通过 **USB 或蓝牙无线** 即可驱动全局光标、顺滑滚屏、双指缩放与三层自定义快捷键——面向 Apple Silicon 的现代化替代方案（替代老旧的 *Enjoyable*、*ControllerMate*、*Joystick Mapper*）。

<p align="center">
  <img src="docs/images/stage-wilderness-isolines.png" alt="Restpad 旷野等高 3D 手柄舞台" width="760" />
</p>

<details>
<summary>更多 @2x 实机界面（秘仪法阵皮肤与设置弹窗）</summary>

<p align="center">
  <img src="docs/images/stage-arcane-astrolabe.png" alt="Restpad 秘仪法阵五层舞台皮肤" width="760" />
</p>
<p align="center">
  <img src="docs/images/stage-settings-modal.png" alt="Restpad 中文设置弹窗" width="760" />
</p>

</details>

---

## 安装（macOS 14+，Apple Silicon）

### 方式一：Homebrew 一行安装（推荐）

```sh
brew install --cask tetracoralla/tap/restpad
```

### 方式二：下载预编译 Release（无需安装 Xcode）

从 [GitHub Releases](https://github.com/tetracoralla/restpad/releases/latest) 下载 `Restpad-v0.5.0-macos-arm64.zip`，解压后将 `Restpad.app` 拖入 `/Applications` 或 `~/Applications`。

*（预编译包采用 Ad-hoc 本地签名，未经过付费 Apple Developer 公证；若不走 Homebrew 手动解压后遇到系统拦截，可执行 `xattr -dr com.apple.quarantine /Applications/Restpad.app`，或在「系统设置 → 隐私与安全性」中放行一次。）*

### 方式三：从源码构建（Swift 6）

```sh
./scripts/check.sh                # 构建、跑完 800+ 项自检、打包 dist/Restpad Dev.app 与 @2x 截图验证
./scripts/build-app.sh --install  # 原子化签名并安装到 ~/Applications/Restpad.app
```

首次启动时按悬浮引导胶囊将 Restpad 拖入「辅助功能」列表授权即可使用。

---

## 核心能力

- **120Hz 后台内核 HID（`IOHIDManager`）与直连灯条反馈**：USB-C 与蓝牙无缝切换，不挑前台应用窗口；灯条直接走官方 HID 输出报告（USB `0x02` / 蓝牙 `0x31` + CRC-32），切到任何其他窗口也能实时随速度档位变色。
- **进游戏自动退避与单应用一键暂停**：进入 macOS 游戏、Steam 游戏或常见模拟器时自动松键、暂停桌面拦截并将灯条交还给游戏，切回桌面立即恢复；菜单栏支持一键「在此应用暂停 / 恢复控制」。
- **画布就地录键与两档提速层**：点击舞台上任意物理按键即可录入鼠标动作、修饰键按住、连按 `fn` / `⌥` / `⌘` 或系统拦截热键（完整支持 `⌘Space`），支持默认、一档（橙色 `L2`）与二档（紫色 `R2`）三层独立键位，并可为两档分别配置滚屏摇杆为**触控板双指缩放**、**倍率滚屏**或 **`⌘ + 滚轮`**。
- **纯白 3D 空间舞台与 15 套极简皮肤**：纯程序矢量 DualSense 线稿配合 3D 指针视差与精确 `3×3` 平面单应性热区命中，内置 15 套物理与游境皮肤（白室水波、磁力流场、星轨天球、折光棱镜、秘仪法阵、旷野等高 等），支持 **`⌘\` 一键清屏**。
- **原生中英双语**：默认跟随系统语言（简体/繁体中文走中文，其他语言自动走英文），可在设置里实时切换。

---

## 让你的 AI Agent 帮你画自定义皮肤

Restpad 支持热加载 `~/Library/Application Support/Restpad/Themes/<skin-id>/` 目录下的自定义 W3C `.svg` 皮肤。你可以直接把仓内皮肤技能装进 Claude Code、Codex、Antigravity 或任意支持 Agent Skills 的客户端：

```sh
npx skills add tetracoralla/restpad
```

也可以点击主界面右上角「衣服」外观按钮复制契约说明，直接让你的 Agent 按规范生成 `theme.json`、`backdrop.svg` 与 `halo.svg`。完整规范见 [`skills/restpad-theme-author/SKILL.md`](skills/restpad-theme-author/SKILL.md)。

---

## 开源协议与商标声明

本项目基于 **Apache License, Version 2.0** 开源（详见 [LICENSE](LICENSE) 与 [NOTICE](NOTICE)）。界面图标复用上游 Lucide 原始 `24×24` 矢量路径（ISC License）。

Restpad 为独立开源 macOS 工具，与 Sony Interactive Entertainment Inc. 无任何关联、背书或赞助关系；文中提及的 “PlayStation”、“PS5” 与 “DualSense” 均为 Sony Interactive Entertainment Inc. 商标，仅用于说明硬件兼容性。
