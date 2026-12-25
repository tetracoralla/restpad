import AppKit
import RestpadCore
import SwiftUI

@MainActor
enum ScreenshotHarness {
    static func runIfRequested() -> Bool {
        let args = CommandLine.arguments
        guard let idx = args.firstIndex(of: "--render-screenshots"), idx + 1 < args.count else {
            return false
        }

        let outDir = URL(fileURLWithPath: args[idx + 1], isDirectory: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let demoTelemetry = LiveTelemetrySnapshot(
            connected: true,
            controllerName: "DualSense Wireless Controller",
            transport: "USB",
            leftStick: CGPoint(x: 0.36, y: 0.25),
            rightStick: .zero,
            l2Value: 0.0,
            r2Value: 0.0,
            touchpadActive: false,
            touchpadPoint: .zero,
            pressedInputs: [],
            sniperMultiplier: 1.0
        )
        let demoBluetooth = BluetoothStatusSnapshot(
            bluetoothPoweredOn: true,
            pairedControllerName: "DualSense Wireless Controller",
            pairedControllerAddress: "AA-BB-CC-00-11-22",
            isBluetoothConnected: false,
            isUSBConnected: true,
            phase: .usbPluggedKnownPaired,
            detailText: "已检测到本机配对记录"
        )

        let store = DualSenseCoordinator(
            demoConfig: RestpadConfig(),
            demoTelemetry: demoTelemetry,
            demoBluetooth: demoBluetooth,
            demoTrusted: true
        )

        renderRetina2x(
            view: CockpitWindowView(coordinator: store)
                .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-minimal.png")
        )

        var rippleConfig = RestpadConfig()
        rippleConfig.stageThemeID = StageThemePreset.constructRipple.rawValue
        let rippleStore = DualSenseCoordinator(
            demoConfig: rippleConfig,
            demoTelemetry: demoTelemetry,
            demoBluetooth: demoBluetooth,
            demoTrusted: true
        )
        let fixedRippleNow: TimeInterval = 100.0
        let sampleRipples: [StageRipple] = [
            StageRipple(
                origin: UnitPoint(x: 0.50, y: 0.49),
                startTime: fixedRippleNow - 0.54,
                duration: 2.35,
                tintLayer: nil
            ),
        ]
        renderRetina2x(
            view: CockpitWindowView(
                coordinator: rippleStore,
                demoRipples: sampleRipples,
                demoRippleTime: fixedRippleNow
            )
            .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-construct-ripple.png")
        )

        var sketchConfig = RestpadConfig()
        sketchConfig.stageThemeID = StageThemePreset.floatingSketch.rawValue
        let sketchStore = DualSenseCoordinator(
            demoConfig: sketchConfig,
            demoTelemetry: demoTelemetry,
            demoBluetooth: demoBluetooth,
            demoTrusted: true
        )
        renderRetina2x(
            view: CockpitWindowView(coordinator: sketchStore)
                .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-floating-sketch.png")
        )

        renderRetina2x(
            view: CockpitWindowView(
                coordinator: sketchStore,
                demoParallaxOffset: CGPoint(x: 0.85, y: -0.65)
            )
            .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-floating-sketch-tilted.png")
        )

        var sunsetConfig = RestpadConfig()
        sunsetConfig.stageThemeID = StageThemePreset.sunsetHorizon.rawValue
        let sunsetStore = DualSenseCoordinator(
            demoConfig: sunsetConfig,
            demoTelemetry: demoTelemetry,
            demoBluetooth: demoBluetooth,
            demoTrusted: true
        )
        renderRetina2x(
            view: CockpitWindowView(
                coordinator: sunsetStore,
                presentation: .init(feelExpanded: true),
                demoParallaxOffset: CGPoint(x: -0.78, y: 0.52)
            )
            .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-sunset-horizon.png")
        )

        let extraSkins: [(StageThemePreset, String, CGPoint)] = [
            (.vernier, "stage-vernier.png", CGPoint(x: 0.80, y: -0.42)),
            (.magneticField, "stage-magnetic-field.png", CGPoint(x: 0.72, y: -0.48)),
            (.celestialAstrolabe, "stage-celestial-astrolabe.png", CGPoint(x: -0.75, y: -0.52)),
            (.aeroContours, "stage-aero-contours.png", CGPoint(x: 0.68, y: 0.46)),
            (.causticPrism, "stage-caustic-prism.png", CGPoint(x: -0.70, y: -0.45)),
            (.lissajousHarmonic, "stage-lissajous-harmonic.png", CGPoint(x: 0.74, y: -0.46)),
            (.ballisticReticle, "stage-ballistic-reticle.png", CGPoint(x: -0.66, y: -0.38)),
            (.spiritHorizon, "stage-spirit-horizon.png", CGPoint(x: 0.76, y: -0.44)),
            (.arcaneAstrolabe, "stage-arcane-astrolabe.png", CGPoint(x: -0.68, y: -0.50)),
            (.trilaneManifold, "stage-trilane-manifold.png", CGPoint(x: 0.70, y: -0.46)),
            (.hexFrontier, "stage-hex-frontier.png", CGPoint(x: -0.72, y: 0.44)),
            (.wildernessIsolines, "stage-wilderness-isolines.png", CGPoint(x: 0.68, y: 0.42)),
        ]
        for (preset, filename, tilt) in extraSkins {
            var cfg = RestpadConfig()
            cfg.stageThemeID = preset.rawValue
            let skinStore = DualSenseCoordinator(
                demoConfig: cfg,
                demoTelemetry: demoTelemetry,
                demoBluetooth: demoBluetooth,
                demoTrusted: true
            )
            renderRetina2x(
                view: CockpitWindowView(coordinator: skinStore, demoParallaxOffset: tilt)
                    .frame(width: 1060, height: 680),
                size: CGSize(width: 1060, height: 680),
                to: outDir.appendingPathComponent(filename)
            )
        }

        var galleryCfg = RestpadConfig()
        galleryCfg.stageThemeID = StageThemePreset.ballisticReticle.rawValue
        let galleryStore = DualSenseCoordinator(
            demoConfig: galleryCfg,
            demoTelemetry: demoTelemetry,
            demoBluetooth: demoBluetooth,
            demoTrusted: true
        )
        renderRetina2x(
            view: CockpitWindowView(
                coordinator: galleryStore,
                presentation: .init(galleryExpanded: true),
                demoParallaxOffset: CGPoint(x: -0.62, y: -0.36)
            )
            .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-gallery-strip.png")
        )

        let gear1Telemetry = LiveTelemetrySnapshot(
            connected: true,
            controllerName: "DualSense Wireless Controller",
            transport: "USB",
            leftStick: CGPoint(x: 0.36, y: 0.25),
            rightStick: .zero,
            l2Value: 1.0,
            r2Value: 0.0,
            touchpadActive: false,
            touchpadPoint: .zero,
            pressedInputs: [.l2Press],
            sniperMultiplier: 2.20,
            activeModifierLayer: .chord
        )
        let gear1Store = DualSenseCoordinator(
            demoConfig: RestpadConfig(),
            demoTelemetry: gear1Telemetry,
            demoBluetooth: demoBluetooth,
            demoTrusted: true
        )
        renderRetina2x(
            view: CockpitWindowView(coordinator: gear1Store)
                .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-gear-whisper.png")
        )

        renderRetina2x(
            view: CockpitWindowView(coordinator: store, presentation: .init(recordingInput: .r1))
                .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-key-popover.png")
        )

        renderRetina2x(
            view: CockpitWindowView(coordinator: store, presentation: .init(modal: .settings(initialTab: .calibration)))
                .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-settings-modal.png")
        )

        renderRetina2x(
            view: CockpitWindowView(coordinator: store, presentation: .init(modal: .settings(initialTab: .keymap)))
                .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-keymap-modal.png")
        )

        var enConfig = RestpadConfig()
        enConfig.language = .en
        enConfig.stageThemeID = StageThemePreset.wildernessIsolines.rawValue
        let enStore = DualSenseCoordinator(
            demoConfig: enConfig,
            demoTelemetry: demoTelemetry,
            demoBluetooth: demoBluetooth,
            demoTrusted: true
        )
        renderRetina2x(
            view: CockpitWindowView(coordinator: enStore, presentation: .init(modal: .settings(initialTab: .calibration)))
                .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-settings-modal-en.png")
        )
        renderRetina2x(
            view: CockpitWindowView(coordinator: enStore, presentation: .init(recordingInput: .touchpadPress))
                .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-key-popover-en.png")
        )
        renderRetina2x(
            view: CockpitWindowView(
                coordinator: enStore,
                presentation: .init(galleryExpanded: true),
                demoParallaxOffset: CGPoint(x: -0.58, y: -0.34)
            )
            .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-gallery-strip-en.png")
        )

        let standbyBluetooth = BluetoothStatusSnapshot(
            bluetoothPoweredOn: true,
            pairedControllerName: nil,
            pairedControllerAddress: nil,
            isBluetoothConnected: false,
            isUSBConnected: false,
            phase: .standbyUnplugged,
            detailText: "同时按住左上角 Create + 中间 PS 键 3 秒进入蓝灯双闪配对"
        )
        let standbyStore = DualSenseCoordinator(
            demoConfig: RestpadConfig(),
            demoTelemetry: LiveTelemetrySnapshot(connected: false, transport: "STANDBY"),
            demoBluetooth: standbyBluetooth,
            demoTrusted: true
        )
        renderRetina2x(
            view: CockpitWindowView(coordinator: standbyStore, presentation: .init(modal: .bluetooth))
                .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-bluetooth-modal.png")
        )

        renderRetina2x(
            view: MenuBarPopoverView(
                coordinator: store,
                openMainWindow: {},
                openSettings: {},
                openBluetoothWizard: {}
            )
            .padding(16)
            .background(Color(red: 0.945, green: 0.960, blue: 0.980)),
            size: CGSize(width: 364, height: 196),
            to: outDir.appendingPathComponent("menubar-popover.png")
        )

        let untrustedStore = DualSenseCoordinator(
            demoConfig: RestpadConfig(),
            demoTelemetry: demoTelemetry,
            demoBluetooth: demoBluetooth,
            demoTrusted: false
        )

        renderRetina2x(
            view: ZStack {
                CockpitWindowView(coordinator: untrustedStore, presentation: .init(modal: nil))
                    .blur(radius: 8)
                FrostedModalBackdrop(onDismiss: {}) {
                    AccessibilityPromptModalView(coordinator: untrustedStore, animateMotion: false, onDismiss: {})
                }
            }
            .frame(width: 1060, height: 680),
            size: CGSize(width: 1060, height: 680),
            to: outDir.appendingPathComponent("stage-accessibility-modal.png")
        )

        renderRetina2x(
            view: HStack(spacing: 24) {
                AccessibilityDragCapsuleView(
                    coordinator: untrustedStore,
                    animateMotion: false,
                    onReopenSettings: {},
                    onClose: {}
                )
                AccessibilityDragCapsuleView(
                    coordinator: store,
                    animateMotion: false,
                    onReopenSettings: {},
                    onClose: {}
                )
            }
            .padding(32)
            .background(Color(red: 0.945, green: 0.960, blue: 0.980)),
            size: CGSize(width: 720, height: 280),
            to: outDir.appendingPathComponent("floating-drag-capsule.png")
        )

        // Render 400%-scale detail inspection sheet: proportional Lucide top-right icons,
        // dent-free D-pad with contour highlight, L1/L2 shoulder contour highlights, and authentic PS emblem.
        renderRetina2x(
            view: VStack(spacing: 18) {
                HStack(spacing: 96) {
                    FloatingHUDCard(cornerRadius: 20) {
                        HStack(spacing: 6) {
                            SpatialPillButton(title: "USB", icon: .usb, accent: SpatialTheme.ink) {}
                            Rectangle().fill(SpatialTheme.hairline).frame(width: 1, height: 14)
                            SpatialIcon(kind: .shirt, size: 15, strokeWidth: 1.75)
                                .foregroundStyle(SpatialTheme.inkSecondary)
                                .frame(width: 28, height: 28)
                            Rectangle().fill(SpatialTheme.hairline).frame(width: 1, height: 14)
                            SpatialIcon(kind: .sliders, size: 15, strokeWidth: 1.75)
                                .foregroundStyle(SpatialTheme.inkSecondary)
                                .frame(width: 28, height: 28)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                    }
                    .scaleEffect(1.45)

                    SpatialPillButton(
                        title: "恢复",
                        icon: .eyeOn,
                        trailingShortcut: "⌘\\",
                        accent: SpatialTheme.inkSecondary
                    ) {}
                    .scaleEffect(1.45)
                }
                .frame(height: 68)

                HStack(spacing: 18) {
                    // 1. D-Pad Contour Highlight Closeup (dpadRight selected)
                    ZStack {
                        Color.white
                        DualSenseStageView(
                            telemetry: LiveTelemetrySnapshot(connected: true, transport: "USB"),
                            config: RestpadConfig(),
                            selectedInput: .dpadRight,
                            interactive: false,
                            enableParallax: false
                        )
                        .frame(width: 923, height: 633)
                        .offset(x: 923 * 0.5 - 191, y: 633 * 0.5 - 193)
                    }
                    .frame(width: 210, height: 200)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(SpatialTheme.hairline, lineWidth: 1))

                    // 2. Shoulder L2 + L1 Distinct Contour Highlights Closeup
                    ZStack {
                        Color.white
                        DualSenseStageView(
                            telemetry: LiveTelemetrySnapshot(connected: true, transport: "USB", pressedInputs: [.l2Press]),
                            config: RestpadConfig(),
                            selectedInput: .l1,
                            interactive: false,
                            enableParallax: false
                        )
                        .frame(width: 923, height: 633)
                        .offset(x: 923 * 0.5 - 191, y: 633 * 0.5 - 66)
                    }
                    .frame(width: 210, height: 200)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(SpatialTheme.hairline, lineWidth: 1))

                    // 3. Touchpad Upper-Right Corner + Options + R1/R2 Collar 400% Closeup
                    ZStack {
                        Color.white
                        DualSenseStageView(
                            telemetry: LiveTelemetrySnapshot(connected: true, transport: "USB"),
                            config: RestpadConfig(),
                            selectedInput: .touchpadPress,
                            interactive: false,
                            enableParallax: false
                        )
                        .frame(width: 923, height: 633)
                        .offset(x: 923 * 0.5 - 634, y: 633 * 0.5 - 88)
                    }
                    .frame(width: 210, height: 200)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(SpatialTheme.hairline, lineWidth: 1))

                    // 4. Center Stage Emblem & Contour Highlight Closeup
                    ZStack {
                        Color.white
                        DualSenseStageView(
                            telemetry: LiveTelemetrySnapshot(connected: true, transport: "USB"),
                            config: RestpadConfig(),
                            selectedInput: .ps,
                            interactive: false,
                            enableParallax: false
                        )
                        .frame(width: 923, height: 633)
                        .offset(x: 923 * 0.5 - 461.5, y: 633 * 0.5 - 310)
                    }
                    .frame(width: 210, height: 200)
                    .clipped()
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(SpatialTheme.hairline, lineWidth: 1))
                }
            }
            .padding(24)
            .background(Color(red: 0.96, green: 0.97, blue: 0.99)),
            size: CGSize(width: 942, height: 334),
            to: outDir.appendingPathComponent("detail-zoom-inspection.png")
        )

        // Render both Large (160pt) and realistic Dock-size (48pt) App Icon previews side-by-side
        if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let iconImg = NSImage(contentsOf: iconURL) {
            renderRetina2x(
                view: HStack(spacing: 32) {
                    Image(nsImage: iconImg)
                        .resizable()
                        .frame(width: 156, height: 156)
                        .shadow(color: Color.black.opacity(0.14), radius: 16, y: 8)
                    VStack(spacing: 14) {
                        Image(nsImage: iconImg)
                            .resizable()
                            .frame(width: 52, height: 52)
                            .shadow(color: Color.black.opacity(0.16), radius: 6, y: 3)
                        Image(nsImage: iconImg)
                            .resizable()
                            .frame(width: 32, height: 32)
                            .shadow(color: Color.black.opacity(0.16), radius: 4, y: 2)
                    }
                }
                .frame(width: 320, height: 220)
                .background(Color(red: 0.94, green: 0.96, blue: 0.98)),
                size: CGSize(width: 320, height: 220),
                to: outDir.appendingPathComponent("app-icon-preview.png")
            )
        }

        return true
    }

    private static func renderRetina2x<V: View>(view: V, size: CGSize, to url: URL) {
        let content = view
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .light)
            .environment(\.restpadStaticSnapshot, true)
        let renderer = ImageRenderer(content: content)
        renderer.proposedSize = ProposedViewSize(size)
        renderer.scale = 2.0
        guard let cgImage = renderer.cgImage else { return }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        rep.size = size
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
        }
    }
}
