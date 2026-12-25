import Foundation

// MARK: - Built-in Minimalist Stage Presets & Categories

public enum StageThemeCategory: String, CaseIterable, Sendable {
    case spatialPhysics
    case gameRealms

    public var title: String {
        title(in: .zh)
    }

    public func title(in lang: ResolvedLanguage) -> String {
        switch self {
        case .spatialPhysics: return lang.pick("物理空间", "Physics")
        case .gameRealms: return lang.pick("游境意象", "Realms")
        }
    }
}

public enum StageThemePreset: String, Codable, CaseIterable, Identifiable, Sendable {
    // 物理空间 (8)
    case constructRipple
    case floatingSketch
    case vernier
    case causticPrism
    case magneticField
    case celestialAstrolabe
    case aeroContours
    case lissajousHarmonic

    // 游境意象 (7)
    case sunsetHorizon
    case ballisticReticle
    case spiritHorizon
    case arcaneAstrolabe
    case trilaneManifold
    case hexFrontier
    case wildernessIsolines

    public var id: String { rawValue }

    public var category: StageThemeCategory {
        switch self {
        case .constructRipple, .floatingSketch, .vernier, .causticPrism,
             .magneticField, .celestialAstrolabe, .aeroContours, .lissajousHarmonic:
            return .spatialPhysics
        case .sunsetHorizon, .ballisticReticle, .spiritHorizon, .arcaneAstrolabe,
             .trilaneManifold, .hexFrontier, .wildernessIsolines:
            return .gameRealms
        }
    }

    public var title: String {
        title(in: .zh)
    }

    public func title(in lang: ResolvedLanguage) -> String {
        switch self {
        case .constructRipple: return lang.pick("白室水波", "Ripple")
        case .floatingSketch: return lang.pick("浮游线迹", "Sketch")
        case .vernier: return lang.pick("测距游标", "Vernier")
        case .causticPrism: return lang.pick("折光棱镜", "Prism")
        case .magneticField: return lang.pick("磁力流场", "Dipole")
        case .celestialAstrolabe: return lang.pick("星轨天球", "Orbits")
        case .aeroContours: return lang.pick("等高风洞", "Airflow")
        case .lissajousHarmonic: return lang.pick("谐振弦音", "Harmonic")
        case .sunsetHorizon: return lang.pick("落日余晖", "Mirage")
        case .ballisticReticle: return lang.pick("毫厘弹道", "Reticle")
        case .spiritHorizon: return lang.pick("平视天际", "Horizon")
        case .arcaneAstrolabe: return lang.pick("秘仪法阵", "Arcana")
        case .trilaneManifold: return lang.pick("三途弈境", "Trilane")
        case .hexFrontier: return lang.pick("六方疆界", "Hexes")
        case .wildernessIsolines: return lang.pick("旷野等高", "Outlands")
        }
    }

    public func subtitle(in lang: ResolvedLanguage) -> String {
        switch self {
        case .constructRipple: return lang.pick("白室水波 · 底层网格涟漪", "Construct Ripple · Subsurface Grid Wave")
        case .floatingSketch: return lang.pick("浮游线迹 · 3D 轮廓图元", "Floating Sketch · 3D Contour Primitives")
        case .vernier: return lang.pick("测距游标 · 徕卡框线与游标", "Vernier · Bright-Line Rangefinder")
        case .causticPrism: return lang.pick("折光棱镜 · 斯涅耳色散与缘光", "Caustic Prism · Snell Dispersion & Rim Light")
        case .magneticField: return lang.pick("磁力流场 · 3D 磁偶极子流线", "Magnetic Dipole · 3D Flux Loops")
        case .celestialAstrolabe: return lang.pick("星轨天球 · 开普勒前穿轨道", "Celestial Orbits · Kepler Overpass")
        case .aeroContours: return lang.pick("等高风洞 · 连续流线与风标", "Aero Contours · Streamlines & Chevrons")
        case .lissajousHarmonic: return lang.pick("谐振弦音 · 驻波琴弦与谐振梳", "Acoustic Harmonic · Standing Strings")
        case .sunsetHorizon: return lang.pick("落日余晖 · 切片夕阳与地平网", "Sunset Mirage · Sliced Sun & Horizon")
        case .ballisticReticle: return lang.pick("毫厘弹道 · 密位分划与下坠梯", "Ballistic Reticle · Mil-Dot & BDC Drop")
        case .spiritHorizon: return lang.pick("平视天际 · 陀螺地平与俯仰梯", "Flight HUD · Artificial Horizon & Pitch")
        case .arcaneAstrolabe: return lang.pick("秘仪法阵 · 卢恩铭文与星尘", "Arcane Astrolabe · Elder Futhark & Seals")
        case .trilaneManifold: return lang.pick("三途弈境 · 等距三路峡谷蓝图", "Trilane Rift · Isometric 3-Lane Blueprint")
        case .hexFrontier: return lang.pick("六方疆界 · 3D 六角阶梯群岛", "Hex Frontier · 3D Extruded Archipelago")
        case .wildernessIsolines: return lang.pick("旷野等高 · 3D 远山与溪谷探索图", "Wilderness Atlas · 3D Alpine & River Map")
        }
    }
}

