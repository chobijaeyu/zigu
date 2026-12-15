#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="Zigu.app"
INSTALL_DIR="$HOME/Library/Input Methods/$APP_NAME"

echo "==> Building ZiguIME (release)..."
cd "$ROOT_DIR"
swift build -c release --product ZiguIME

BIN_DIR="$(swift build -c release --show-bin-path 2>/dev/null || true)"
if [[ -n "$BIN_DIR" && -x "$BIN_DIR/ZiguIME" ]]; then
  BIN_PATH="$BIN_DIR/ZiguIME"
  RES_BUNDLE="$BIN_DIR/zigu_ZiguEngine.bundle"
else
  BIN_PATH="$(find "$ROOT_DIR/.build" -ipath "*release*" -name "ZiguIME" -type f -perm +111 | head -n 1)"
  RES_BUNDLE="$(find "$ROOT_DIR/.build" -ipath "*release*" -name "zigu_ZiguEngine.bundle" -type d | head -n 1)"
fi

if [[ -z "${BIN_PATH:-}" || ! -x "$BIN_PATH" ]]; then
  echo "Error: Could not locate built ZiguIME binary." >&2
  exit 1
fi

echo "==> Packaging $INSTALL_DIR..."
rm -rf "$INSTALL_DIR"
mkdir -p "$INSTALL_DIR/Contents/MacOS" "$INSTALL_DIR/Contents/Resources"

cp "$BIN_PATH" "$INSTALL_DIR/Contents/MacOS/ZiguIME"
cp "$ROOT_DIR/Sources/ZiguIME/Info.plist" "$INSTALL_DIR/Contents/Info.plist"
if [[ -n "${RES_BUNDLE:-}" && -d "$RES_BUNDLE" ]]; then
  cp -R "$RES_BUNDLE" "$INSTALL_DIR/Contents/Resources/"
fi

echo "==> Ad-hoc signing $APP_NAME..."
codesign --force --deep --sign - "$INSTALL_DIR"

echo "==> Restarting existing ZiguIME process (if any)..."
killall ZiguIME 2>/dev/null || true

echo ""
echo "安装完成：$INSTALL_DIR"
echo "下一步："
echo "  1. 打开「系统设置 → 键盘 → 输入法 → 编辑… → + → 中文，简体」"
echo "  2. 添加「字骨」即可在全系统使用（首次安装如未出现，注销重登一次即可）"
