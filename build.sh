#!/bin/sh
# CarDeck —— 编译 + 打包未签名 ipa
# 依赖：Alpine clang 19、ld64.lld、ldid、iPhoneOS27.2.sdk（/workspace/ios/sdk）
# 速度：UIKit PCH + 内容寻址对象缓存 + 增量 + 并行。开发默认 -O0，release 用 -O1。
# 用法：sh build.sh [clean|release|clean-release|distclean]
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
cd "$HERE"
SDK=${SDK:-/workspace/ios/sdk/iPhoneOS27.2.sdk}
CX=$SDK/System/Cryptexes/OS/System/Library
F="-F$SDK/System/Library/Frameworks -F$SDK/System/Library/PrivateFrameworks -F$SDK/System/Library/SubFrameworks -F$CX/Frameworks"
TARGET="-target arm64-apple-ios15.0 -isysroot $SDK $F"

SRCS="main CCAPI SettingsVC StatusVC CCControl ControlVC CCEstimator CCChart CCAnim DataVC
      UZDesignTokens UZVehicleStatus UZVehicleStatus+Live UZStore UZWidgets UZScrollPage
      UZRingProgressView UZVoltageChartView UZCarBodyView UZChartAnim UZProbeChartView
      UZCellStripView UZOverviewViewController UZBatteryViewController UZHealthViewController
      UZMoreViewController UZStatusViewController UZMeViewController UZFieldMapVC UZFieldMap
      UZPage UZBatteryPage CCTile UZTrackView UZVehicleInfoPage UZLocationPage
      UZMainTabBarController UZTheme CarDeckWebVC CCSession
      UZLivePush UZBackgroundRefresh UZChargeLog
      UZBlocks UZDashPage UZConditionPage UZControlPage UZEnergyPage UZMinePage
      UZRouteViewController"

MODE=fast
case "$1" in
  clean) rm -rf build; echo "已清理（对象缓存保留）" ;;
  distclean) rm -rf build .cache; echo "已彻底清理（含缓存）" ;;
  release) MODE=release ;;
  clean-release) rm -rf build; MODE=release; echo "已清理（对象缓存保留）" ;;
esac
OPT=-O0
[ "$MODE" = "release" ] && OPT=-O1
START=$(date +%s)

echo "[0/5] 防回归自检"
fail() { echo "  ✗ $1"; exit 1; }
grep -q "AllowedCharacters:NSCharacterSet.URLQueryAllowedCharacterSet" CCControl.m && fail "CCControl.m 里又在用 URLQueryAllowedCharacterSet（base64 的 + 会被服务端吃成空格）"
grep -q "StrictEnc" CCControl.m || fail "CCControl.m 缺 StrictEnc"
grep -q '@"verifyCode": v1' CCControl.m || fail "s1 少了 verifyCode"
grep -q 'plain\[@"verifyCode"\]' CCControl.m || fail "s2 少了 verifyCode"
grep -q 'plain\[@"type"\]' CCControl.m || fail "s2 少了 type"
grep -q 'getControlInfo?carId' CCControl.m || fail "轮询接口不见了"
grep -q "UZControlPage" UZMainTabBarController.m || fail "UZControlPage 没加进 TabBar，控车页会被隐藏"
grep -A2 "^void UZPin" UZWidgets.m | grep -q "addSubview" || fail "UZPin 没有 addSubview（会因无共同祖先崩溃）"
# 6) 约束里的三元表达式会被解析成"先建约束再判断"，导致约束不激活 → 卡片高度 0 → 重叠
if grep -rnE 'constraint[A-Za-z]*:[^();]*\?' *.m >/dev/null 2>&1; then
  grep -rnE 'constraint[A-Za-z]*:[^();]*\?' *.m
  fail "约束参数里出现三元表达式（请先算成常量再传）"
fi
# 7) 渐变图层不能被 layoutSubviews 里的 layer.frame 改写（会挪到父视图原点，卡片全叠左上角）
if grep -rnE '^[^/]*layer\.frame *= *(self\.)?bounds' *.m >/dev/null 2>&1; then
  fail "别在 layoutSubviews 里写 layer.frame = bounds"
fi
echo "  ✓ 通过"

