#!/usr/bin/env bash
# ============================================================================
# iOS 端本地自检（不需要 Flutter SDK，装好 Xcode 即可运行）
# 用法： ./ios_check.sh
# 作用：在 pod install / flutter build ios 之前，先排除 plist 语法、权限键、
#       隐私合规接口、高德 pod、Key 占位、Bundle ID 等最常见的编译与上架问题。
# ============================================================================
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IOS="$ROOT/ios"
PASS=0; FAIL=0; WARN=0

ok()   { echo "  ✓ $1"; PASS=$((PASS + 1)); }
bad()  { echo "  ✗ $1"; FAIL=$((FAIL + 1)); }
warn() { echo "  ! $1"; WARN=$((WARN + 1)); }
has()  { grep -q "$1" "$2" 2>/dev/null; }
hasf() { grep -qF "$1" "$2" 2>/dev/null; }

PB="/usr/libexec/PlistBuddy"

echo ""
echo "── 1. plist 语法 ───────────────────────────────"
for f in "Runner/Info.plist" "Runner/PrivacyInfo.xcprivacy"; do
  if [ ! -f "$IOS/$f" ]; then bad "缺少 $f"; continue; fi
  if plutil -lint "$IOS/$f" >/dev/null 2>&1; then ok "$f 语法合法"; else bad "$f 语法错误"; fi
done

echo ""
echo "── 2. 原生骨架文件 ─────────────────────────────"
SKELETON=(
  "Runner.xcodeproj/project.pbxproj"
  "Flutter/Generated.xcconfig"
  "Flutter/AppFrameworkInfo.plist"
  "Runner/Runner-Bridging-Header.h"
  "Runner/Base.lproj/Main.storyboard"
  "Runner/Base.lproj/LaunchScreen.storyboard"
  "Runner/Assets.xcassets/AppIcon.appiconset/Contents.json"
)
for f in "${SKELETON[@]}"; do
  if [ -f "$IOS/$f" ]; then ok "$f"; else warn "$f 缺失 —— 先运行 ./setup.sh 生成骨架"; fi
done

echo ""
echo "── 3. 高德 CocoaPods 依赖 ───────────────────────"
for pod in AMapFoundation AMap3DMap AMapLocation AMapSearch; do
  if has "pod '$pod'" "$IOS/Podfile"; then ok "Podfile 声明 $pod"; else bad "Podfile 缺少 $pod"; fi
done
if hasf "config.build_settings['ENABLE_BITCODE']" "$IOS/Podfile"; then
  bad "Podfile 仍设置 ENABLE_BITCODE（Xcode 14+ 已移除）"
else
  ok "未残留 ENABLE_BITCODE"
fi
if has "platform :ios, '15.0'" "$IOS/Podfile"; then
  ok "部署目标 iOS 15.0（与 Runner.xcodeproj 一致）"
else
  bad "部署目标应为 iOS 15.0，请与 Runner.xcodeproj 的 IPHONEOS_DEPLOYMENT_TARGET 对齐"
fi
if has "'Profile' => :release" "$IOS/Podfile"; then
  ok "Profile 映射到 release（Flutter 3.4x 模板）"
else
  bad "Podfile 的 Profile 配置与官方模板不一致"
fi
if has "use_frameworks!" "$IOS/Podfile"; then
  ok "遵循官方模板 use_frameworks!"
else
  warn "Podfile 未启用 use_frameworks!，请确认与本机 Flutter 模板一致"
fi

echo ""
echo "── 4. Info.plist 权限与合规键 ───────────────────"
PLIST="$IOS/Runner/Info.plist"
for key in NSLocationWhenInUseUsageDescription NSLocationAlwaysAndWhenInUseUsageDescription \
           NSLocationTemporaryUsageDescriptionDictionary NSPhotoLibraryUsageDescription \
           NSCameraUsageDescription LSApplicationQueriesSchemes ITSAppUsesNonExemptEncryption \
           UIApplicationSceneManifest AMAPIOSKey; do
  if "$PB" -c "Print :$key" "$PLIST" >/dev/null 2>&1; then ok "存在 $key"; else bad "缺少 $key"; fi
done
if has "FullAccuracyForCheckin" "$PLIST"; then ok "精确定位场景 key 存在"; else bad "缺少 FullAccuracyForCheckin"; fi
if has "FullAccuracyForCheckin" "$ROOT/lib/services/location_service.dart"; then
  ok "Dart 侧 fullAccuracyPurposeKey 与 plist 一致"