// MARK: - Gallery-Safe High-Lightness Canvas Color

public struct StageRGBColor: Equatable, Sendable {
    public let r: Double
    public let g: Double
    public let b: Double

    public init(r: Double, g: Double, b: Double) {
        self.r = min(max(r, 0), 1)
        self.g = min(max(g, 0), 1)
        self.b = min(max(b, 0), 1)
    }

    public static let defaultCanvasCenter = StageRGBColor(r: 1.0, g: 1.0, b: 1.0)
    public static let defaultCanvasEdge = StageRGBColor(r: 0.968, g: 0.976, b: 0.988)

    /// Converts RGB to HSB `(h: 0...1, s: 0...1, b: 0...1)` for deterministic lightness/saturation clamping.
    public var hsb: (h: Double, s: Double, b: Double) {
        let maxC = max(r, max(g, b))
        let minC = min(r, min(g, b))
        let delta = maxC - minC
        let brightness = maxC
        let saturation = maxC > 0 ? (delta / maxC) : 0
        var hue: Double = 0
        if delta > 0.000001 {
            if maxC == r {
                hue = ((g - b) / delta).truncatingRemainder(dividingBy: 6.0) / 6.0
            } else if maxC == g {
                hue = (((b - r) / delta) + 2.0) / 6.0
            } else {
                hue = (((r - g) / delta) + 4.0) / 6.0
            }
            if hue < 0 { hue += 1.0 }
        }
        return (hue, saturation, brightness)
    }

    public static func fromHSB(h: Double, s: Double, b: Double) -> StageRGBColor {
        let sC = min(max(s, 0), 1)
        let bC = min(max(b, 0), 1)
        guard sC > 0.000001 else {
            return StageRGBColor(r: bC, g: bC, b: bC)
        }
        let hWrapped = ((h.truncatingRemainder(dividingBy: 1.0)) + 1.0).truncatingRemainder(dividingBy: 1.0)
        let sector = hWrapped * 6.0
        let i = Int(floor(sector)) % 6
        let f = sector - floor(sector)
        let p = bC * (1.0 - sC)
        let q = bC * (1.0 - sC * f)
        let t = bC * (1.0 - sC * (1.0 - f))
        switch i {
        case 0: return StageRGBColor(r: bC, g: t, b: p)
        case 1: return StageRGBColor(r: q, g: bC, b: p)
        case 2: return StageRGBColor(r: p, g: bC, b: t)
        case 3: return StageRGBColor(r: p, g: q, b: bC)
        case 4: return StageRGBColor(r: t, g: p, b: bC)
        default: return StageRGBColor(r: bC, g: p, b: q)
        }
    }

    /// Parses `#RRGGBB` / `RRGGBB` and enforces high-lightness gallery safety (`brightness >= 0.94`, `saturation <= 0.08`)
    /// so custom skins never turn the pure-white stage dark or neon and break DualSense line-art legibility.
    public static func parseClampedCanvasHex(_ hex: String?, fallback: StageRGBColor) -> StageRGBColor {
        guard let raw = hex?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return fallback
        }
        let cleaned = raw.hasPrefix("#") ? String(raw.dropFirst()) : raw
        guard cleaned.count == 6, let rgb = UInt32(cleaned, radix: 16) else {
            NSLog("Restpad: invalid canvas hex '\(raw)', using fallback")
            return fallback
        }
        let parsed = StageRGBColor(
            r: Double((rgb >> 16) & 0xFF) / 255.0,
            g: Double((rgb >> 8) & 0xFF) / 255.0,
            b: Double(rgb & 0xFF) / 255.0
        )
        let (h, s, v) = parsed.hsb
        return StageRGBColor.fromHSB(h: h, s: min(0.08, s), b: max(0.94, v))
    }
}