rm -rf "build/Payload/CarStatus.app"
mkdir -p build/obj "build/Payload/CarDeck.app"
APP="$HERE/build/Payload/CarDeck.app"

echo "[1/5] 编译（PCH + 增量 + 并行，$OPT）"
JOBS=$( (sysctl -n hw.ncpu 2>/dev/null || getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4) )
[ "$JOBS" -gt 6 ] && JOBS=6
OBJ="$HERE/build/obj"
CACHE="$HERE/.cache"
PCH="$CACHE/Prefix.pch.pch"
mkdir -p "$OBJ" "$CACHE/obj" "$CACHE/deps"
if [ ! -f "$PCH" ] || [ Prefix.pch -nt "$PCH" ] || [ "$(cat "$CACHE/pchopt" 2>/dev/null)" != "$OPT" ]; then
  echo "  预编译 UIKit 头（仅首次/换优化级别，约 25s）"
  rm -f "$OBJ"/*.o
  clang $TARGET -fobjc-arc $OPT -x objective-c-header Prefix.pch -o "$PCH" || { echo "  ✗ PCH 编译失败"; exit 1; }
  printf '%s' "$OPT" > "$CACHE/pchopt"
fi
PCH_ID=$(sha256sum "$PCH" | cut -d' ' -f1)
CC_ID=$(clang --version | head -1)
printf '%s\n' $SRCS | xargs -P "$JOBS" -I{} sh "$HERE/build_one.sh" "$HERE/{}.m" "$OBJ" "$TARGET" "$PCH" "$HERE" "$OPT" "$PCH_ID" "$CACHE/obj" "$CACHE/deps" "$CC_ID" || { echo "  ✗ 编译失败"; exit 1; }

echo "[2/5] 链接"
ld64.lld -arch arm64 -platform_version ios 15.0 27.2 -syslibroot "$SDK" $F \
  -o "$APP/CarDeck" "$HERE"/build/obj/*.o \
  -framework UIKit -framework Foundation -framework CoreGraphics -framework QuartzCore -framework Security -framework WebKit -framework CoreLocation -framework MapKit -framework AVFoundation -framework BackgroundTasks \
  -lSystem.B -e _main

echo "[3/5] 组装 + ad-hoc 签名"
cp "${INFO_PLIST:-$HERE/Info.plist}" "$APP/Info.plist"
printf 'APPL????' > "$APP/PkgInfo"
mkdir -p "$APP/web"
# web/ 整个目录进包：index.html + assets/car/* 车模图层
cp -R "$HERE/web/." "$APP/web/"
rm -f "$APP/web/index.html.bak"
cp "$HERE"/Icon-60@2x.png "$HERE"/Icon-60@3x.png "$HERE"/Icon-76.png "$HERE"/Icon-76@2x.png "$HERE"/Icon-83.5@2x.png "$APP/"
find "$APP" -maxdepth 1 -type f -exec chmod 644 {} \;
chmod 755 "$APP/web"
find "$APP/web" -type f -exec chmod 644 {} \;
find "$APP/web" -type d -exec chmod 755 {} \;
ldid -S "$APP/CarDeck"
chmod 755 "$APP/CarDeck"

echo "[4/5] 打包"
rm -f "$HERE/build/CarDeck.ipa"
python3 - "$HERE/build" "$HERE/build/CarDeck.ipa" <<'PYZIP'
import sys, os, zipfile
root, out = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
    for base, dirs, files in os.walk(os.path.join(root, 'Payload')):
        rel = os.path.relpath(base, root).replace(os.sep, '/')
        zi = zipfile.ZipInfo(rel + '/', (2026, 11, 24, 0, 0, 0))
        zi.external_attr = (0o40755 << 16) | 0x10
        z.writestr(zi, b'')
        for f in sorted(files):
            full = os.path.join(base, f)
            zi = zipfile.ZipInfo(rel + '/' + f, (2026, 11, 24, 0, 0, 0))
            zi.external_attr = (0o100755 if f == 'CarDeck' else 0o100644) << 16
            zi.compress_type = zipfile.ZIP_DEFLATED
            z.writestr(zi, open(full, 'rb').read())
print('ipa bytes:', os.path.getsize(out))
PYZIP
echo "[5/5] 完成（$(( $(date +%s) - START ))s）"
ls -l "$HERE/build/CarDeck.ipa"
