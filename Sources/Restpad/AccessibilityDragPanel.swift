import AppKit
import RestpadCore
import SwiftUI

// MARK: - Cached High-Res Sapphire Restpad Icon

@MainActor
enum RestpadBrandIcon {
    static let image: NSImage = {
        if let url = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let img = NSImage(contentsOf: url) {
            return img
        }
        if let data = renderRestpadIcon(px: 256), let img = NSImage(data: data) {
            return img
        }
        return NSApp.applicationIconImage
    }()
}

// MARK: - AppKit NSDraggingSource for One-Drag Restpad.app Authorization

/// Accepts first mouse even while System Settings is frontmost and initiates a Finder-grade
/// `file://` URL drag of `Restpad.app` directly into System Settings' Accessibility list.
struct AppBundleDragView: View {
    @Environment(\.restpadStaticSnapshot) private var staticSnapshot
    @Environment(\.restpadLanguage) private var lang
    var onDragStateChange: ((Bool) -> Void)? = nil

    var body: some View {
        if staticSnapshot {
            Color.clear
        } else {
            AppBundleDragRepresentable(
                subtitle: lang.pick("拖入列表松手", "Drop in list"),
                onDragStateChange: onDragStateChange
            )
        }
    }
}

private struct AppBundleDragRepresentable: NSViewRepresentable {
    var subtitle: String
    var onDragStateChange: ((Bool) -> Void)? = nil

    func makeNSView(context: Context) -> AppBundleDragNSView {
        let view = AppBundleDragNSView()
        view.subtitle = subtitle
        view.onDragStateChange = onDragStateChange
        return view
    }

    func updateNSView(_ nsView: AppBundleDragNSView, context: Context) {
        nsView.subtitle = subtitle
        nsView.onDragStateChange = onDragStateChange
    }
}

final class AppBundleDragNSView: NSView, NSDraggingSource {
    var subtitle: String = "拖入列表松手"
    var onDragStateChange: ((Bool) -> Void)?
    private var mouseDownEvent: NSEvent?
    private var didStartDrag = false

    override var isOpaque: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownEvent = event
        didStartDrag = false
        NSCursor.closedHand.push()
    }

    override func mouseDragged(with event: NSEvent) {
        guard !didStartDrag, let down = mouseDownEvent else { return }
        let dx = event.locationInWindow.x - down.locationInWindow.x
        let dy = event.locationInWindow.y - down.locationInWindow.y
        guard hypot(dx, dy) >= 2.5 else { return }

        didStartDrag = true
        NSCursor.pop()
        onDragStateChange?(true)

        let appURL = DesktopEventSynthesizer.resolvedAppBundleURL()
        let item = NSDraggingItem(pasteboardWriter: appURL as NSURL)
        let preview = Self.renderDragPreviewImage(subtitle: subtitle)
        let localPt = convert(down.locationInWindow, from: nil)
        let frame = NSRect(
            x: localPt.x - preview.size.width * 0.5,
            y: localPt.y - preview.size.height * 0.5,
            width: preview.size.width,
            height: preview.size.height
        )
        item.setDraggingFrame(frame, contents: preview)
        beginDraggingSession(with: [item], event: down, source: self)
    }

    override func mouseUp(with event: NSEvent) {
        if !didStartDrag {
            NSCursor.pop()
        }
        mouseDownEvent = nil
        didStartDrag = false
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? [.copy, .link, .generic] : .copy
    }

    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        didStartDrag = false
        mouseDownEvent = nil
        onDragStateChange?(false)
    }

    private static func renderDragPreviewImage(subtitle: String) -> NSImage {
        let size = NSSize(width: 164, height: 60)
        let img = NSImage(size: size)
        img.lockFocus()

        let cardRect = NSRect(x: 4, y: 4, width: size.width - 8, height: size.height - 8)
        let path = NSBezierPath(roundedRect: cardRect, xRadius: 16, yRadius: 16)
        NSColor.white.withAlphaComponent(0.96).setFill()
        path.fill()
        NSColor(calibratedRed: 0.0, green: 0.40, blue: 1.0, alpha: 0.35).setStroke()
        path.lineWidth = 1.2
        path.stroke()

        RestpadBrandIcon.image.draw(
            in: NSRect(x: 14, y: 11, width: 38, height: 38),
            from: .zero,
            operation: .sourceOver,
            fraction: 1.0
        )

        let titleAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
            .foregroundColor: NSColor(calibratedRed: 0.067, green: 0.094, blue: 0.153, alpha: 1.0),
        ]
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 10, weight: .medium),
            .foregroundColor: NSColor(calibratedRed: 0.0, green: 0.40, blue: 1.0, alpha: 0.9),
        ]
        ("Restpad" as NSString).draw(at: NSPoint(x: 60, y: 31), withAttributes: titleAttrs)
        (subtitle as NSString).draw(at: NSPoint(x: 60, y: 15), withAttributes: subAttrs)

        img.unlockFocus()
        return img
    }
}