// MARK: - User & Agent SVG Skin Manifest (`theme.json`)

public struct StageThemeManifest: Codable, Equatable, Sendable {
    public var name: String
    public var canvasCenter: String?
    public var canvasEdge: String?
    public var backdropOpacity: Double?
    public var backdropParallax: Double?
    public var haloOpacity: Double?
    public var haloParallax: Double?
    public var tintWithActiveGear: Bool?

    public init(
        name: String,
        canvasCenter: String? = nil,
        canvasEdge: String? = nil,
        backdropOpacity: Double? = nil,
        backdropParallax: Double? = nil,
        haloOpacity: Double? = nil,
        haloParallax: Double? = nil,
        tintWithActiveGear: Bool? = nil
    ) {
        self.name = name
        self.canvasCenter = canvasCenter
        self.canvasEdge = canvasEdge
        self.backdropOpacity = backdropOpacity
        self.backdropParallax = backdropParallax
        self.haloOpacity = haloOpacity
        self.haloParallax = haloParallax
        self.tintWithActiveGear = tintWithActiveGear
    }
}

public struct ResolvedStageTheme: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    public let preset: StageThemePreset?
    public let canvasCenter: StageRGBColor
    public let canvasEdge: StageRGBColor
    public let backdropSVGURL: URL?
    public let backdropOpacity: Double
    public let backdropParallax: Double
    public let haloSVGURL: URL?
    public let haloOpacity: Double
    public let haloParallax: Double
    public let tintWithActiveGear: Bool

    public var isBuiltIn: Bool { preset != nil }

    public func displayTitle(in lang: ResolvedLanguage) -> String {
        preset?.title(in: lang) ?? title
    }

    public func tooltipSubtitle(in lang: ResolvedLanguage) -> String {
        preset?.subtitle(in: lang) ?? title
    }

    public static func builtIn(_ preset: StageThemePreset) -> ResolvedStageTheme {
        let edgeColor: StageRGBColor = switch preset {
        case .sunsetHorizon:
            StageRGBColor(r: 0.996, g: 0.969, b: 0.961) // #FFF7F5 warm gallery porcelain
        case .causticPrism:
            StageRGBColor(r: 0.969, g: 0.980, b: 0.996) // #F7FAFE crisp crystal gallery mist
        case .arcaneAstrolabe:
            StageRGBColor(r: 0.992, g: 0.986, b: 0.969) // #FDFBF7 warm alabaster whisper
        case .wildernessIsolines:
            StageRGBColor(r: 0.969, g: 0.984, b: 0.980) // #F7FBF9 cool celadon mist
        default:
            .defaultCanvasEdge
        }
        return ResolvedStageTheme(
            id: preset.rawValue,
            title: preset.title,
            preset: preset,
            canvasCenter: .defaultCanvasCenter,
            canvasEdge: edgeColor,
            backdropSVGURL: nil,
            backdropOpacity: 0.32,
            backdropParallax: 0.55,
            haloSVGURL: nil,
            haloOpacity: 0.42,
            haloParallax: 1.30,
            tintWithActiveGear: true
        )
    }
}

// MARK: - Theme Directory Discovery, Validation & Agent Spec Generator

public enum StageThemeCatalog {
    public static let maxLayerOpacity: Double = 0.55
    public static let maxParallaxFactor: Double = 2.0

    public static var builtInThemes: [ResolvedStageTheme] {
        StageThemePreset.allCases.map { .builtIn($0) }
    }

