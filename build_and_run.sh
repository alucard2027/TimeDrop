#!/usr/bin/env zsh
# build_and_run.sh — 编译 Release 正式版、Ad-hoc 签名并安装运行 TimeDrop

set -e
set -o pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT="$PROJECT_DIR/TimeDrop.xcodeproj"
SCHEME="TimeDrop"
CONFIGURATION="Release"

# 自动选择 Xcode：优先尊重外部传入的 DEVELOPER_DIR，其次使用系统默认 xcode-select，最后回退 Xcode-beta
if [[ -z "${DEVELOPER_DIR:-}" ]]; then
  if SELECTED_DIR="$(xcode-select -p 2>/dev/null)" && [[ -d "$SELECTED_DIR" ]]; then
    DEVELOPER_DIR="$SELECTED_DIR"
  elif [[ -d "/Applications/Xcode.app/Contents/Developer" ]]; then
    DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"
  elif [[ -d "/Applications/Xcode-beta.app/Contents/Developer" ]]; then
    DEVELOPER_DIR="/Applications/Xcode-beta.app/Contents/Developer"
  else
    echo "❌ 未找到可用的 Xcode 开发者目录，请先安装 Xcode 或配置 xcode-select。"
    exit 1
  fi
fi

echo "🧰 使用 Xcode: $DEVELOPER_DIR"

if command -v xcodegen >/dev/null 2>&1; then
  echo "⚙️  更新 Xcode 工程文件 (xcodegen)..."
  xcodegen generate --spec "$PROJECT_DIR/project.yml" --project "$PROJECT_DIR" --quiet
fi

echo "🔨 编译 TimeDrop ($CONFIGURATION, Universal: arm64 + x86_64)..."
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -arch arm64 -arch x86_64 \
  ONLY_ACTIVE_ARCH=NO \
  build \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  2>&1 | grep -E "(error:|warning:|BUILD SUCCEEDED|BUILD FAILED|SwiftCompile|CompileSwift)" | tail -20

# 获取全局 DerivedData 中的构建产物路径
APP_PATH=$(DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -arch arm64 -arch x86_64 \
  ONLY_ACTIVE_ARCH=NO \
  -showBuildSettings \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  2>/dev/null | grep "BUILT_PRODUCTS_DIR" | head -1 | awk '{print $3}')

echo "📦 App 构建产物路径: $APP_PATH/TimeDrop.app"

# 正式版安装位置：应用程序文件夹
INSTALL_DIR="/Applications"
INSTALLED_APP="$INSTALL_DIR/TimeDrop.app"
LEGACY_APP="$INSTALL_DIR/Time Drop.app"

# 先关闭旧实例（兼容旧名称 Time Drop.app），再覆盖安装，避免替换运行中的 App
if pgrep -f "TimeDrop.app" > /dev/null || pgrep -f "Time Drop.app" > /dev/null || pgrep -x "TimeDrop" > /dev/null || pgrep -x "Time Drop" > /dev/null; then
  echo "⏹  关闭旧的 TimeDrop 实例..."
  pkill -f "TimeDrop.app" || true
  pkill -f "Time Drop.app" || true
  pkill -x "TimeDrop" || true
  pkill -x "Time Drop" || true
  sleep 0.5
fi

# 清理更名前遗留的旧版安装包，确保应用程序目录只保留 TimeDrop.app
if [[ -d "$LEGACY_APP" ]]; then
  echo "🧹 移除旧版安装包: $LEGACY_APP"
  rm -rf "$LEGACY_APP"
fi

echo "📂 安装最新正式版 App 到应用程序文件夹: $INSTALLED_APP"
rsync -a --delete "$APP_PATH/TimeDrop.app" "$INSTALL_DIR/"

# 执行 Ad-hoc 签名（确保非沙盒架构下通知权限与开机自启注册稳定）
echo "🔏 执行 Ad-hoc 签名..."
codesign --force --deep --sign - "$INSTALLED_APP"

# 刷新 macOS 启动服务缓存
/System/Library/Frameworks/CoreServices.framework/Versions/Current/Frameworks/LaunchServices.framework/Versions/Current/Support/lsregister -f -trusted "$INSTALLED_APP" 2>/dev/null || true
touch "$INSTALLED_APP"

# 启动新版本
echo "🚀 启动 TimeDrop..."
open "$INSTALLED_APP"

echo "✅ 完成！"
