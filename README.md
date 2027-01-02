# DepthStereo 🌌

[![Version](https://img.shields.io/badge/version-0.5.2-brightgreen.svg)](https://depthstereo.p-media.jp/)
[![Status](https://img.shields.io/badge/status-Early%20Development-amber.svg)](#development-status)
[![Platform](https://img.shields.io/badge/platform-macOS%2027.0+-lightgrey.svg)](https://apple.co/macos)
[![Technology](https://img.shields.io/badge/tech-2.5D%20Depth%20Mesh%20%7C%202--Layer%20LDI%20%7C%20MoGe--2%20%7C%20DA3%20%7C%20Apple%20Depth%20Pro-blue.svg)](https://depthstereo.p-media.jp/)

**DepthStereo** is a professional macOS application for transforming standard 2D photographs into pristine, high-fidelity stereoscopic 3D and Apple Vision Pro Spatial Video (MV-HEVC) using state-of-the-art AI monocular depth estimation and native Apple Silicon Metal rendering.

> [!WARNING]
> **Early Development Status & User Participation / 開発初期段階のお知らせ**
> **DepthStereo** is currently under **active development** and in an **early stage of development** (現在開発中・特に開発初期段階). Users who download and use this application are participating in **improving the app's specifications and debugging** (アプリの仕様向上およびデバッグ作業へのご協力). Please expect potential instability, unexpected bugs, and breaking changes to features or UI as development evolves.

Unlike traditional 3D Gaussian Splatting (3DGS) workflows that resample and degrade source textures, **DepthStereo keeps your original high-resolution photo 100% crisp and uncompromised**, dynamically driving an ultra-dense 2.5D surface mesh via pixel-accurate AI depth maps.

---

## 🚀 Key Features

### 👑 v0.5.2 New: Apple Depth Pro 2 H+ (Flagship), High-Res 720p Multi-Function Inference, `MLState` Fix & Runtime Status Accuracy
- **Apple Depth Pro 2 H+ ＆ 高精細 720p 推論 (`res_1280x720`)**: 最上位モデル `Depth Pro 2 H+`（`depthpro2-h_w4.mlpackage` / Apple AMLR 非商用・研究目的）を追加して全 10 種体制へ拡張し、Depth Pro 2 系（S / B / L / H+）で 720p 推論トグルに対応しました。
- **`MLState` ライフサイクル修正 ＆ 実稼働ステータス表示厳密化**: 静止画連続推論やモデル切替時の `MLState` 残像を根絶し、インスペクタ右下の稼働ステータスを実際の推論ソース（`lastSourceType` / フォールバック先）基準へ厳密化しました。

### 📷 v0.5.1 New: MPO / Spatial HEIC / SBS Auto-Import with WAFT-Stereo Measured Depth & Inspector Source Badge
- **MPO / 空間写真 HEIC / SBS の WAFT-Stereo 実測深度自動インポート**: `StereoWAFTPairImporter` を統合し、MPO・Apple 空間写真（HEIC）・SBS ステレオペア読み込み時に WAFT-Stereo による実測深度を自動取得して 2.5D 空間へ展開できるようになりました。
- **`.mpo` / `.MPO` 入力の全面サポート ＆ 深度ソースバッジ表示**: 開くパネル・ドラッグ＆ドロップ・`Info.plist`・ウェルカム画面で `.mpo` / `.MPO` 形式を標準サポートし、インスペクタへ明示的な WAFT-Stereo 深度ソースバッジ（`深度ソース: ...`）を表示します。

### 🌟 v0.5.0 New: 1600px `highResTileMode` ROI LaMa, 2-Layer LDI Color Unmixing & macOS 27.0+ Native Foundation
- **1600px `highResTileMode` ROI LaMa ＆ 2 層 LDI 前景 Color Unmixing**: `StereoStudioCore v1.1.0` の高解像度 ROI LaMa クリーンプレート生成と前景ソフト境界 Color Unmixing を有効化し、2.5D カメラモーション時のエッジ色漏れと遮蔽破綻を大幅に低減しました。
- **`macOS 27.0+` ネイティブ基盤統一（`Edition: 2026.12 · macOS 27 Native`）**: 全ターゲット（本体＋QuickLook 拡張）を `macOS 27.0+`（Apple Silicon）へ統一し、OS ガード付き自動アップデートチャネル（`update-macos27.json`）へ移行しました（`macOS 14〜26` 最終互換版 `v0.4.2` はアーカイブ維持）。
- **XCTest スモークテスト基盤整備**: `DepthStereoTests` スモークテストおよびユニットテスト起動ガードを追加しました。

### 🎯 v0.4.2 New: Unified ColorSync-Bypass 16-bit RGB+D / External Depth Decoding & StereoStudioCore Sync
- **ColorSync-Bypass 16-bit Depth Decoding**: Unified 16-bit RGB+D reception and external depth map loading via `RGBDImageCodec.extractNormalizedDisparity` for distortion-free 16-bit handoff.
- **StereoStudioCore Sync & Localization Cleanup**: Synced with the latest `StereoStudioCore` and deduplicated EN/JA localization keys.

### 📖 v0.4.1 New: Bilingual In-App Help Switcher & Documentation Sync (`StudioDocumentationSupport`)
- **Bilingual In-App Help & Language-Aware Online Manual**: Added a Japanese/English language picker and language-aware online manual button to `StereoStudioCore`'s `HelpView`, and unified Help menu links.
- **Synced Documentation**: Updated `README.md`, built-in help (ja/en), `docs/manual_ja.md`, and online docs to reflect Apple Depth Pro 2 and the 5-app shared model hub.

### ✨ v0.4.0 New: 2026.12 Shared Model Hub Milestone (`StereoStudioCore v1.0.0`)
- **Unified 5-App Shared AI Model Hub**: Updated to `StereoStudioCore v1.0.0` with automatic discovery of the 5-app shared AI model folder (`~/Library/Application Support/StereoStudio/Models/`), `2DtoStereo` cross-app compatibility, and the `2026.12 · Shared Model Hub` edition label in the About window.

### ✨ v0.3.4: LaMa AI Background Inpainting 2-Layer LDI Separation
- **LaMa Clean-Plate 2-Layer LDI**: Added the "LaMa AI Background Inpainting 2-Layer Separation" toggle powered by `StereoStudioCore`'s `StudioCleanPlateGenerator` (with instant Push-Pull fallback when disabled or when LaMa is not installed).

### ✨ v0.3.3: Dynamic Safety Indicator & Studio Handoff
- **Dynamic Pop-Out Safety Gauge & Studio Handoff**: Upgraded `StereoSafetyIndicatorView` for pop-out ratio scaling and added Studio Handoff URL scheme integration across the StereoStudio suite.

### 🧠 Multi-Engine AI Depth Estimation Suite
- **Apple Depth Pro 2 (Small, Base & Large)**: Next-generation Core ML architecture combining temporal consistency with absolute metric depth (854×480 resolution) across lightweight Small (~51MB), balanced Base (~188MB), and ultra-sharp Large (~891MB) variants.
- **Apple Depth Pro**: Resolves fine details, hair strands, and absolute metric depth up to 1536×1536 resolution with zero-shot generalization.
- **MoGe-2 (ViT-B 504px & ViT-L 1104px)**: Microsoft Research's geometry- and surface-normal-focused engine (MIT License). Accurately recovers plane geometry and razor-sharp silhouettes with zero perspective distortion.
- **Depth Anything 3 Mono-Large**: ByteDance's cutting-edge foundation model for rich semantic depth representation.
- **Depth Anything V2 (Large & Small)**: Lightweight, robust, and lightning-fast monocular depth estimation optimized for Apple Silicon Neural Engine.
- **Automated Core ML Downloader & Zero Resident Memory**: AI models are downloaded on-demand from Hugging Face into `~/Library/Application Support/DepthStereo/Models/`; since v0.4.0 the cross-app shared folder `~/Library/Application Support/StereoStudio/Models/` and the other StereoStudio apps' folders are searched first, so models are never downloaded twice. Memory is automatically returned to macOS (100% reclamation) immediately after inference.

### ⚡️ Apple Silicon Native Metal Engine & Real-time Depth View
- **Real-time Z-Depth Visualization Mode**: Directly preview AI-estimated depth maps with native Metal shaders in the main viewport (press `S` to cycle).
- **True 2-Layer LDI Pipeline with Sub-Pixel Feathering**: Automatically separates foreground RGBA with alpha matting and reconstructs clean-plate background textures via multi-scale Push-Pull Inpainting, featuring sub-pixel boundary smoothing.
- **Reprojection Consistency Occlusion Shield**: Mathematically verifies forward-backward projection consistency in Metal shaders to eliminate occlusion edge tearing and ghosting.
- **Aspect Ratio Preservation (Original / Fit / Fill)**: Window resizing and aspect changes never deform image geometry.
- **Ergonomic Stereoscopic Safety Limiter**: 2.5D DIBR & Percival zone of comfort compliance, disparity telemetry meter, and dynamic floating window (DFW) with precision numeric inputs.

### 🥽 Stereoscopic, RGB+D & Spatial Video Export
- **16-bit Lossless Depth & RGB+D Export**: Export raw 16-bit grayscale depth maps (`⌥ ⌘ D`), side-by-side RGB+D PNGs (`⌥ ⇧ ⌘ D`), camera-perspective depth views, and video exports (RGB+D / Depth videos).
- **Apple Vision Pro Spatial Video**: Native MV-HEVC encoding for direct viewing in the Apple Vision Pro Photos app.
- **Multiple Stereoscopic Modes**: Parallel (Side-by-Side), Cross-Eye, Dubois Anaglyph, Color/Gray Anaglyph, Interlaced, Depth Map, and Wigglegram Swings.
- **Single-Frame Motion Studio**: Create looping wigglegram animations with zero timeline keyframing using cinematic presets: *Dolly & Swing*, *Floating*, *Depth Breathing*, and realistic *ECG Heartbeat Pulse* with local frame-dropping stop-motion emulation.
- **Unified `.dstereo` Project Format**: Preserves depth maps, camera animation paths, and stereo calibration non-destructively, complete with custom Finder thumbnails and Quick Look integration.

---

## 🛠️ Tech Stack

| Component | Technology |
| :--- | :--- |
| **Framework** | SwiftUI & AppKit (macOS Native) |
| **Primary Rendering** | Apple Silicon Native Metal (MetalKit / Custom Shaders) |
| **AI Inference** | Apple Depth Pro, MoGe-2, Depth Anything 3, Depth Anything V2, DDColor, LaMa |
| **Video Engine** | AVFoundation (Apple MV-HEVC Spatial Video & ProRes/H.264/HEVC) |
| **OS Support** | macOS 27.0+ (Apple Silicon Required; legacy macOS 14–26 archive: v0.4.2) |

---

## 📦 Installation

1. **Download**: Get the latest `DepthStereo-macOS27.dmg` from the [Official Website](https://depthstereo.p-media.jp/) or GitHub Releases.
2. **Install**: Drag `DepthStereo.app` to your `Applications` folder.
3. **Launch**: Double-click to open. DepthStereo is notarized by Apple and launches securely.
4. **AI Models**: Click the AI model button when importing a photo to download the desired depth engine on demand.

---

## 📖 Documentation & Support

- [**Official Website**](https://depthstereo.p-media.jp/)
- [**Online Documentation (日本語)**](https://depthstereo.p-media.jp/docs.html)
- [**Online Documentation (English)**](https://depthstereo.p-media.jp/docs_en.html)
- [**Third-Party Notices**](THIRD_PARTY_NOTICES.md)

---

## 🤝 License

© 2026 DepthStereo Project. All rights reserved.
Inspired by the timeless design of classic stereoscopic photography.