    public static func resolveThemesDirectoryURL(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        bundleIdentifier: String? = Bundle.main.bundleIdentifier,
        supportDirectory: URL? = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
    ) -> URL {
        if let custom = environment["RESTPAD_THEMES_PATH"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !custom.isEmpty {
            return URL(fileURLWithPath: custom, isDirectory: true)
        }
        let base = supportDirectory
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        let folder = (bundleIdentifier == "dev.openadam.restpad") ? "Restpad" : "Restpad-Dev"
        return base
            .appendingPathComponent(folder, isDirectory: true)
            .appendingPathComponent("Themes", isDirectory: true)
    }

    public static func loadThemes(from directoryURL: URL = resolveThemesDirectoryURL()) -> [ResolvedStageTheme] {
        var result = builtInThemes
        let fm = FileManager.default
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: directoryURL.path, isDirectory: &isDir), isDir.boolValue else {
            return result
        }

        let entries: [URL]
        do {
            entries = try fm.contentsOfDirectory(
                at: directoryURL,
                includingPropertiesForKeys: [.isDirectoryKey],
                options: [.skipsHiddenFiles]
            )
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        } catch {
            NSLog("Restpad: could not list themes directory '\(directoryURL.path)': \(error.localizedDescription)")
            return result
        }

        for folderURL in entries {
            var entryIsDir: ObjCBool = false
            guard fm.fileExists(atPath: folderURL.path, isDirectory: &entryIsDir), entryIsDir.boolValue else {
                continue
            }
            if let custom = loadCustomTheme(at: folderURL) {
                result.append(custom)
            }
        }
        return result
    }

    public static func resolve(id: String, in themes: [ResolvedStageTheme]) -> ResolvedStageTheme {
        if let exact = themes.first(where: { $0.id == id }) {
            return exact
        }
        if id == "stillLife" {
            return themes.first(where: { $0.preset == .sunsetHorizon }) ?? .builtIn(.sunsetHorizon)
        }
        return .builtIn(.constructRipple)
    }

