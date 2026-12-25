#!/bin/sh
set -eu

cd "$(dirname "$0")/.."

echo "=== 1. Swift build (debug) ==="
swift build

echo "=== 2. Running RestpadChecks ==="
swift run RestpadChecks

echo "=== 3. Packaging isolated development bundle (dist/Restpad Dev.app) ==="
./scripts/build-app.sh

DEV="$PWD/dist/Restpad Dev.app"
if [ "$(plutil -extract CFBundleIdentifier raw "$DEV/Contents/Info.plist")" != "dev.openadam.restpad.dev" ] ||
   [ "$(plutil -extract CFBundleExecutable raw "$DEV/Contents/Info.plist")" != "RestpadDev" ] ||
   [ ! -x "$DEV/Contents/MacOS/RestpadDev" ] ||
   [ ! -s "$DEV/Contents/Resources/AppIcon.icns" ] ||
   [ ! -s "$DEV/Contents/Resources/DualSenseLineArt.png" ]; then
    echo "Invalid development app identity, executable, icon, or artwork" >&2
    exit 1
fi
codesign --verify --deep --strict "$DEV"

echo "=== 4. Rendering Retina @2x screenshot smoke checks ==="
SHOT_DIR="$(mktemp -d "${TMPDIR:-/tmp}/restpad-shots.XXXXXX")"
trap 'rm -rf "$SHOT_DIR"' EXIT
"$DEV/Contents/MacOS/RestpadDev" --render-screenshots "$SHOT_DIR"
python3 - "$SHOT_DIR" <<'PY'
import pathlib, struct, sys
root = pathlib.Path(sys.argv[1])
expected = {
    "stage-minimal.png": 2120,
    "stage-construct-ripple.png": 2120,
    "stage-floating-sketch.png": 2120,
    "stage-floating-sketch-tilted.png": 2120,
    "stage-sunset-horizon.png": 2120,
    "stage-vernier.png": 2120,
    "stage-magnetic-field.png": 2120,
    "stage-celestial-astrolabe.png": 2120,
    "stage-aero-contours.png": 2120,
    "stage-caustic-prism.png": 2120,
    "stage-lissajous-harmonic.png": 2120,
    "stage-ballistic-reticle.png": 2120,
    "stage-spirit-horizon.png": 2120,
    "stage-arcane-astrolabe.png": 2120,
    "stage-trilane-manifold.png": 2120,
    "stage-hex-frontier.png": 2120,
    "stage-wilderness-isolines.png": 2120,
    "stage-gallery-strip.png": 2120,
    "stage-gear-whisper.png": 2120,
    "stage-key-popover.png": 2120,
    "stage-settings-modal.png": 2120,
    "stage-settings-modal-en.png": 2120,
    "stage-keymap-modal.png": 2120,
    "stage-key-popover-en.png": 2120,
    "stage-gallery-strip-en.png": 2120,
    "stage-bluetooth-modal.png": 2120,
    "stage-accessibility-modal.png": 2120,
    "floating-drag-capsule.png": 1440,
    "detail-zoom-inspection.png": 1440,
    "menubar-popover.png": 672,
    "app-icon-preview.png": 640,
}
for name, min_w in expected.items():
    path = root / name
    assert path.exists(), f"missing screenshot: {name}"
    data = path.read_bytes()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", name
    w, h = struct.unpack(">II", data[16:24])
    assert w >= min_w and h > 0, (name, w, h)
print(f"Screenshot smoke checks PASS ({len(expected)} Retina @2x PNGs)")
PY

echo "ALL CHECKS PASSED"
