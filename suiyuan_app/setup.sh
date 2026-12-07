#!/usr/bin/env bash
# ============================================================================
# 一键补齐 iOS / Android 原生工程骨架
#
# 本仓库只维护「业务源码 + 两端需要手工修改的原生配置」，
# 其余由 flutter create 生成的骨架文件（xcodeproj、gradle wrapper、
# MainActivity、Generated.xcconfig 等）由本脚本补齐，且不会覆盖已有文件。
#
# 用法：  ./setup.sh
# 前置：  Flutter SDK（含 Dart）、Xcode（iOS）、Android SDK（Android）
# ============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# 自动探测 Flutter SDK：优先 PATH，其次常见安装位置与本项目调试用工具链目录
if ! command -v flutter >/dev/null 2>&1; then
  for candidate in \
    "$HOME/.workbuddy/tools/flutter/bin" \
    "$HOME/flutter/bin" \
    "$HOME/development/flutter/bin" \
    "/opt/flutter/bin"; do
    if [ -x "$candidate/flutter" ]; then
      export PATH="$candidate:$PATH"
      echo "→ 使用 Flutter SDK：$candidate"
      break
    fi
  done
fi

if ! command -v flutter >/dev/null 2>&1; then
  echo "✗ 未找到 flutter 命令。请先安装 Flutter SDK 并加入 PATH。"
  echo "  https://docs.flutter.dev/get-started/install"
  exit 1
fi

# 国内网络环境：SDK artifacts 与 pub 包走官方中国镜像，显著加快首次构建
export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"
export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"

if ! command -v rsync >/dev/null 2>&1; then
  echo "✗ 未找到 rsync（macOS / Linux 默认自带）。"
  exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

echo "→ 生成 Flutter 双端骨架（临时目录）…"
# project-name 用 travel，配合 --org com.suiyuan 后，
# Android applicationId 与 iOS Bundle ID 均为 com.suiyuan.travel，
# 与高德控制台申请 Key 时填写的包名 / Bundle ID 保持一致。
flutter create \
  --project-name travel \
  --org com.suiyuan \
  --platforms=ios,android \
  "$TMP/skeleton" >/dev/null

echo "→ 补齐骨架文件（保留本仓库已有的原生配置）…"
rsync -a --ignore-existing "$TMP/skeleton/android/" "$ROOT/android/"
rsync -a --ignore-existing "$TMP/skeleton/ios/" "$ROOT/ios/"
mkdir -p "$ROOT/test"
rsync -a --ignore-existing "$TMP/skeleton/test/" "$ROOT/test/" || true
cp -n "$TMP/skeleton/.metadata" "$ROOT/.metadata" 2>/dev/null || true
cp -n "$TMP/skeleton/.gitignore" "$ROOT/.gitignore" 2>/dev/null || true

echo "→ 拉取依赖…"
cd "$ROOT"
flutter pub get

# flutter create 是在临时目录里跑的，Generated.xcconfig 会残留临时路径。
# 修正成当前工程路径，否则直接用 Xcode 打开 .xcworkspace 编译时 Flutter 脚本会找不到工程。
if [ -f "$ROOT/ios/Flutter/Generated.xcconfig" ]; then
  python3 - "$ROOT" <<'PY'
import os, re, sys
root = sys.argv[1]
p = os.path.join(root, 'ios', 'Flutter', 'Generated.xcconfig')
s = open(p, encoding='utf-8').read()
s = re.sub(r'^FLUTTER_APPLICATION_PATH=.*$',
           'FLUTTER_APPLICATION_PATH=' + root, s, flags=re.M)
s = re.sub(r'^FLUTTER_FRAMEWORK_SWIFT_PACKAGE_PATH=.*$',
           'FLUTTER_FRAMEWORK_SWIFT_PACKAGE_PATH=' +
           os.path.join(root, 'ios', 'Flutter', 'ephemeral', 'Packages', '.packages', 'FlutterFramework'),
           s, flags=re.M)
open(p, 'w', encoding='utf-8').write(s)
print('→ 已修正 Generated.xcconfig 中的工程路径')
PY
fi

echo ""
echo "✓ 工程已就绪。接下来："
echo "  1. 申请高德 Android / iOS / Web 服务 Key（包名 com.suiyuan.travel）"
echo "  2. 替换 android/app/src/main/AndroidManifest.xml 与 ios/Runner/AppDelegate.swift 中的 Key"
echo "     或改用 --dart-define 注入（见 lib/config/amap_config.dart 顶部说明）"
echo "  3. iOS：cd ios && pod install && cd .."
echo "  4. 运行：flutter run --dart-define=AMAP_ANDROID_KEY=xxx --dart-define=AMAP_IOS_KEY=yyy"
echo ""
