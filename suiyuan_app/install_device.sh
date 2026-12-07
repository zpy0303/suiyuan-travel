#!/usr/bin/env bash
# ============================================================================
# 随缘旅行 —— iOS 真机安装一键脚本
#
# 流程：工具链探测 → Xcode 账号检查 → Flutter Release 编译 → devicectl 安装 → 启动
#
# 用法：
#   ./install_device.sh                     # 自动选第一台已连接的真机
#   ./install_device.sh <设备UDID或名称>     # 指定设备
#   ./install_device.sh --list              # 只列出设备
#
# 前置（只需做一次）：
#   Xcode → Settings → Accounts → "+" → 登录 Apple ID。
#   没有登录账号时 Xcode 无法生成描述文件，会报
#   "No Accounts: Add a new account in Accounts settings."
# ============================================================================
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT" || exit 1

BUNDLE_ID="com.suiyuan.travel"
APP="build/ios/iphoneos/Runner.app"

# 后端 API 地址：默认连已部署到阿里云的线上服务。
# 想临时连本机后端（Mac 上 npm start）时：LAN=1 ./install_device.sh
# 想连别的地址：SUIYUAN_API_BASE=http://x.x.x.x:8080 ./install_device.sh
PROD_API_BASE="http://121.40.180.53:8080"
if [ -n "${LAN:-}" ]; then
  LAN_IP="$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null)"
  API_BASE="${SUIYUAN_API_BASE:-http://${LAN_IP:-127.0.0.1}:8080}"
else
  API_BASE="${SUIYUAN_API_BASE:-$PROD_API_BASE}"
fi

# ---- 工具链 PATH -----------------------------------------------------------
export GEM_HOME="${GEM_HOME:-$HOME/.workbuddy/tools/cocoapods-gems}"
export GEM_PATH="$GEM_HOME"
export PATH="/opt/homebrew/Library/Homebrew/vendor/portable-ruby/4.0.9/bin:$GEM_HOME/bin:$(dirname "$(command -v flutter 2>/dev/null || echo /nonexistent)"):$PATH"
[ -x /Users/zhupengyu/.workbuddy/tools/flutter/bin/flutter ] && \
  export PATH="/Users/zhupengyu/.workbuddy/tools/flutter/bin:$PATH"
export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"
export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"
# 本机代理会拦 flutter_tester / 本地回环，编译与安装阶段一律清掉
unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy ALL_PROXY all_proxy 2>/dev/null || true

step() { printf '\n\033[1;36m▶ %s\033[0m\n' "$*"; }
ok()   { printf '  \033[32m✓\033[0m %s\n' "$*"; }
warn() { printf '  \033[33m!\033[0m %s\n' "$*"; }
bad()  { printf '  \033[31m✗\033[0m %s\n' "$*"; }

# ---- 高德 Key：只从本地 .amap.env 读取，真实值绝不写进脚本或 Git ----------
# .amap.env 由 .amap.env.example 复制而来，已被 .gitignore 排除。
if [ -f .amap.env ]; then
  # shellcheck disable=SC1091
  set -a
  source .amap.env
  set +a
fi
if [ -n "${AMAP_IOS_KEY:-}" ]; then
  # Info.plist 里是 $(AMAP_IOS_KEY)，Xcode 构建时从 Local.xcconfig 展开
  {
    echo "// 本地高德 Key（由 install_device.sh 从 .amap.env 生成，已被 .gitignore 排除）"
    echo "AMAP_IOS_KEY=${AMAP_IOS_KEY}"
  } > ios/Flutter/Local.xcconfig
  chmod 600 ios/Flutter/Local.xcconfig
  ok "已从 .amap.env 加载高德 Key，并生成 Local.xcconfig"
else
  warn "未配置 AMAP_IOS_KEY：地图会白屏。复制 .amap.env.example 为 .amap.env 后重跑"
fi

# ---- 设备列表 --------------------------------------------------------------
list_devices() {
  xcrun devicectl list devices 2>/dev/null | awk 'NR>1 && $0 !~ /^$/ {print}'
}

if [ "${1:-}" = "--list" ]; then
  list_devices
  exit 0
fi

step "1/5 探测工具链"
FLUTTER_BIN="$(command -v flutter || true)"
[ -z "$FLUTTER_BIN" ] && { bad "未找到 flutter，请先装 Flutter SDK"; exit 1; }
ok "flutter: $FLUTTER_BIN ($(flutter --version 2>/dev/null | head -1))"
POD_BIN="$(command -v pod || true)"
if [ -z "$POD_BIN" ]; then
  bad "未找到 CocoaPods，高德插件无法集成"
  warn "  export GEM_HOME=$HOME/.workbuddy/tools/cocoapods-gems && export PATH=\$GEM_HOME/bin:\$PATH"
  exit 1
