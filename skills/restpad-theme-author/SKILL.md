---
name: restpad-theme-author
description: "Design and install custom W3C SVG spatial stage skins for Restpad (macOS PS5 DualSense studio) under ~/Library/Application Support/Restpad/Themes/."
---

# Restpad Stage Skin Authoring (W3C SVG Contract)

Use this skill when the user asks you to design, refine, or install a custom background or perimeter motif skin for **Restpad**.

## Output Directory & Files

Create a new lowercase `kebab-case` folder inside Restpad's hot-reloaded themes directory:

```text
~/Library/Application Support/Restpad/Themes/<skin-id>/
  theme.json      # required UTF-8 manifest
  backdrop.svg    # optional deep parallax texture layer
  halo.svg        # optional perimeter motif layer orbiting the DualSense silhouette
```

*(For development builds with bundle ID `dev.openadam.restpad.dev`, Restpad reads `~/Library/Application Support/Restpad-Dev/Themes/` instead, or any directory pointed to by `RESTPAD_THEMES_PATH`.)*

### `theme.json` Schema

```json
{
  "name": "Short Skin Name",
  "canvasCenter": "#FFFFFF",
  "canvasEdge": "#F6F9FC",
  "backdropOpacity": 0.30,
  "backdropParallax": 0.55,
  "haloOpacity": 0.40,
  "haloParallax": 1.30,
  "tintWithActiveGear": true
}
```

- `name` (required): concise title shown in the Stage Gallery (`2–6` Chinese characters or `1–2` short English words).
- `canvasCenter` / `canvasEdge` (optional `#RRGGBB`): Restpad automatically clamps background colors to gallery-safe high lightness (`brightness >= 0.94`, `saturation <= 0.08`) so the DualSense line-art stays crisp.
- `backdropOpacity` / `haloOpacity` (optional `0.0...0.55`): Restpad caps layer opacity at `0.55`.
- `backdropParallax` / `haloParallax` (optional `0.0...2.0`): pointer-tracking 3D depth multipliers (`backdrop < 1.0` sits deep behind the controller; `halo > 1.0` breathes closer to the controller's perimeter).
- `tintWithActiveGear` (optional boolean, default `true`): allows subtle orange/violet tinting when Gear 1 or Gear 2 is held.

## Geometry & Visual Guardrails

1. **Unified `viewBox="0 0 1200 800"`**: Both `backdrop.svg` and `halo.svg` must declare `viewBox="0 0 1200 800"`, centered at `(600, 400)`.
2. **Controller Keep-Out Zone**: The opaque white DualSense body occupies `x: 350..850`, `y: 228..572`. Compose architectural lines, isolines, orbital rings, runes, or reticles breathing *around* the perimeter and outer quadrants rather than stacking dense clutter behind the solid center.
3. **Line Craft**: Use `fill="none"`, `stroke-linecap="round"`, `stroke-linejoin="round"`, and fine strokes (`0.75px` to `1.5px`) in restrained slate/mist tones (`#CBD5E1`, `#94A3B8`, `#E2E8F0`) with at most 1–2 muted accent notes.
4. **Zero Interaction Interference**: Custom SVGs are purely decorative; Restpad keeps all hit-testing, shortcut popovers, and Settings modals isolated from theme layers.

## Live Preview

Once `theme.json` and the SVG file(s) are written, ask the user to click the top-right **shirt icon** in Restpad's main window (or reopen the Stage Gallery strip) to preview and select the new skin live.
