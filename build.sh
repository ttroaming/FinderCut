#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
# 模块缓存保留在 .build，首次编译较慢，之后很快
mkdir -p .build/cache-test .build/cache-app
FLAGS=(-swift-version 5 -target "$(uname -m)-apple-macosx14.0")
swiftc "${FLAGS[@]}" -module-cache-path .build/cache-test Sources/CutState.swift Tests/main.swift -o .build/tests & T=$!
swiftc -O "${FLAGS[@]}" -module-cache-path .build/cache-app Sources/*.swift -o .build/FinderCut & A=$!
wait $T; wait $A
.build/tests
APP="剪切助手.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
cp .build/FinderCut "$APP/Contents/MacOS/FinderCut"
cat > "$APP/Contents/Info.plist" <<'P'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.findercut</string>
<key>CFBundleName</key><string>剪切助手</string>
<key>CFBundleExecutable</key><string>FinderCut</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>1.2</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
</dict></plist>
P
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
echo "完成：$APP"
