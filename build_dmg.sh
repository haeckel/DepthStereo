#!/bin/bash
# DepthStereo DMG Build Script
# 2026.11.06 (Updated for v0.0.1)

set -e

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "${PROJECT_DIR}"

VERSION="0.0.1"
DERIVED_DATA_PATH="build_derived"
APP_NAME="DepthStereo.app"
RELEASE_DIR="${DERIVED_DATA_PATH}/Build/Products/Release"
DMG_NAME="DepthStereo_v${VERSION}.dmg"
WEBSITE_DMG="website/DepthStereo.dmg"

echo "=== Cleaning previous build artifacts ==="
rm -rf "${DERIVED_DATA_PATH}"
rm -f *.dmg

echo "=== Building DepthStereo (Release Configuration, arm64) ==="
xcodebuild \
  -project DepthStereo.xcodeproj \
  -scheme DepthStereo \
  -configuration Release \
  -arch arm64 \
  -derivedDataPath "${DERIVED_DATA_PATH}"

echo "=== Creating DMG Package ==="
if [ -d "${RELEASE_DIR}/${APP_NAME}" ]; then
  echo "Found ${APP_NAME} in Release directory. Creating DMG..."
  
  create-dmg \
    --volname "DepthStereo v${VERSION}" \
    --window-pos 200 120 \
    --window-size 600 400 \
    --icon-size 100 \
    --icon "${APP_NAME}" 150 150 \
    --hide-extension "${APP_NAME}" \
    --app-drop-link 450 150 \
    "${DMG_NAME}" \
    "${RELEASE_DIR}/"
    
  echo "=== DMG Package Created: ${DMG_NAME} ==="
  
  if [ -d "website" ]; then
    echo "=== Copying DMG to website directory ==="
    cp -f "${DMG_NAME}" "${WEBSITE_DMG}"
    echo "Updated: ${WEBSITE_DMG}"
  fi
else
  echo "Error: ${APP_NAME} was not found at ${RELEASE_DIR}/${APP_NAME}"
  exit 1
fi