    public static func ensureDirectoryWithReadme(at directoryURL: URL = resolveThemesDirectoryURL(), in lang: ResolvedLanguage = .zh) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: directoryURL, withIntermediateDirectories: true)
        let readmeURL = directoryURL.appendingPathComponent("README.md")
        if !fm.fileExists(atPath: readmeURL.path) {
            let content = agentPromptSpec(themesDirectory: directoryURL, in: lang)
            try content.write(to: readmeURL, atomically: true, encoding: .utf8)
        }
    }

    public static func agentPromptSpec(themesDirectory: URL = resolveThemesDirectoryURL(), in lang: ResolvedLanguage = .zh) -> String {
        if lang == .en {
            return """
            # Restpad Stage Skin Spec (W3C SVG Contract)

            Create a minimalist, gallery-white spatial stage skin for Restpad inside a new subfolder:
            `\(themesDirectory.path)/<skin-id>/`

            ## Files
            1. `theme.json` (required, UTF-8 JSON):
               ```json
               {
                 "name": "Short Title",
                 "canvasCenter": "#FFFFFF",
                 "canvasEdge": "#F6F9FC",
                 "backdropOpacity": 0.30,
                 "backdropParallax": 0.55,
                 "haloOpacity": 0.40,
                 "haloParallax": 1.30,
                 "tintWithActiveGear": true
               }
               ```
            2. `backdrop.svg` (optional): Deep parallax background texture (`backdropParallax`).
            3. `halo.svg` (optional): Perimeter line-art around the controller (`haloParallax`).

            ## Geometry & Gallery Guardrails
            - Both SVGs use `viewBox="0 0 1200 800"`, centered at `(600, 400)`.
            - The opaque white controller occupies `(350..850, 228..572)`; compose motifs breathing around its perimeter.
            - Use `stroke-linecap="round"`, `stroke-linejoin="round"`, stroke width `0.75~1.5px`, and low-saturation cool slate/mist hues (`#CBD5E1`, `#94A3B8`, `#E2E8F0`).
            - Restpad enforces safety bounds automatically (`brightness >= 0.94`, `saturation <= 0.08`, layer `opacity <= 0.55`, zero hit-testing interference).
            - Open the Stage Gallery via the top-right shirt icon to preview hot-reloaded skins live.
            """
        }
        return """
        # Restpad 舞台皮肤制作规范（W3C SVG 契约）

        请为 Restpad 制作一套极简、克制的纯白空间舞台皮肤，写入以下目录中的一个新子文件夹（例如 `<skin-id>`）：
        `\(themesDirectory.path)/<skin-id>/`

        ## 目录结构
        1. `theme.json`（必填，UTF-8 JSON）：
           ```json
           {
             "name": "皮肤中文名（2~6字）",
             "canvasCenter": "#FFFFFF",
             "canvasEdge": "#F6F9FC",
             "backdropOpacity": 0.30,
             "backdropParallax": 0.55,
             "haloOpacity": 0.40,
             "haloParallax": 1.30,
             "tintWithActiveGear": true
           }
           ```
        2. `backdrop.svg`（可选）：远景纹理层，随鼠标做深层视差（`backdropParallax`）。
        3. `halo.svg`（可选）：贴近手柄四周的装饰线层，随 DualSense 3D 视差倾斜（`haloParallax`）。

        ## 几何与视觉约束
        - 两个 SVG 均使用统一画布 `viewBox="0 0 1200 800"`，以 `(600, 400)` 为绝对中心。
        - 手柄不透明纯白主体覆盖中央 `(350..850, 228..572)` 区域，装饰元素应围绕其外缘呼吸排布，不要在主体正中堆叠密线。
        - 线条统一 `stroke-linecap="round"`、`stroke-linejoin="round"`，线宽 `0.75~1.5px`，优先使用低饱和冷灰蓝（如 `#CBD5E1`、`#94A3B8`、`#E2E8F0`）。
        - 程序会自动强制安全边界：背景色明度 `>= 0.94`、饱和度 `<= 0.08`；图层不透明度上限 `0.55`；皮肤绝不影响弹窗、快捷键录入卡或按钮命中热区。
        - 写入完成后点击 Restpad 主界面右上角「衣服」外观图标即可在底部画廊实时切换预览。
        """
    }

    // MARK: - Private Custom Theme Loader

    private static func loadCustomTheme(at folderURL: URL) -> ResolvedStageTheme? {
        let fm = FileManager.default
        let folderName = folderURL.lastPathComponent
        let manifestURL = folderURL.appendingPathComponent("theme.json")
        let rawBackdropURL = folderURL.appendingPathComponent("backdrop.svg")
        let rawHaloURL = folderURL.appendingPathComponent("halo.svg")

        let hasManifest = fm.fileExists(atPath: manifestURL.path)
        let backdropURL = validatedSVGURL(rawBackdropURL, folderName: folderName)
        let haloURL = validatedSVGURL(rawHaloURL, folderName: folderName)

        guard hasManifest || backdropURL != nil || haloURL != nil else {
            return nil
        }

        let manifest: StageThemeManifest
        if hasManifest {
            do {
                let data = try Data(contentsOf: manifestURL)
                manifest = try JSONDecoder().decode(StageThemeManifest.self, from: data)
            } catch {
                NSLog("Restpad: skipped malformed theme '\(folderName)': \(error.localizedDescription)")
                return nil
            }
        } else {
            manifest = StageThemeManifest(name: folderName)
        }

        let cleanName = manifest.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = cleanName.isEmpty ? folderName : cleanName

        func clamp(_ value: Double?, default defaultVal: Double, max upper: Double) -> Double {
            min(max(value ?? defaultVal, 0.0), upper)
        }

        return ResolvedStageTheme(
            id: "custom:\(folderName)",
            title: title,
            preset: nil,
            canvasCenter: StageRGBColor.parseClampedCanvasHex(manifest.canvasCenter, fallback: .defaultCanvasCenter),
            canvasEdge: StageRGBColor.parseClampedCanvasHex(manifest.canvasEdge, fallback: .defaultCanvasEdge),
            backdropSVGURL: backdropURL,
            backdropOpacity: clamp(manifest.backdropOpacity, default: 0.32, max: maxLayerOpacity),
            backdropParallax: clamp(manifest.backdropParallax, default: 0.55, max: maxParallaxFactor),
            haloSVGURL: haloURL,
            haloOpacity: clamp(manifest.haloOpacity, default: 0.42, max: maxLayerOpacity),
            haloParallax: clamp(manifest.haloParallax, default: 1.30, max: maxParallaxFactor),
            tintWithActiveGear: manifest.tintWithActiveGear ?? true
        )
    }

    private static func validatedSVGURL(_ url: URL, folderName: String) -> URL? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            guard !text.isEmpty, text.localizedCaseInsensitiveContains("<svg") else {
                NSLog("Restpad: ignored non-SVG file '\(url.lastPathComponent)' in theme '\(folderName)'")
                return nil
            }
            return url
        } catch {
            NSLog("Restpad: unreadable SVG '\(url.lastPathComponent)' in theme '\(folderName)': \(error.localizedDescription)")
            return nil
        }
    }
}