else
  bad "Dart 侧未设置 fullAccuracyPurposeKey，iOS 14+ 精确定位申请会失败"
fi
if has "iosamap" "$PLIST"; then ok "可唤起高德地图 App"; else bad "LSApplicationQueriesSchemes 缺少 iosamap"; fi
if has "NSAllowsArbitraryLoads" "$PLIST"; then
  warn "仍全局放行 HTTP，上架可能被问询（已建议改为域名例外）"
else
  ok "ATS 仅使用域名例外"
fi
if has "YOUR_AMAP_IOS_KEY" "$PLIST"; then
  warn "Info.plist 仍是 Key 占位符 —— 地图会白屏，请填真实 Key"
else
  ok "已填写 iOS Key"
fi

echo ""
echo "── 5. AppDelegate 隐私合规与 Key ────────────────"
AD="$IOS/Runner/AppDelegate.swift"
for cls in MAMapView AMapLocationManager AMapSearchAPI; do
  if has "$cls.updatePrivacyShow" "$AD" && has "$cls.updatePrivacyAgree" "$AD"; then
    ok "$cls 已调用隐私合规接口"
  else
    bad "$cls 缺少隐私合规接口（会导致白屏 / 定位无回调）"
  fi
done
if has "AMAPIOSKey" "$AD"; then ok "Key 从 Info.plist 读取"; else bad "AppDelegate 未读取 AMAPIOSKey"; fi
if has "@main" "$AD" && has "FlutterImplicitEngineDelegate" "$AD"; then
  ok "AppDelegate 适配 Flutter 3.4x 隐式引擎桥接"
else
  bad "AppDelegate 仍是旧写法，插件不会注册（应为 @main + FlutterImplicitEngineDelegate）"
fi
if has "didInitializeImplicitFlutterEngine" "$AD" && has "engineBridge.pluginRegistry" "$AD"; then
  ok "插件通过 engineBridge.pluginRegistry 注册"
else
  bad "插件注册方式不正确"
fi
if has "@UIApplicationMain" "$AD"; then bad "残留 @UIApplicationMain（与 @main 冲突）"; fi

echo ""
echo "── 6. 隐私清单与 Bundle ID ──────────────────────"
if has "NSPrivacyAccessedAPITypeUserDefaults" "$IOS/Runner/PrivacyInfo.xcprivacy"; then
  ok "声明 UserDefaults required reason (CA92.1)"
else
  bad "隐私清单缺少 CA92.1"
fi
if has "NSPrivacyTracking" "$IOS/Runner/PrivacyInfo.xcprivacy"; then
  ok "声明不追踪用户"
else
  bad "隐私清单缺少 NSPrivacyTracking"
fi
if [ -f "$IOS/Runner.xcodeproj/project.pbxproj" ]; then
  if has "PrivacyInfo.xcprivacy" "$IOS/Runner.xcodeproj/project.pbxproj"; then
    ok "隐私清单已加入 Copy Bundle Resources"
  else
    warn "隐私清单尚未被 Xcode 工程引用 —— 运行 pod install 会自动补上"
  fi
fi
if [ -f "$IOS/Runner.xcodeproj/project.pbxproj" ]; then
  if has "com.suiyuan.travel" "$IOS/Runner.xcodeproj/project.pbxproj"; then
    ok "Bundle ID 与高德 Key 绑定一致：com.suiyuan.travel"
  else
    bad "project.pbxproj 中 Bundle ID 不是 com.suiyuan.travel"
  fi
fi

echo ""
echo "── 7. 高德插件本地补丁 ──────────────────────────"
# 官方插件停在 2021 年，与 Flutter 3.47 / AMapLocation 2.12 不兼容，
# 已改为 third_party/ 下的补丁副本，这里逐条校验补丁仍在位。
for pkg in amap_flutter_base amap_flutter_map amap_flutter_location; do
  if [ -d "$ROOT/third_party/$pkg" ]; then ok "补丁副本存在：third_party/$pkg"
  else bad "缺少补丁副本 third_party/$pkg（否则编译必失败）"; fi
done
if has "amap_flutter_map:" "$ROOT/pubspec.yaml" && has "path: third_party/amap_flutter_map" "$ROOT/pubspec.yaml"; then
  ok "dependency_overrides 指向本地补丁"
else
  bad "pubspec.yaml 缺少 dependency_overrides，会回退到不兼容的官方包"