/// Allows dragging the outer header bar to reposition the floating companion panel without
/// interfering with the central Restpad.app file-drag capsule.
private struct PanelWindowDragHandle: View {
    @Environment(\.restpadStaticSnapshot) private var staticSnapshot

    var body: some View {
        if staticSnapshot {
            Color.clear
        } else {
            PanelWindowDragRepresentable()
        }
    }
}

private struct PanelWindowDragRepresentable: NSViewRepresentable {
    func makeNSView(context: Context) -> PanelMoveNSView { PanelMoveNSView() }
    func updateNSView(_ nsView: PanelMoveNSView, context: Context) {}
}

private final class PanelMoveNSView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }
}

// MARK: - Top-Level Floating Magnetic Drag Capsule View

struct AccessibilityDragCapsuleView: View {
    @ObservedObject var coordinator: DualSenseCoordinator
    var animateMotion: Bool = true
    let onReopenSettings: () -> Void
    let onClose: () -> Void

    @State private var isDraggingBundle = false

    private var lang: ResolvedLanguage {
        coordinator.config.language.resolved()
    }

    var body: some View {
        Group {
            if animateMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    capsuleBody(phase: timeline.date.timeIntervalSinceReferenceDate)
                }
            } else {
                capsuleBody(phase: 0.45)
            }
        }
        .preferredColorScheme(.light)
        .environment(\.restpadLanguage, lang)
    }

    private func capsuleBody(phase: TimeInterval) -> some View {
        let trusted = coordinator.accessibilityTrusted
        let pulse = 0.5 + 0.5 * sin(phase * 2.6)
        let accent = trusted ? SpatialTheme.emerald : SpatialTheme.cobalt

        return VStack(spacing: 0) {
            // Subtle top handle + close button
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(accent.opacity(trusted ? 1.0 : 0.45 + 0.55 * pulse))
                        .frame(width: 6, height: 6)
                    Text(trusted ? lang.pick("权限已接通", "Access Granted") : lang.pick("拖入系统设置以授权", "Drop into Accessibility"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(trusted ? SpatialTheme.emerald : SpatialTheme.inkSecondary)
                }
                .allowsHitTesting(false)

                Spacer()

                Button(action: onClose) {
                    SpatialIcon(kind: .close, size: 13, strokeWidth: 1.8)
                        .foregroundStyle(SpatialTheme.inkMuted)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(SpatialTheme.cardSubtleFill))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .spatialTooltip(lang.pick("关闭悬浮指引", "Hide Guide"), edge: .bottom, anchor: .trailing)
            }
            .padding(.horizontal, 16)
            .padding(.top, 13)
            .padding(.bottom, 10)
            .background(PanelWindowDragHandle())

            // Hero Visual Anchor: Entire Central Magnetic Restpad.app Drag Capsule
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: trusted
                                ? [SpatialTheme.emerald.opacity(0.08), Color.white]
                                : [Color(red: 0.962, green: 0.980, blue: 1.0), Color.white],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(
                                accent.opacity(isDraggingBundle ? 0.65 : (trusted ? 0.35 : 0.20 + 0.14 * pulse)),
                                style: StrokeStyle(lineWidth: isDraggingBundle ? 1.5 : 1.1, dash: trusted ? [] : [5, 4])
                            )
                    )

                if trusted {
                    HStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill(SpatialTheme.emerald.opacity(0.14))
                                .frame(width: 44, height: 44)
                            SpatialIcon(kind: .shieldCheck, size: 22, strokeWidth: 1.85)
                                .foregroundStyle(SpatialTheme.emerald)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(lang.pick("已接通桌面控制", "Desktop Control Active"))
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(SpatialTheme.ink)
                            Text(lang.pick("手柄光标与快捷键现已就绪", "Controller cursor & shortcuts ready"))
                                .font(.system(size: 11))
                                .foregroundStyle(SpatialTheme.inkSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 18)
                } else {
                    HStack(spacing: 12) {
                        // Leftward directional light chevrons guiding toward System Settings
                        HStack(spacing: 1) {
                            chevronGlyph(opacity: 0.25 + 0.70 * chevronWave(phase: phase, offset: 0.45))
                            chevronGlyph(opacity: 0.25 + 0.70 * chevronWave(phase: phase, offset: 0.0))
                        }
                        .padding(.leading, 2)

                        // Luminous Sapphire Restpad App Icon Token
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(SpatialTheme.cobalt.opacity(0.08 + 0.07 * pulse))
                                .frame(width: 60, height: 60)

                            Image(nsImage: RestpadBrandIcon.image)
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 50, height: 50)
                                .shadow(color: SpatialTheme.cobalt.opacity(0.24), radius: 10, y: 4)
                                .scaleEffect(isDraggingBundle ? 0.94 : 1.0)
                        }

                        VStack(alignment: .leading, spacing: 5) {
                            Text("Restpad")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(SpatialTheme.ink)
                            Text(isDraggingBundle
                                ? lang.pick("拖到列表内松手…", "Release inside list…")
                                : lang.pick("按住我拖进左侧列表", "Drag me into the list"))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(SpatialTheme.cobalt)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(SpatialTheme.cobaltSoft))
                        }

                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 14)
                    .allowsHitTesting(false)

                    // Native AppKit NSDraggingSource covering the entire central capsule
                    AppBundleDragView { dragging in
                        withAnimation(.easeOut(duration: 0.14)) {
                            isDraggingBundle = dragging
                        }
                    }
                }
            }
            .frame(height: 88)
            .padding(.horizontal, 14)

            // Calm footer hint + quiet reopen action
            HStack(spacing: 8) {
                Text(trusted
                    ? lang.pick("正在自动收起浮窗…", "Closing automatically…")
                    : lang.pick("松手即完成授权，无需再切开关", "Drop to authorize — no toggle needed"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(SpatialTheme.inkMuted)
                    .lineLimit(1)

                Spacer()

                if !trusted {
                    Button(action: onReopenSettings) {
                        Text(lang.pick("重开设置", "Reopen"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(SpatialTheme.inkSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 11)
            .padding(.bottom, 14)
        }
        .frame(width: 312)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color.white.opacity(0.96))
                .shadow(color: Color(red: 0.05, green: 0.10, blue: 0.22).opacity(0.14), radius: 26, x: 0, y: 12)
                .shadow(color: accent.opacity(0.08), radius: 14, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(SpatialTheme.hairline, lineWidth: 1)
        )
    }

    private func chevronWave(phase: TimeInterval, offset: Double) -> Double {
        let t = (phase * 1.45 + offset).truncatingRemainder(dividingBy: 1.0)
        return max(0, sin(t * .pi))
    }

    private func chevronGlyph(opacity: Double) -> some View {
        SpatialIcon(kind: .chevronLeft, size: 15, strokeWidth: 1.9)
            .foregroundStyle(SpatialTheme.cobalt.opacity(opacity))
            .frame(width: 11, height: 18)
    }
}

// MARK: - Top-Level Non-Activating Floating NSPanel Controller

@MainActor
final class AccessibilityDragPanelController {
    private var panel: NSPanel?
    private var autoDismissTask: Task<Void, Never>?

    func sync(visible: Bool, trusted: Bool, coordinator: DualSenseCoordinator) {
        if trusted {
            guard panel != nil else { return }
            autoDismissTask?.cancel()
            autoDismissTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(700))
                guard !Task.isCancelled else { return }
                coordinator.dismissAccessibilityDragGuide()
                self?.hide()
            }
            return
        }

        autoDismissTask?.cancel()
        autoDismissTask = nil
        if visible {
            show(coordinator: coordinator)
        } else {
            hide()
        }
    }

    func show(coordinator: DualSenseCoordinator) {
        if let existing = panel {
            existing.orderFrontRegardless()
            return
        }

        let contentSize = NSSize(width: 368, height: 252)
        let screenFrame = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        // macOS System Settings opens on the left/center; float cleanly beside its right edge.
        let originX = min(screenFrame.maxX - contentSize.width - 20, screenFrame.midX + 96)
        let originY = max(screenFrame.minY + 40, screenFrame.midY - contentSize.height * 0.42)

        let p = NSPanel(
            contentRect: NSRect(origin: NSPoint(x: originX, y: originY), size: contentSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = .floating
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.becomesKeyOnlyIfNeeded = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let root = AccessibilityDragCapsuleView(
            coordinator: coordinator,
            onReopenSettings: { [weak coordinator] in
                coordinator?.openAccessibilitySettingsWindow()
            },
            onClose: { [weak self, weak coordinator] in
                coordinator?.dismissAccessibilityDragGuide()
                self?.hide()
            }
        )
        .padding(28)

        let hosting = NSHostingView(rootView: root)
        hosting.appearance = NSAppearance(named: .aqua)
        hosting.frame = NSRect(origin: .zero, size: contentSize)
        p.contentView = hosting
        p.orderFrontRegardless()
        self.panel = p
    }

    func hide() {
        autoDismissTask?.cancel()
        autoDismissTask = nil
        panel?.orderOut(nil)
        panel = nil
    }
}
