import AppKit
import RestpadCore
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var coordinator: DualSenseCoordinator
    var openMainWindow: () -> Void
    var openSettings: () -> Void
    var openBluetoothWizard: () -> Void

    private var lang: ResolvedLanguage {
        coordinator.config.language.resolved()
    }

    var body: some View {
        let activeControl = coordinator.config.interceptEnabled && coordinator.accessibilityTrusted

        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 7) {
                SpatialIcon(kind: .gamepad, size: 16, strokeWidth: 1.8)
                    .foregroundStyle(SpatialTheme.inkSecondary)
                Text("Restpad")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(SpatialTheme.ink)
                Spacer()
                HStack(spacing: 5) {
                    Circle()
                        .fill(coordinator.telemetry.connected ? SpatialTheme.emerald : SpatialTheme.amber)
                        .frame(width: 6, height: 6)
                    Text(coordinator.telemetry.connected
                        ? (coordinator.telemetry.transport == "Bluetooth" ? lang.pick("蓝牙无线", "Bluetooth") : "USB")
                        : lang.pick("未连接", "Idle"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(coordinator.telemetry.connected ? SpatialTheme.emerald : SpatialTheme.amber)
                }
            }

            Rectangle().fill(SpatialTheme.hairline).frame(height: 1)

            HStack(spacing: 8) {
                Text(lang.pick("手柄控制电脑", "Desktop Control"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(SpatialTheme.ink)
                if coordinator.config.interceptEnabled && !coordinator.accessibilityTrusted {
                    Text(lang.pick("待授权", "Locked"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(SpatialTheme.amber)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(SpatialTheme.amberSoft))
                }
                Spacer()
                SpatialSwitch(
                    isOn: $coordinator.config.interceptEnabled,
                    accent: activeControl ? SpatialTheme.cobalt : SpatialTheme.amber
                )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(SpatialTheme.cardSubtleFill))

            if !coordinator.accessibilityTrusted {
                SpatialPillButton(
                    title: lang.pick("拖拽授权以启用控制", "Grant Accessibility"),
                    icon: .shieldCheck,
                    accent: SpatialTheme.cobalt,
                    solid: true
                ) {
                    coordinator.requestAccessibilityPermission()
                }
            }

            HStack(spacing: 6) {
                SpatialPillButton(title: lang.pick("主界面", "Studio"), icon: .windowOpen, accent: SpatialTheme.cobalt, solid: true) {
                    openMainWindow()
                }
                Spacer(minLength: 8)
                menuBarIconButton(
                    icon: .sliders,
                    tooltip: lang.pick("设置  ⌘,", "Settings  ⌘,"),
                    action: openSettings
                )
                menuBarIconButton(
                    icon: .bluetooth,
                    tooltip: lang.pick("蓝牙无线连接  ⌘B", "Bluetooth Setup  ⌘B"),
                    action: openBluetoothWizard
                )
                menuBarIconButton(
                    icon: .power,
                    tint: SpatialTheme.coral,
                    tooltip: lang.pick("退出 Restpad", "Quit Restpad"),
                    anchor: .trailing
                ) {
                    NSApp.terminate(nil)
                }
            }
        }
        .padding(14)
        .frame(width: 332)
        .background(Color.white)
        .preferredColorScheme(.light)
        .environment(\.restpadLanguage, lang)
    }

    private func menuBarIconButton(
        icon: SpatialGlyphKind,
        tint: Color = SpatialTheme.inkSecondary,
        tooltip: String,
        anchor: HorizontalAlignment = .center,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            SpatialIcon(kind: icon, size: 14.5, strokeWidth: 1.8)
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(Circle().fill(SpatialTheme.cardSubtleFill))
                .overlay(Circle().strokeBorder(SpatialTheme.hairline, lineWidth: 0.9))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .spatialTooltip(tooltip, edge: .top, anchor: anchor)
    }
}
