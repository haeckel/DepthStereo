#!/bin/bash
# SplatStereo DMG Build Script
# 2026.06.08

set -e

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
cd "${PROJECT_DIR}"

DERIVED_DATA_PATH="build_derived"
APP_NAME="SplatStereo.app"
RELEASE_DIR="${DERIVED_DATA_PATH}/Build/Products/Release"
DMG_NAME="SplatStereo_v1.6.1.dmg"

echo "=== Cleaning previous build artifacts ==="
rm -rf "${DERIVED_DATA_PATH}"
rm -f *.dmg

echo "=== Building SplatStereo (Release Configuration) ==="
xcodebuild \
  -project SplatStereo.xcodeproj \
  -scheme SplatStereo \
  -configuration Release \
  -derivedDataPath "${DERIVED_DATA_PATH}"

echo "=== Creating DMG Package ==="
if [ -d "${RELEASE_DIR}/${APP_NAME}" ]; then
  echo "Found ${APP_NAME} in Release directory. Creating DMG..."
  
  create-dmg \
    --volname "SplatStereo v1.6.1" \
    --window-pos 200 120 \
    --window-size 600 400 \
    --icon-size 100 \
    --icon "${APP_NAME}" 150 150 \
    --hide-extension "${APP_NAME}" \
    --app-drop-link 450 150 \
    "${DMG_NAME}" \
    "${RELEASE_DIR}/"
    
  echo "=== DMG Package Created: ${DMG_NAME} ==="
else
  echo "Error: ${APP_NAME} was not found at ${RELEASE_DIR}/${APP_NAME}"
  exit 1
fi