fi
_left=$(grep -rl "hashValues" "$ROOT/third_party/amap_flutter_base/lib" "$ROOT/third_party/amap_flutter_map/lib" 2>/dev/null | wc -l | tr -d ' ')
if [ "$_left" = "0" ]; then ok "hashValues 已全部替换为 Object.hash"
else bad "$_left 个文件仍在用已移除的 hashValues()"; fi
# 只匹配真正的代码行，补丁注释里也出现了该选择器名，直接 grep 会误判
_code_hits=$(grep -n "setReGeocodeLanguage:" "$ROOT/third_party/amap_flutter_location/ios/Classes/AMapFlutterLocationPlugin.m" 2>/dev/null \
             | grep -v -E "^[0-9]+: *//" | wc -l | tr -d ' ')
if [ "$_code_hits" = "0" ]; then
  ok "定位插件已移除废弃的语言设置调用"
else
  bad "定位插件仍有 $_code_hits 处调用 AMapLocation 2.12 已删除的 setReGeocodeLanguage:"
fi

echo ""
echo "── 8. 真机连接与签名 ────────────────────────────"
_DEV=$(xcrun devicectl list devices 2>/dev/null | grep -i "connected" | head -1)
if [ -n "$_DEV" ]; then
  ok "已连接设备：$(echo "$_DEV" | awk -F'  +' '{print $1}')"
  _PROF=$(ls -1 "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" 2>/dev/null | wc -l | tr -d ' ')
  if [ "$_PROF" -gt 0 ]; then ok "已缓存描述文件 $_PROF 个"; else warn "尚无描述文件（需 Xcode 登录 Apple ID）"; fi
else
  warn "未检测到已连接的真机（模拟器调试可忽略）"
fi

echo ""
echo "── 9. 本机工具链 ───────────────────────────────"
# 自动探测本工程调试用的工具链（避免 PATH 未配置时误报缺失）
for candidate in "$HOME/.workbuddy/tools/flutter/bin" "$HOME/flutter/bin" \
                 "$HOME/development/flutter/bin" "/opt/flutter/bin"; do
  if [ -x "$candidate/flutter" ] && ! command -v flutter >/dev/null 2>&1; then
    export PATH="$candidate:$PATH"
  fi
done
if [ -x "$HOME/.workbuddy/tools/cocoapods-gems/bin/pod" ] && ! command -v pod >/dev/null 2>&1; then
  export GEM_HOME="$HOME/.workbuddy/tools/cocoapods-gems"
  export GEM_PATH="$GEM_HOME"
  export PATH="$GEM_HOME/bin:/opt/homebrew/Library/Homebrew/vendor/portable-ruby/4.0.9/bin:$PATH"
fi
command -v xcodebuild >/dev/null 2>&1 && ok "Xcode: $(xcodebuild -version | head -1)" || bad "未找到 Xcode"
command -v flutter >/dev/null 2>&1 && ok "Flutter: $(flutter --version 2>/dev/null | head -1)" || warn "未找到 Flutter SDK"
command -v pod >/dev/null 2>&1 && ok "CocoaPods: $(pod --version 2>/dev/null)" || warn "未找到 CocoaPods（gem install cocoapods）"

echo ""
echo "── 10. 后端数据服务 ─────────────────────────────"
API_BASE="${SUIYUAN_API_BASE:-http://127.0.0.1:8080}"
# 本机 HTTP 代理可能拦截 localhost 请求，健康检查强制直连
if curl -s --noproxy '*' --max-time 3 "$API_BASE/api/health" 2>/dev/null | grep -q '"ok":true'; then
  ok "后端 API 在线：${API_BASE}（MySQL + Redis）"
else
  warn "后端未启动或不可达：${API_BASE} —— 执行 cd server && npm start"
fi
if [ -f "$ROOT/server/.env" ]; then
  ok "server/.env 已配置"
  if [ -f "$ROOT/server/.gitignore" ] && hasf ".env" "$ROOT/server/.gitignore"; then
    ok ".env 已被 git 忽略（凭据不会进仓库）"
  else
    bad "server/.env 未被 .gitignore 排除"
  fi
else
  warn "缺少 server/.env，请从 .env.example 复制"
fi

echo ""
echo "════════════════════════════════════════════════"
echo "  通过 $PASS 项 · 失败 $FAIL 项 · 提醒 $WARN 项"
echo "════════════════════════════════════════════════"
if [ "$FAIL" -gt 0 ]; then
  echo "  请修复上面的 ✗ 项后再执行 ./setup.sh && cd ios && pod install"
  exit 1
fi
echo "  下一步： ./setup.sh && cd ios && pod install && cd .. && flutter build ios --simulator --no-codesign"
echo ""
