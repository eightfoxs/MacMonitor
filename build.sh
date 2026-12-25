#!/bin/bash
# 不依赖 SwiftPM / Xcode，直接用 swiftc 编译并打包成 .app
# 用法：./build.sh          编译到 build/MacMonitor.app
#       ./build.sh run      编译并启动
#       ./build.sh install  编译、安装到 /Applications 并启动（开机自启需要固定路径）
#       ./build.sh dmg      编译并打包成可拖拽安装的 DMG（build/MacMonitor-v<版本>-arm64.dmg）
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
    dmg)
        VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
        DMG="build/MacMonitor-v${VERSION}-arm64.dmg"
        STAGE="build/dmg-stage"
        rm -rf "$STAGE" "$DMG"
        mkdir -p "$STAGE"
        cp -R "$APP" "$STAGE/"
        ln -s /Applications "$STAGE/Applications"
        cat <<'EOF' > "$STAGE/首次打开必读.txt"
MacMonitor 安装说明 / Installation Guide

1. 将 MacMonitor.app 拖动到 Applications（应用程序）文件夹中。
   Drag MacMonitor.app into the Applications folder.

2. 若首次打开提示「已损坏，无法打开」或「无法验证开发者」（因开源版本未进行
   Apple 开发者公证），请打开「终端（Terminal）」执行一次以下命令后重新打开：
   If macOS warns that the app is damaged or from an unidentified developer
   (unsigned open-source build), run this command once in Terminal:

   xattr -cr /Applications/MacMonitor.app

项目主页 / Project: https://github.com/eightfoxs/MacMonitor
EOF
        hdiutil create \
            -volname "MacMonitor" \
            -srcfolder "$STAGE" \
            -ov -format UDZO \
            "$DMG"
        rm -rf "$STAGE"
        echo "已生成 $DMG"
        ;;
esac
