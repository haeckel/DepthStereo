#!/bin/bash

# エラーが起きたら処理を中断する
set -e

# --- 設定項目 ---
APP_NAME="DepthStereo"
VOLUME_NAME="DepthStereo"
DMG_NAME="DepthStereo.dmg"
SOURCE_DIR="/Users/okano/Desktop/DepthStereo" # ※次回ここを最新のフォルダパスに書き換える
SIGN_IDENTITY="Developer ID Application: IZUMI OKANO (83V7E97Y25)"
APPLE_ID="okano@p-media.jp"
TEAM_ID="83V7E97Y25"
# 先ほど生成した16桁のApp専用パスワード（kjrz-ahyt-gtsj-msxh）をそのまま使えます
APPLE_PASSWORD="kjrz-ahyt-gtsj-msxh" 

echo "=== 1. 旧DMGの削除と、Finderキャッシュのクリア ==="
rm -f "$DMG_NAME"
killall Finder || true
sleep 1

echo "=== 2. DMGの作成（レイアウト調整版） ==="
create-dmg \
  --volname "$VOLUME_NAME" \
  --window-pos 200 120 \
  --window-size 800 550 \
  --icon-size 100 \
  --icon "DepthStereo.app" 250 150 \
  --hide-extension "DepthStereo.app" \
  --icon "Readme.text" 250 350 \
  --icon "sample" 550 350 \
  --app-drop-link 550 150 \
  "$DMG_NAME" \
  "$SOURCE_DIR"

echo "=== 3. DMGへのコード署名 ==="
codesign --timestamp --options runtime --sign "$SIGN_IDENTITY" "$DMG_NAME"

echo "=== 4. Apple公証サーバーへの送信（検証待ち） ==="
xcrun notarytool submit "$DMG_NAME" \
  --apple-id "$APPLE_ID" \
  --password "$APPLE_PASSWORD" \
  --team-id "$TEAM_ID" \
  --wait

echo "=== 5. 公証チケットの埋め込み（ステープル） ==="
xcrun stapler staple "$DMG_NAME"

echo "=== すべての工程が正常に完了しました！ ==="