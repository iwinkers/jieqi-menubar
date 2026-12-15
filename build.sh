#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="少年先生的节气"
BUNDLE="$ROOT/$APP.app"
VERSION="1.0.0"

# 节气时刻表是生成产物（约 3600 个时刻），仓库不存放，首次构建自动生成
if [ ! -f "$ROOT/Sources/SolarTermData.swift" ]; then
  echo "==> 生成节气数据表"
  python3 "$ROOT/tools/gen_terms.py" || {
    echo "生成失败：请先执行 pip3 install ephem"; exit 1; }
fi

echo "==> 编译"
mkdir -p "$ROOT/build"
swiftc -O -swift-version 5 \
  -target arm64-apple-macosx13.0 \
  -o "$ROOT/build/$APP" \
  "$ROOT/Sources/"*.swift

echo "==> 组装 bundle"
rm -rf "$BUNDLE"
mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp "$ROOT/build/$APP" "$BUNDLE/Contents/MacOS/少年先生的节气"

cat > "$BUNDLE/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>$APP</string>
    <key>CFBundleDisplayName</key><string>$APP</string>
    <key>CFBundleExecutable</key><string>$APP</string>
    <key>CFBundleIdentifier</key><string>com.iwinkers.jieqi</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>少年先生</string>
</dict>
</plist>
PLIST

echo "==> 生成图标"
ICONSET="$ROOT/build/AppIcon.iconset"
rm -rf "$ICONSET"
swiftc -O "$ROOT/makeicon.swift" -o "$ROOT/build/makeicon" >/dev/null 2>&1
"$ROOT/build/makeicon" "$ICONSET" >/dev/null
iconutil -c icns "$ICONSET" -o "$BUNDLE/Contents/Resources/AppIcon.icns"

echo "==> 签名"
codesign --force --sign - --timestamp=none "$BUNDLE" >/dev/null 2>&1 || true

touch "$BUNDLE"
echo "==> 完成: $BUNDLE"
