#!/bin/bash
# 不依赖 SwiftPM / Xcode，直接用 swiftc 编译并打包成 .app
# 用法：./build.sh          编译到 build/MacMonitor.app
#       ./build.sh run      编译并启动
#       ./build.sh install  编译、安装到 /Applications 并启动（开机自启需要固定路径）
set -euo pipefail
cd "$(dirname "$0")"

APP="build/MacMonitor.app"
HELPER_ID="com.macmonitor.MacMonitor.FanHelper"
HELPER_DIR="$APP/Contents/Library/LaunchServices"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$HELPER_DIR"

# 主程序：Sources/MacMonitor + Sources/Shared
find Sources/MacMonitor Sources/Shared -name '*.swift' -print0 | xargs -0 swiftc \
    -O -parse-as-library \
    -target arm64-apple-macos14.0 \
    -module-name MacMonitor \
    -o "$APP/Contents/MacOS/MacMonitor"

# 风扇助手（root 运行，写 SMC）：Sources/FanHelper + Sources/Shared
find Sources/FanHelper Sources/Shared -name '*.swift' -print0 | xargs -0 swiftc \
    -O \
    -target arm64-apple-macos14.0 \
    -module-name FanHelper \
    -o "$HELPER_DIR/$HELPER_ID"

cp Resources/Info.plist "$APP/Contents/Info.plist"
if [ -f Resources/AppIcon.icns ]; then
    cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
fi
# 先签内层的助手，再签整个 App（可通过 SIGN_IDENTITY 指定 Developer ID 证书，默认 ad-hoc 签名）
SIGN_IDENTITY="${SIGN_IDENTITY:--}"
codesign --force --sign "$SIGN_IDENTITY" --identifier "$HELPER_ID" "$HELPER_DIR/$HELPER_ID"
codesign --force --sign "$SIGN_IDENTITY" "$APP"
echo "已生成 $APP"

case "${1:-}" in
    run)
        pkill -x MacMonitor 2>/dev/null || true
        open "$APP"
        ;;
    install)
        pkill -x MacMonitor 2>/dev/null || true
        sleep 0.5
        rm -rf /Applications/MacMonitor.app
        cp -R "$APP" /Applications/
        echo "已安装到 /Applications/MacMonitor.app"
        open /Applications/MacMonitor.app
        ;;
esac
