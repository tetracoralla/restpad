import AppKit
import Combine
import RestpadCore
import SwiftUI

@MainActor
private final class RestpadAppDelegate: NSObject, NSApplicationDelegate {
    var openMainWindow: (() -> Void)?
    var suppressInitialWindow = CommandLine.arguments.contains("--background")
    private let dragPanel = AccessibilityDragPanelController()
    private var cancellables: Set<AnyCancellable> = []

    func bind(coordinator: DualSenseCoordinator) {
        guard cancellables.isEmpty else { return }
        Publishers.CombineLatest(
            coordinator.$isAccessibilityDragGuideVisible,
            coordinator.$accessibilityTrusted
        )
        .receive(on: RunLoop.main)
        .sink { [weak self, weak coordinator] visible, trusted in
            guard let self, let coordinator else { return }
            self.dragPanel.sync(visible: visible, trusted: trusted, coordinator: coordinator)
        }
        .store(in: &cancellables)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let iconImg = NSImage(contentsOf: iconURL) {
            NSApplication.shared.applicationIconImage = iconImg
        }

        guard suppressInitialWindow else { return }
        for window in NSApp.windows where window.identifier?.rawValue == "main" || window.title == "Restpad" {
            window.orderOut(nil)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        suppressInitialWindow = false
        if !hasVisibleWindows {
            openMainWindow?()
        }
        return false
    }
}

@main
struct RestpadApp: App {
    @NSApplicationDelegateAdaptor(RestpadAppDelegate.self) private var delegate
    @Environment(\.openWindow) private var openWindow
    @StateObject private var coordinator: DualSenseCoordinator
    @State private var presentation = CockpitPresentation()

    init() {
        if ScreenshotHarness.runIfRequested() {
            exit(0)
        }
        _coordinator = StateObject(wrappedValue: DualSenseCoordinator())
    }

    var body: some Scene {
        Window("Restpad", id: "main") {
            CockpitWindowView(coordinator: coordinator, presentation: presentation)
            .onAppear {
                delegate.bind(coordinator: coordinator)
                delegate.openMainWindow = {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }
                if delegate.suppressInitialWindow {
                    delegate.suppressInitialWindow = false
                    DispatchQueue.main.async {
                        for window in NSApp.windows where window.title == "Restpad" {
                            window.orderOut(nil)
                        }
                    }
                }
            }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1060, height: 680)
        .windowResizability(.contentMinSize)
        .commands {
            let lang = coordinator.config.language.resolved()
            CommandMenu(lang.pick("控制", "Control")) {
                Button(coordinator.config.interceptEnabled
                    ? lang.pick("暂停手柄控制", "Pause Controller")
                    : lang.pick("恢复手柄控制", "Resume Controller")) {
                    coordinator.config.interceptEnabled.toggle()
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])

                Divider()

                Button(lang.pick("全部键位", "Keymap Overview")) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        presentation.modal = .settings(initialTab: .keymap)
                    }
                }
                .keyboardShortcut("k", modifiers: .command)

                Button(lang.pick("蓝牙无线连接", "Bluetooth Setup")) {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.88)) {
                        presentation.modal = .bluetooth
                    }
                }
                .keyboardShortcut("b", modifiers: .command)

                Divider()

                Button(coordinator.config.hudClearedZenMode
                    ? lang.pick("恢复悬浮控件", "Restore Controls")
                    : lang.pick("一键清屏", "Hide Controls")) {
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.86)) {
                        presentation.dismissPopovers()
                        coordinator.config.hudClearedZenMode.toggle()
                    }
                }
                .keyboardShortcut("\\", modifiers: .command)
            }
        }

        MenuBarExtra {
            MenuBarPopoverView(
                coordinator: coordinator,
                openMainWindow: {
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                },
                openSettings: {
                    presentation.modal = .settings(initialTab: .calibration)
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                },
                openBluetoothWizard: {
                    presentation.modal = .bluetooth
                    NSApp.activate(ignoringOtherApps: true)
                    openWindow(id: "main")
                }
            )
            .onAppear {
                delegate.bind(coordinator: coordinator)
            }
        } label: {
            HStack(spacing: 4) {
                SpatialIcon(kind: .gamepad, size: 16, strokeWidth: 1.85)
                if !coordinator.isEffectiveInterceptEnabled {
                    Text("II")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                }
            }
            .accessibilityLabel("Restpad")
        }
        .menuBarExtraStyle(.window)
    }
}
