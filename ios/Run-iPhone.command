#!/bin/zsh
set -eu
set -o pipefail
cd "$(dirname "$0")"
if ! xcodebuild -checkFirstLaunchStatus >/dev/null 2>&1; then
    echo '请先打开 Xcode，完成首次启动设置。'
    exit 1
fi
device=$(xcrun simctl list devices available -j | /usr/bin/python3 -c '
import json, sys
devices = json.load(sys.stdin)["devices"]
phones = [d for key in reversed(devices) if ".iOS-" in key for d in devices[key] if d["name"].startswith("iPhone")]
if not phones:
    sys.exit("尚无 iPhone 模拟器。请先在 Xcode 的 Settings → Components 中安装 iOS 运行时。")
chosen = next((p for p in phones if p["state"] == "Booted"), None)
if chosen is None:
    chosen = next((p for p in phones if p["name"].endswith(" Pro")), phones[0])
print(chosen["udid"])
')
echo '正在启动 iPhone 模拟器…'
xcrun simctl bootstatus "$device" -b
# Xcode 27 may run the Simulator through Device Hub without a standalone
# Simulator.app. The simctl launch below remains sufficient to start the app.
if ! open -a Simulator --args -CurrentDeviceUDID "$device" 2>/dev/null; then
    echo '未找到独立 Simulator.app，继续使用已启动的模拟器设备。'
fi
build=$(mktemp -d "$TMPDIR/LvPai-build.XXXXXXXX")
trap 'rm -rf -- "$build"' EXIT
echo '正在构建律拍…'
xcodebuild -quiet -project LvPai.xcodeproj -scheme LvPai -configuration Debug \
    -destination "platform=iOS Simulator,id=$device" -derivedDataPath "$build" build
xcrun simctl install "$device" "$build/Build/Products/Debug-iphonesimulator/LvPai.app"
xcrun simctl launch --terminate-running-process "$device" cn.lvpai.practice "$@"
echo '律拍已在 iPhone 模拟器上启动。'
