#!/bin/zsh
set -euo pipefail

PROJECT_ROOT="${0:A:h:h}"
DIST_DIR="$PROJECT_ROOT/dist"
APP_BUNDLE="$DIST_DIR/ProxyControl.app"
DMG_PATH="$DIST_DIR/ProxyControl-macOS-arm64.dmg"
STAGING_DIR="$(/usr/bin/mktemp -d /tmp/proxy-control-dmg.XXXXXX)"

cleanup() {
  if [[ "$STAGING_DIR" == /tmp/proxy-control-dmg.* && -d "$STAGING_DIR" ]]; then
    /bin/rm -rf "$STAGING_DIR"
  fi
}
trap cleanup EXIT

"$PROJECT_ROOT/scripts/build-app.zsh"

/bin/cp -R "$APP_BUNDLE" "$STAGING_DIR/代理中控.app"
/bin/ln -s /Applications "$STAGING_DIR/Applications"
/bin/mkdir -p "$DIST_DIR"
/bin/rm -f "$DMG_PATH"

/usr/bin/hdiutil create \
  -volname "代理中控" \
  -srcfolder "$STAGING_DIR" \
  -ov \
  -format UDZO \
  "$DMG_PATH"

/usr/bin/hdiutil verify "$DMG_PATH"
print "$DMG_PATH"