fi
ok "cocoapods: $POD_BIN ($(pod --version 2>/dev/null))"

step "2/5 查找已连接的 iPhone"
DEV_LINE="$(list_devices | grep -i "connected" | head -1)"
if [ -z "$DEV_LINE" ]; then
  bad "没有处于 connected 状态的 iOS 设备"
  warn "  解锁手机 → 信任此电脑 → 重新插拔数据线"
  exit 1
fi
if [ -n "${1:-}" ]; then
  DEV_LINE="$(list_devices | grep -i -- "$1" | head -1)"
  [ -z "$DEV_LINE" ] && { bad "找不到设备：$1"; exit 1; }
fi
# 注意：devicectl 给的是 CoreDevice 标识，xcodebuild 要的是设备真实 UDID，
# 两者不同，必须分别取，否则 xcodebuild 会报 "Unable to find a device"。
CORE_ID="$(echo "$DEV_LINE" | grep -oE "[0-9A-F]{8}-([0-9A-F]{4}-){3}[0-9A-F]{12}" | head -1)"
DEV_NAME="$(echo "$DEV_LINE" | awk -F'  +' '{print $1}')"
XCODE_UDID="$(xcrun xctrace list devices 2>/dev/null \
  | grep -F "$DEV_NAME (" \
  | grep -oE "[0-9A-F]{8}-[0-9A-F]{16}" | head -1)"
if [ -z "$CORE_ID" ]; then
  bad "无法解析设备标识：$DEV_LINE"
  exit 1
fi
if [ -z "$XCODE_UDID" ]; then
  warn "无法从 xctrace 解析设备 UDID，回退使用 CoreDevice 标识"
  XCODE_UDID="$CORE_ID"
fi
ok "设备：$DEV_NAME"
ok "  xcodebuild UDID：$XCODE_UDID"
ok "  devicectl  标识：$CORE_ID"

step "3/5 检查签名条件"
# 账号：Xcode 登录后会在钥匙串写入 Xcode-Token
if security find-generic-password -s "Xcode-Token" >/dev/null 2>&1; then
  ok "Xcode 已登录 Apple ID"
else
  warn "Xcode 未登录 Apple ID（钥匙串里没有 Xcode-Token）"
  warn "  打开 Xcode → Settings → Accounts → \"+\" → 登录后重跑本脚本"
fi
IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | grep -c "Apple Development")"
[ "$IDENTITY" -gt 0 ] && ok "本机有 $IDENTITY 个 Apple Development 证书" || warn "钥匙串里没有 Apple Development 证书"
PROFILES="$(ls -1 "$HOME/Library/Developer/Xcode/UserData/Provisioning Profiles" 2>/dev/null | wc -l | tr -d ' ')"
ok "已缓存描述文件：$PROFILES 个"
if [ "$PROFILES" = "0" ]; then
  warn "尚无描述文件：首次编译时 Xcode 会自动创建（需已登录账号且团队可用）"
fi

step "4/5 编译 Release 包"
ok "API 地址：$API_BASE"
ok "高德 Key：iOS=${AMAP_IOS_KEY:+已配置} Android=${AMAP_ANDROID_KEY:+已配置} Web=${AMAP_WEB_KEY:+已配置}"
flutter build ios --release --no-pub \
  --dart-define=SUIYUAN_API_BASE="$API_BASE" \
  --dart-define=AMAP_IOS_KEY="${AMAP_IOS_KEY:-}" \
  --dart-define=AMAP_ANDROID_KEY="${AMAP_ANDROID_KEY:-}" \
  --dart-define=AMAP_WEB_KEY="${AMAP_WEB_KEY:-}" 2>&1 | tail -25
if [ ! -d "$APP" ]; then
  # 兜底：Flutter 只传 -allowProvisioningUpdates，若设备尚未注册到开发者账号，
  # 描述文件会创建失败。直接用 xcodebuild 补上 -allowProvisioningDeviceRegistration。
  warn "Flutter 编译未产出包，改用 xcodebuild 自动注册设备后重试…"
  ( cd ios && xcodebuild -workspace Runner.xcworkspace -scheme Runner \
      -configuration Release -destination "id=$XCODE_UDID" \
      -allowProvisioningUpdates -allowProvisioningDeviceRegistration \
      -derivedDataPath ../build/ios_dd build ) 2>&1 | tail -18
  APP_CANDIDATE="build/ios_dd/Build/Products/Release-iphoneos/Runner.app"
  if [ -d "$APP_CANDIDATE" ]; then
    APP="$APP_CANDIDATE"
  fi
