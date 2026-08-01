#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="${0:A:h:h}"
EXTERNAL_VOLUME="/Volumes/SN580 1TB Media"
DIST_DIR="$PROJECT_ROOT/dist"
APP_BUNDLE="$DIST_DIR/ProxyControl.app"
EXECUTABLE_SOURCE="$PROJECT_ROOT/.build/arm64-apple-macosx/release/ProxyControlApp"

if [[ "${GITHUB_ACTIONS:-false}" != "true" && ! -d "$EXTERNAL_VOLUME" ]]; then
  print -u2 "SN580 1TB Media 未挂载，停止持久构建。"
  exit 1
fi

/usr/bin/swift build \
  --package-path "$PROJECT_ROOT" \
  --configuration release \
  --arch arm64

if [[ ! -x "$EXECUTABLE_SOURCE" ]]; then
  print -u2 "Release 可执行文件不存在：$EXECUTABLE_SOURCE"
  exit 1
fi

if [[ "$APP_BUNDLE" != "$PROJECT_ROOT/dist/ProxyControl.app" ]]; then
  print -u2 "App 输出路径校验失败。"
  exit 1
fi

/bin/rm -rf "$APP_BUNDLE"
/bin/mkdir -p "$APP_BUNDLE/Contents/MacOS" "$APP_BUNDLE/Contents/Resources"
/bin/cp "$EXECUTABLE_SOURCE" "$APP_BUNDLE/Contents/MacOS/ProxyControlApp"

/bin/cat > "$APP_BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleDevelopmentRegion</key>
  <string>zh-Hans</string>
  <key>CFBundleDisplayName</key>
  <string>代理中控</string>
  <key>CFBundleExecutable</key>
  <string>ProxyControlApp</string>
  <key>CFBundleIdentifier</key>
  <string>com.fionn.proxy-control</string>
  <key>CFBundleInfoDictionaryVersion</key>
  <string>6.0</string>
  <key>CFBundleName</key>
  <string>ProxyControl</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.0-alpha</string>
  <key>CFBundleVersion</key>
  <string>1</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSAppleEventsUsageDescription</key>
  <string>代理中控需要只读识别星云当前节点，并在用户点击后启动受保护的 Terminal 会话。</string>
  <key>NSHumanReadableCopyright</key>
  <string>Copyright © 2026 Fionn</string>
</dict>
</plist>
PLIST

/usr/bin/plutil -lint "$APP_BUNDLE/Contents/Info.plist"
/usr/bin/codesign --force --deep --sign - "$APP_BUNDLE"
/usr/bin/codesign --verify --deep --strict "$APP_BUNDLE"

print "$APP_BUNDLE"
