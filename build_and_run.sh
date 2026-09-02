#!/usr/bin/env zsh
# build_and_run.sh — 编译并运行 Time Drop（每次代码更改后调用）

set -e
set -o pipefail

PROJECT_DIR="$(dirname "$0")"
DEVELOPER_DIR="/Applications/Xcode-beta.app/Contents/Developer"
PROJECT="$PROJECT_DIR/Time Drop.xcodeproj"
SCHEME="Time Drop"

if command -v xcodegen >/dev/null 2>&1; then
  echo "⚙️  更新 Xcode 工程文件 (xcodegen)..."
  xcodegen generate --spec "$PROJECT_DIR/project.yml" --project "$PROJECT_DIR" --quiet
fi

echo "🔨 编译 Time Drop..."
DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Debug \
  build \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGNING_ALLOWED=NO \
  2>&1 | grep -E "(error:|warning:|BUILD SUCCEEDED|BUILD FAILED|SwiftCompile|CompileSwift)" | tail -20

# 获取构建产物路径
APP_PATH=$(DEVELOPER_DIR="$DEVELOPER_DIR" xcodebuild \
  -project "$PROJECT" \
  -scheme "$SCHEME" \
  -configuration Debug \
  -showBuildSettings \
  CODE_SIGN_IDENTITY="" \
  CODE_SIGNING_REQUIRED=NO \
  2>/dev/null | grep "BUILT_PRODUCTS_DIR" | head -1 | awk '{print $3}')

echo "📦 App 构建产物路径: $APP_PATH/Time Drop.app"

# 同步到项目根目录，方便直接查找与使用
echo "📂 同步最新 App 到项目目录: $PROJECT_DIR/Time Drop.app"
rsync -a --delete "$APP_PATH/Time Drop.app" "$PROJECT_DIR/"

# 刷新 macOS 启动服务缓存
/System/Library/Frameworks/CoreServices.framework/Versions/Current/Frameworks/LaunchServices.framework/Versions/Current/Support/lsregister -f -trusted "$PROJECT_DIR/Time Drop.app" 2>/dev/null || true
touch "$PROJECT_DIR/Time Drop.app"

# 关闭旧实例
if pgrep -f "Time Drop.app" > /dev/null || pgrep -x "TimeDrop" > /dev/null || pgrep -x "Time Drop" > /dev/null; then
  echo "⏹  关闭旧的 Time Drop 实例..."
  pkill -f "Time Drop.app" || true
  pkill -x "TimeDrop" || true
  pkill -x "Time Drop" || true
  sleep 0.5
fi

# 启动新版本
echo "🚀 启动 Time Drop..."
open "$PROJECT_DIR/Time Drop.app"

echo "✅ 完成！"