fi
if [ ! -d "$APP" ]; then
  bad "编译未产出可安装的 Runner.app"
  echo ""
  echo "常见原因与处理："
  echo "  · 报 No Accounts → Xcode 未登录 Apple ID：Xcode → Settings → Accounts → \"+\""
  echo "  · 报 No profiles for '$BUNDLE_ID' → 登录后重跑本脚本；或打开 ios/Runner.xcworkspace，"
  echo "    在 Runner target → Signing & Capabilities 勾选 Automatically manage signing"
  echo "  · 报 device not registered → 已内置 -allowProvisioningDeviceRegistration 兜底，"
  echo "    若仍失败请在 Xcode 的 Window → Devices 里确认设备已连接"
  exit 1
fi
ok "产物：$APP"
codesign -dv "$APP" 2>&1 | grep -E "Identifier|TeamIdentifier" | sed 's/^/    /'

# ---- 补签名 ----------------------------------------------------------------
# sqflite_darwin 是预编译 vendored framework（由 geolocator / 三方依赖间接引入），
# CocoaPods 把它拷进 Runner.app/Frameworks 时不带签名，真机安装会直接报
#   "Failed to verify code signature of .../sqflite_darwin.framework
#    : 0xe800801c (No code signature found.)"
# 这里统一给缺签名的 framework 补签，再用原 entitlements 重签主包。
# entitlements 必须保留，否则 free provisioning 会因为 application-identifier
# 不匹配而拒绝安装。
IDENT_NAME="$(security find-identity -v -p codesigning 2>/dev/null \
  | grep 'Apple Development' | head -1 | sed -E 's/^[^"]*"([^"]*)".*/\1/')"
if [ -n "$IDENT_NAME" ] && [ -d "$APP/Frameworks" ]; then
  ENT_PLIST="$(mktemp /tmp/suiyuan_ent.XXXXXX)" || ENT_PLIST=""
  NEED_RESIGN=0
  for FW in "$APP"/Frameworks/*.framework; do
    [ -d "$FW" ] || continue
    if ! codesign -dv "$FW" >/dev/null 2>&1; then
      if codesign --force --sign "$IDENT_NAME" --timestamp=none "$FW" 2>/dev/null; then
        ok "补签 $(basename "$FW")"
        NEED_RESIGN=1
      else
        warn "补签失败：$(basename "$FW")"
      fi
    fi
  done
  if [ "$NEED_RESIGN" = "1" ]; then
    if [ -n "$ENT_PLIST" ] && \
       codesign -d --entitlements :- "$APP" >"$ENT_PLIST" 2>/dev/null && \
       [ -s "$ENT_PLIST" ]; then
      codesign --force --sign "$IDENT_NAME" --timestamp=none \
        --entitlements "$ENT_PLIST" "$APP" 2>/dev/null \
        && ok "已用原 entitlements 重签 Runner.app" \
        || warn "重签 Runner.app 失败"
    else
      codesign --force --sign "$IDENT_NAME" --timestamp=none "$APP" 2>/dev/null \
        && ok "已重签 Runner.app（未取到 entitlements）" \
        || warn "重签 Runner.app 失败"
    fi
  else
    ok "所有 framework 签名完整"
  fi
  [ -n "$ENT_PLIST" ] && rm -f "$ENT_PLIST"
fi

step "5/5 安装到设备并启动"
# 用 if ! ... | tail 判断：脚本已开 pipefail，能正确捕获 devicectl 的失败，
# 且不依赖 PIPESTATUS（在非 bash 解释器下会触发 unbound variable）。
if ! xcrun devicectl device install app --device "$CORE_ID" "$APP" 2>&1 | tail -12; then
  bad "安装失败"
  warn "  · 提示 No code signature found → framework 缺签名，确认本脚本「补签名」段是否成功"
  warn "  · 提示 device is locked / Developer Mode disabled → 设置 → 隐私与安全性 → 开发者模式 → 打开 → 重启手机"
  warn "  · 提示 ApplicationVerificationFailed → 描述文件已过期，Xcode 里重新签名后再试"
  exit 1
fi
ok "安装完成"
xcrun devicectl device process launch --device "$CORE_ID" "$BUNDLE_ID" 2>&1 | tail -6
echo ""
echo "════════════════════════════════════════════════"
echo "  随缘旅行已安装到 $DEV_NAME"
echo "  首次运行若被拦截：设置 → 通用 → VPN与设备管理 → 信任开发者证书"
echo "════════════════════════════════════════════════"
