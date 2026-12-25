#!/bin/sh
# A regular build only ever produces the isolated development app (`dist/Restpad Dev.app`).
# Pass `--install` to atomically build, persistently sign, and install `~/Applications/Restpad.app`.
set -eu

cd "$(dirname "$0")/.."

INSTALL=0
RELEASE_ZIP=""
case "$#:${1:-}" in
    0:)
        DIR="$PWD/dist"
        NAME="Restpad Dev"
        EXE="RestpadDev"
        ID="dev.openadam.restpad.dev"
        ;;
    1:--install)
        INSTALL=1
        DIR="$HOME/Applications"
        NAME="Restpad"
        EXE="Restpad"
        ID="dev.openadam.restpad"
        ;;
    2:--release-zip)
        case "$2" in
            /*) RELEASE_ZIP="$2" ;;
            *) RELEASE_ZIP="$PWD/$2" ;;
        esac
        DIR="$(dirname "$RELEASE_ZIP")"
        NAME="Restpad"
        EXE="Restpad"
        ID="dev.openadam.restpad"
        ;;
    *)
        echo "usage: $0 [--install | --release-zip <output.zip>]" >&2
        exit 2
        ;;
esac

TARGET="$DIR/$NAME.app"
if [ -z "$RELEASE_ZIP" ] && { [ -L "$TARGET" ] || { [ -e "$TARGET" ] &&
    [ "$(plutil -extract CFBundleIdentifier raw "$TARGET/Contents/Info.plist" 2>/dev/null || true)" != "$ID" ]; }; }; then
    echo "Refusing to replace unrelated app or symlink at $TARGET" >&2
    exit 1
fi

swift build -c release --arch arm64 --product Restpad
BIN="$(swift build -c release --arch arm64 --show-bin-path)"

mkdir -p "$DIR"
STAGE="$(mktemp -d "$DIR/.restpad-stage.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT

APP="$STAGE/$NAME.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
install -m 755 "$BIN/Restpad" "$APP/Contents/MacOS/$EXE"
install -m 644 "$PWD/Resources/DualSenseLineArt.png" "$APP/Contents/Resources/DualSenseLineArt.png"

ICONS="$STAGE/AppIcon.iconset"
mkdir -p "$ICONS"

cat Sources/RestpadCore/RestpadIcon.swift - <<'SWIFT' | swift -package-name Restpad - "$ICONS"
let outDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

for base in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        let name = "icon_\(base)x\(base)\(suffix).png"
        guard let data = renderRestpadIcon(px: base * scale) else {
            throw CocoaError(.fileWriteUnknown, userInfo: [NSFilePathErrorKey: name])
        }
        try data.write(to: outDir.appendingPathComponent(name))
    }
}
SWIFT

iconutil -c icns "$ICONS" -o "$APP/Contents/Resources/AppIcon.icns"

cat >"$APP/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key><string>zh_CN</string>
    <key>CFBundleExecutable</key><string>$EXE</string>
    <key>CFBundleIdentifier</key><string>$ID</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>CFBundleName</key><string>$NAME</string>
    <key>CFBundleDisplayName</key><string>$NAME</string>
    <key>CFBundleIconFile</key><string>AppIcon.icns</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.5.0</string>
    <key>CFBundleVersion</key><string>5</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSBluetoothAlwaysUsageDescription</key><string>用于免说明书自动发现、重连并配对你的 PS5 DualSense 蓝牙手柄。</string>
</dict>
</plist>
EOF

# Keep production signing credentials separate from runtime config (`~/Library/Application Support/Restpad/config.json`)
# so resetting user settings never invalidates the persistent certificate leaf pinned by macOS Accessibility TCC.
SIGN_DIR="$HOME/Library/Application Support/RestpadSigning"
LEGACY_SIGN_DIR="$HOME/Library/Application Support/Restpad/signing"
SIGN_KC="$SIGN_DIR/restpad-dev.keychain-db"
SIGN_PASS_FILE="$SIGN_DIR/.pass"
SIGN_CN="Restpad Local Signer"
MIGRATED_SIGNING=0

ensure_local_signer() {
    mkdir -p "$SIGN_DIR"
    chmod 700 "$SIGN_DIR"

    if [ ! -f "$SIGN_KC" ] || [ ! -f "$SIGN_PASS_FILE" ]; then
        if [ -f "$LEGACY_SIGN_DIR/restpad-dev.keychain-db" ] && [ -f "$LEGACY_SIGN_DIR/.pass" ]; then
            cp -p "$LEGACY_SIGN_DIR/restpad-dev.keychain-db" "$SIGN_KC"
            cp -p "$LEGACY_SIGN_DIR/.pass" "$SIGN_PASS_FILE"
            chmod 600 "$SIGN_KC" "$SIGN_PASS_FILE"
            MIGRATED_SIGNING=1
        fi
    fi

    if [ ! -f "$SIGN_KC" ] || [ ! -f "$SIGN_PASS_FILE" ]; then
        OLD_KCS_FILE="$STAGE/old_keychains.txt"
        security list-keychains -d user | sed -E 's/^[[:space:]]*"(.*)"$/\1/' > "$OLD_KCS_FILE"

        KC_PASS="$(openssl rand -hex 24)"
        umask 077
        printf '%s' "$KC_PASS" > "$SIGN_PASS_FILE"
        chmod 600 "$SIGN_PASS_FILE"

        openssl req -x509 -newkey rsa:2048 -nodes \
            -keyout "$STAGE/signer.key" \
            -out "$STAGE/signer.crt" \
            -days 3650 \
            -subj "/CN=$SIGN_CN" \
            -addext "keyUsage=critical,digitalSignature" \
            -addext "extendedKeyUsage=critical,codeSigning" >/dev/null 2>&1
        openssl pkcs12 -export \
            -out "$STAGE/signer.p12" \
            -inkey "$STAGE/signer.key" \
            -in "$STAGE/signer.crt" \
            -passout "pass:$KC_PASS" >/dev/null 2>&1

        rm -f "$SIGN_KC"
        security create-keychain -p "$KC_PASS" "$SIGN_KC" >/dev/null
        security set-keychain-settings "$SIGN_KC" >/dev/null
        security unlock-keychain -p "$KC_PASS" "$SIGN_KC" >/dev/null
        security import "$STAGE/signer.p12" -k "$SIGN_KC" -P "$KC_PASS" -T /usr/bin/codesign >/dev/null

        if [ -s "$OLD_KCS_FILE" ]; then
            tr '\n' '\0' < "$OLD_KCS_FILE" | xargs -0 security list-keychains -d user -s >/dev/null
        fi
    fi

    KC_PASS="$(cat "$SIGN_PASS_FILE")"
    security unlock-keychain -p "$KC_PASS" "$SIGN_KC" >/dev/null
    codesign --force --keychain "$SIGN_KC" --sign "$SIGN_CN" "$APP"
}

if [ "$INSTALL" -eq 1 ]; then
    ensure_local_signer
else
    codesign --force --sign - "$APP"
fi
codesign --verify --deep --strict "$APP"

if [ -n "$RELEASE_ZIP" ]; then
    rm -f "$RELEASE_ZIP"
    /usr/bin/ditto -c -k --sequesterRsrc --keepParent "$APP" "$RELEASE_ZIP"
    echo "Built release archive: $RELEASE_ZIP"
    exit 0
fi

if [ "$INSTALL" -eq 1 ] && [ "$MIGRATED_SIGNING" -eq 1 ] && [ -d "$LEGACY_SIGN_DIR" ]; then
    rm -rf "$LEGACY_SIGN_DIR"
fi

RUNNING_INFO=""
if [ "$INSTALL" -eq 1 ]; then
    RUNNING_INFO=$(swift - "$ID" <<'SWIFT'
import AppKit
import CoreGraphics
import Foundation

let bundleId = CommandLine.arguments[1]
let windows = (CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]]) ?? []

for app in NSRunningApplication.runningApplications(withBundleIdentifier: bundleId) {
    let pid = app.processIdentifier
    let visible = windows.contains { info in
        guard let owner = info[kCGWindowOwnerPID as String] as? Int32, owner == pid,
              let layer = info[kCGWindowLayer as String] as? Int, layer == 0,
              let bounds = info[kCGWindowBounds as String] as? [String: Any],
              let height = bounds["Height"] as? Double else {
            return false
        }
        return height >= 120
    }
    print("\(pid) \(visible ? 1 : 0)")
}
SWIFT
    )
fi

# Atomically swap the bundle once verification passes so the previous app stays intact until ready.
if [ -e "$TARGET" ]; then
    swift - "$TARGET" "$APP" <<'SWIFT'
import Foundation
let urls = CommandLine.arguments.dropFirst().map { URL(fileURLWithPath: $0) }
_ = try FileManager.default.replaceItemAt(urls[0], withItemAt: urls[1])
SWIFT
else
    mv "$APP" "$TARGET"
fi
touch "$TARGET"

if [ "$INSTALL" -eq 1 ]; then
    if [ -n "$RUNNING_INFO" ]; then
        printf '%s\n' "$RUNNING_INFO" | while read -r OLD_PID WIN_FLAG; do
            [ -n "$OLD_PID" ] || continue
            kill -TERM "$OLD_PID" 2>/dev/null || true
            i=0
            while kill -0 "$OLD_PID" 2>/dev/null && [ "$i" -lt 30 ]; do
                sleep 0.1
                i=$((i + 1))
            done
            if kill -0 "$OLD_PID" 2>/dev/null; then
                kill -KILL "$OLD_PID" 2>/dev/null || true
                sleep 0.2
            fi
        done
    fi

    # Remove legacy repo-local dist/Restpad.app once the installed bundle is in ~/Applications.
    if [ -d "$PWD/dist/Restpad.app" ]; then
        rm -rf "$PWD/dist/Restpad.app"
    fi

    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$TARGET"
    mdimport -i "$TARGET" >/dev/null 2>&1 || true

    if [ -n "$RUNNING_INFO" ]; then
        if printf '%s\n' "$RUNNING_INFO" | awk '$2 == 1 { found = 1 } END { exit(found ? 0 : 1) }'; then
            /usr/bin/open -g "$TARGET"
        else
            /usr/bin/open -g "$TARGET" --args --background
        fi
    fi
fi

echo "Built: $TARGET"
