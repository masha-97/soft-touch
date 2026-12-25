#!/usr/bin/env bash
set -euo pipefail

APP_NAME="Soft Touch"
REPO="masha-97/soft-touch"
ASSET_NAME="Soft-Touch-arm64.zip"
DOWNLOAD_URL="https://github.com/${REPO}/releases/latest/download/${ASSET_NAME}"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

echo "==> 正在下载 ${APP_NAME} 最新版本..."
curl -fL --progress-bar "$DOWNLOAD_URL" -o "$TMP_DIR/$ASSET_NAME"

echo "==> 正在解压..."
ditto -xk "$TMP_DIR/$ASSET_NAME" "$TMP_DIR/extracted"

if [[ ! -d "$TMP_DIR/extracted/${APP_NAME}.app" ]]; then
  echo "错误：未在压缩包中找到 ${APP_NAME}.app" >&2
  exit 1
fi

echo "==> 正在安装到 /Applications/${APP_NAME}.app..."
pkill -f "SoftTouch" 2>/dev/null || true
sleep 0.3

rm -rf "/Applications/${APP_NAME}.app"
cp -R "$TMP_DIR/extracted/${APP_NAME}.app" "/Applications/${APP_NAME}.app"

# Clear any quarantine attribute so macOS Gatekeeper won't block launch
xattr -cr "/Applications/${APP_NAME}.app" 2>/dev/null || true
touch "/Applications/${APP_NAME}.app"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "/Applications/${APP_NAME}.app" 2>/dev/null || true

echo "==> 启动 ${APP_NAME}..."
open -a "/Applications/${APP_NAME}.app"

echo ""
echo "✅ ${APP_NAME} 安装完成！"
echo "   首次使用请按菜单栏弹窗提示开启「系统设置 → 隐私与安全性 → 辅助功能」权限（开启后自动生效，无需重启）。"
