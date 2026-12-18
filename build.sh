#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
APP="少年先生的节气"
BUNDLE="$ROOT/$APP.app"
VERSION="1.0.21"
ACTOOL="/Applications/Xcode.app/Contents/Developer/usr/bin/actool"

# 节气时刻表是生成产物（约 3600 个时刻），仓库不存放，首次构建自动生成
if [ ! -f "$ROOT/Sources/SolarTermData.swift" ]; then
  echo "==> 生成节气数据表"
  python3 "$ROOT/tools/gen_terms.py" || {
    echo "生成失败：请先执行 pip3 install ephem"; exit 1; }
fi

# 图标母版（1024×1024 JPEG）体积较大，仓库里只放 base64 文本时构建会自动解码；
# 若仓库中没有母版（干净 clone），回退到 makeicon.swift 画的备用图标
ICONSRC="$ROOT/Assets"
HAVE_ART=1
for n in light dark; do
  if [ -f "$ICONSRC/icon-$n.jpg" ] || [ -f "$ICONSRC/icon-$n.jpg.b64" ]; then
    if [ ! -f "$ICONSRC/icon-$n.jpg" ]; then
      echo "==> 解码图标母版 icon-$n"
      base64 -D -i "$ICONSRC/icon-$n.jpg.b64" -o "$ICONSRC/icon-$n.jpg"
    fi
  else
    HAVE_ART=0
  fi
done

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
    <key>CFBundleIconName</key><string>AppIcon</string>
    <key>CFBundleShortVersionString</key><string>$VERSION</string>
    <key>CFBundleVersion</key><string>$VERSION</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSHumanReadableCopyright</key><string>少年先生</string>
</dict>
</plist>
PLIST

if [ "$HAVE_ART" = "1" ]; then
  echo "==> 生成图标（Icon Composer 文档：浅色 / 深色两套，随系统外观切换）"
  ICONPKG="$ROOT/build/AppIcon.icon"
  rm -rf "$ICONPKG"
  mkdir -p "$ICONPKG/Assets"
  cp "$ICONSRC/AppIcon.icon/icon.json" "$ICONPKG/icon.json"
  sips -s format png -z 1024 1024 "$ICONSRC/icon-light.jpg" --out "$ICONPKG/Assets/icon-light.png" >/dev/null
  sips -s format png -z 1024 1024 "$ICONSRC/icon-dark.jpg"  --out "$ICONPKG/Assets/icon-dark.png"  >/dev/null

  ICONOUT="$ROOT/build/iconout"
  rm -rf "$ICONOUT"; mkdir -p "$ICONOUT"
  "$ACTOOL" "$ICONPKG" \
    --compile "$ICONOUT" \
    --platform macosx \
    --minimum-deployment-target 13.0 \
    --app-icon AppIcon \
    --include-all-app-icons \
    --output-partial-info-plist "$ICONOUT/partial.plist" >/dev/null
  cp "$ICONOUT/Assets.car" "$BUNDLE/Contents/Resources/Assets.car"
  if [ -f "$ICONOUT/AppIcon.icns" ]; then
    cp "$ICONOUT/AppIcon.icns" "$BUNDLE/Contents/Resources/AppIcon.icns"
  fi
else
  echo "==> 未找到图标母版，使用 makeicon.swift 绘制备用图标"
  ICONSET="$ROOT/build/AppIcon.iconset"
  rm -rf "$ICONSET"
  swiftc -O "$ROOT/makeicon.swift" -o "$ROOT/build/makeicon" >/dev/null 2>&1
  "$ROOT/build/makeicon" "$ICONSET" >/dev/null
  iconutil -c icns "$ICONSET" -o "$BUNDLE/Contents/Resources/AppIcon.icns"
fi

echo "==> 签名"
codesign --force --sign - --timestamp=none "$BUNDLE" >/dev/null 2>&1 || true

touch "$BUNDLE"
echo "==> 完成: $BUNDLE"
