# DepthStereo 🌌

[![Version](https://img.shields.io/badge/version-0.0.2-brightgreen.svg)](https://depthstereo.p-media.jp/)
[![Platform](https://img.shields.io/badge/platform-macOS%2014.0+-lightgrey.svg)](https://apple.co/macos)
[![Technology](https://img.shields.io/badge/tech-2.5D%20Depth%20Mesh%20%7C%202--Layer%20LDI%20%7C%20Apple%20Depth%20Pro%20%7C%20Metal-blue.svg)](https://depthstereo.p-media.jp/)

**DepthStereo** is a professional macOS application for transforming standard 2D photographs into pristine, high-fidelity stereoscopic 3D and Apple Vision Pro Spatial Video (MV-HEVC) using state-of-the-art AI monocular depth estimation and native Apple Silicon Metal rendering.

Unlike traditional 3D Gaussian Splatting (3DGS) workflows that resample and degrade source textures, **DepthStereo keeps your original high-resolution photo 100% crisp and uncompromised**, dynamically driving an ultra-dense 2.5D surface mesh via pixel-accurate AI depth maps.

---

## 🚀 Key Features

### 🧠 Dual AI Depth Estimation Engine
- **Apple Depth Pro**: Resolves fine details, hair strands, and metric depth up to 1536×1536 resolution with zero-shot generalization.
- **Depth Anything V2**: Lightweight, robust, and lightning-fast monocular depth estimation optimized for Apple Silicon Neural Engine.
- **Strict On-Demand Download & Zero Resident Memory**: AI models reside in `~/Library/Application Support/DepthStereo/Models/` and are only downloaded upon explicit request. Memory is automatically returned to macOS (100% reclamation) immediately after inference.

### ⚡️ Apple Silicon Native Metal Engine
- **True 2-Layer LDI (Layered Depth Image) Pipeline**: Automatically separates foreground RGBA with alpha matting and reconstructs pristine clean-plate background textures via multi-scale Push-Pull Inpainting, eliminating texture streaking behind foreground subjects.
- **Reprojection Consistency Occlusion Shield**: Mathematically verifies forward-backward projection consistency in Metal shaders to eliminate occlusion edge tearing and ghosting.
- **Direct GPU Rasterization**: High-density 2.5D surface mesh deformation running at silky-smooth 60fps+ ProMotion refresh rates with bilinear depth ray-marching.
- **Pristine Image Quality**: Original pixels, text, and facial details remain 100% sharp without blur, spikiness, or neural artifacts.
- **Ergonomic Stereoscopic Safety**: Real-time angular disparity telemetry, Percival zone of comfort compliance (emerald indicator), and dynamic floating window (DFW) proscenium masking.

### 🥽 Stereoscopic & Spatial Video Export
- **Apple Vision Pro Spatial Video**: Native MV-HEVC encoding for direct viewing in the Apple Vision Pro Photos app.
- **Multiple Stereoscopic Modes**: Parallel (Side-by-Side), Cross-Eye, Dubois Anaglyph, Color/Gray Anaglyph, Interlaced, and Wigglegram Swings.
- **High-Resolution Video Export**: 4K 60fps stereo rendering with timeline keyframe camera paths.
- **Unified `.dstereo` Project Format**: Preserves depth maps, camera animation paths, and stereo calibration non-destructively, complete with custom Finder thumbnails and Quick Look integration.

---

## 🛠️ Tech Stack

| Component | Technology |
| :--- | :--- |
| **Framework** | SwiftUI & AppKit (macOS Native) |
| **Primary Rendering** | Apple Silicon Native Metal (MetalKit / Custom Shaders) |
| **AI Inference** | Apple Depth Pro (Apple ML Research), Depth Anything V2, DDColor, LaMa |
| **Video Engine** | AVFoundation (Apple MV-HEVC Spatial Video & ProRes/H.264/HEVC) |
| **OS Support** | macOS 14.0+ (Apple Silicon Required) |

---

## 📦 Installation

1. **Download**: Get the latest `DepthStereo.dmg` from the [Official Website](https://depthstereo.p-media.jp/).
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
