#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

SIGN_IDENTITY="${SIGN_IDENTITY:-MacBatteryTray Local Signing}"
APP_DIR="build/FocusTime.app"
WIDGET_DIR="$APP_DIR/Contents/PlugIns/FocusTimeWidget.appex"

rm -rf build
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources" "$WIDGET_DIR/Contents/MacOS"

cp AppInfo.plist "$APP_DIR/Contents/Info.plist"
cp WidgetInfo.plist "$WIDGET_DIR/Contents/Info.plist"

echo "==> Generating AppIcon.icns..."
swift make_icon.swift build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP_DIR/Contents/Resources/AppIcon.icns"

echo "==> Compiling FocusTime main app..."
swiftc -O -parse-as-library SharedModels.swift AppMain.swift StandaloneEntry.swift -o "$APP_DIR/Contents/MacOS/FocusTime"

echo "==> Compiling FocusTimeWidget extension..."
swiftc -O -parse-as-library -application-extension SharedModels.swift FocusWidget.swift -Xlinker -e -Xlinker _NSExtensionMain -o "$WIDGET_DIR/Contents/MacOS/FocusTimeWidget"

echo "==> Signing with '$SIGN_IDENTITY'..."
codesign --force --sign "$SIGN_IDENTITY" --entitlements Widget.entitlements "$WIDGET_DIR"
codesign --force --sign "$SIGN_IDENTITY" --entitlements App.entitlements "$APP_DIR"

if [[ "${1:-}" == "--install" ]]; then
    echo "==> Installing to /Applications/FocusTime.app..."
    launchctl bootout "gui/$(id -u)/com.local.FocusTime" 2>/dev/null || true
    rm -rf /Applications/FocusTime.app
    cp -R "$APP_DIR" /Applications/FocusTime.app
    touch /Applications/FocusTime.app
    /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/FocusTime.app
    pluginkit -a /Applications/FocusTime.app/Contents/PlugIns/FocusTimeWidget.appex
    pluginkit -e use -i com.local.FocusTime.Widget
    killall chronod NotificationCenter 2>/dev/null || true
    echo "==> Installed and widget registered!"
else
    echo "==> Built successfully at $APP_DIR (run './build.sh --install' to install)"
fi
