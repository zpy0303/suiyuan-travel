#!/usr/bin/env bash
# ============================================================================
# iOS 端一键调试：自检 → 静态分析 → 单元测试 → pod install → 模拟器编译
# 用法： ./ios_debug.sh
#
# 已内置的踩坑处理：
#  - 本机 HTTP 代理会拦截 flutter_tester 的本地 WebSocket，测试阶段必须清除代理；
#  - 自动探测 Flutter SDK（含本工程调试用工具链目录）与国内镜像；
#  - CocoaPods 可能装在 Homebrew 或用户 gem 目录，自动补 PATH；
#  - 高德 Key 未配置时仍可编译（地图页会显示「待接入」占位）。
# ============================================================================
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$ROOT"

# flutter_tester 通过本地 WebSocket 与测试进程通信，代理会返回「Invalid WebSocket upgrade request」
unset HTTP_PROXY HTTPS_PROXY http_proxy https_proxy ALL_PROXY all_proxy
export NO_PROXY="127.0.0.1,localhost"
export no_proxy="127.0.0.1,localhost"

export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"
export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"

if ! command -v flutter >/dev/null 2>&1; then
  for candidate in \
    "$HOME/.workbuddy/tools/flutter/bin" \
    "$HOME/flutter/bin" \
    "$HOME/development/flutter/bin" \
    "/opt/flutter/bin"; do
    if [ -x "$candidate/flutter" ]; then
      export PATH="$candidate:$PATH"
      break
    fi
  done
fi
# CocoaPods 可能装在 Homebrew、用户 gem 目录，或本工程调试用的 portable-ruby 环境
if [ -d "$HOME/.workbuddy/tools/cocoapods-gems/bin" ]; then
  export GEM_HOME="$HOME/.workbuddy/tools/cocoapods-gems"
  export GEM_PATH="$GEM_HOME"
  export PATH="$GEM_HOME/bin:/opt/homebrew/Library/Homebrew/vendor/portable-ruby/4.0.9/bin:$PATH"
fi
export PATH="/opt/homebrew/bin:$HOME/.gem/ruby/2.6.0/bin:$PATH"

FAILED=0
step() { echo ""; echo "━━━ $1 ━━━"; }
check() {
  if [ "$1" -eq 0 ]; then echo "  ✓ $2"; else echo "  ✗ $2（退出码 $1）"; FAILED=1; fi
}

step "0 / 工具链"
command -v flutter >/dev/null 2>&1 && echo "  Flutter: $(flutter --version 2>/dev/null | head -1)" || { echo "  ✗ 未找到 Flutter SDK"; exit 1; }
command -v pod >/dev/null 2>&1 && echo "  CocoaPods: $(pod --version 2>/dev/null)" || echo "  ! 未找到 CocoaPods，pod install 步骤会失败"
echo "  Xcode: $(xcodebuild -version 2>/dev/null | head -1)"

step "1 / iOS 配置自检"
./ios_check.sh
[ "${PIPESTATUS[0]}" -eq 0 ] || echo "  ! 自检存在失败项，请先看上面的 ✗"

step "2 / Dart 静态分析"
flutter analyze
check "${PIPESTATUS[0]}" "flutter analyze"

step "3 / 单元测试（已清除代理）"
flutter test --no-pub
check "${PIPESTATUS[0]}" "flutter test"

step "4 / CocoaPods 安装（会自动把隐私清单加入 Xcode 资源）"
if command -v pod >/dev/null 2>&1; then
  (cd ios && pod install)
  check "${PIPESTATUS[0]}" "pod install"
else
  echo "  ✗ 跳过：CocoaPods 未安装（brew install cocoapods 或 gem install cocoapods）"
  FAILED=1
fi

step "5 / iOS 模拟器编译（不签名）"
if [ "$FAILED" -eq 0 ]; then
  flutter build ios --simulator --no-codesign --no-pub 2>&1 | tee /tmp/suiyuan_ios_build.log
  BUILD_RC=${PIPESTATUS[0]}
  check "$BUILD_RC" "flutter build ios --simulator"
  if [ "$BUILD_RC" -ne 0 ] && grep -q "sandbox-exec: sandbox_apply" /tmp/suiyuan_ios_build.log 2>/dev/null; then
    echo ""
    echo "  ! 这是运行环境限制，不是工程问题："
    echo "    Xcode 26 解析 Flutter 生成的本地 SwiftPM 包时要调用 sandbox-exec 创建子沙箱，"
    echo "    受限终端/沙箱里会被拒绝（sandbox_apply: Operation not permitted）。"
    echo "    请在普通终端里直接执行："
    echo "      cd $ROOT && flutter build ios --simulator --no-codesign"
    echo "    构建日志已保存到 /tmp/suiyuan_ios_build.log"
  fi
else
  echo "  ✗ 前置步骤有失败，跳过编译"
fi

step "6 / 校验隐私清单已进入最终 Xcode 工程"
PBX="ios/Runner.xcodeproj/project.pbxproj"
if grep -q "PrivacyInfo.xcprivacy" "$PBX" 2>/dev/null; then
  echo "  ✓ PrivacyInfo.xcprivacy 已在 Runner 的 Copy Bundle Resources"
else
  echo "  ! 引用丢失（切换 Swift Package Manager 开关时 Flutter 会重写 pbxproj）"
  if command -v pod >/dev/null 2>&1; then
    (cd ios && pod install >/dev/null 2>&1)
    if grep -q "PrivacyInfo.xcprivacy" "$PBX" 2>/dev/null; then
      echo "  ✓ 已通过 pod install 补回"
    else
      echo "  ✗ 仍缺失，请在 Xcode 中手动把 ios/Runner/PrivacyInfo.xcprivacy 拖入 Runner target"
      FAILED=1
    fi
  fi
fi

echo ""
echo "════════════════════════════════════════════════"
if [ "$FAILED" -eq 0 ]; then
  echo "  ✓ iOS 端调试链路全部通过"
  echo "  产物：build/ios/iphonesimulator/Runner.app"
  echo "  可用 flutter run -d <模拟器 id> 启动（需先填高德 Key）"
else
  echo "  ! 仍有失败项，按上面的 ✗ 逐项修复后重跑本脚本"
fi
echo "════════════════════════════════════════════════"
exit "$FAILED"
