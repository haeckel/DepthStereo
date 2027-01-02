# Third-Party Notices & Licenses

DepthStereo incorporates open-source software and components. This document provides notice of the third-party components and their respective open-source licenses used in this application.

---

## 1. MetalSplatter

The Apple Silicon native Gaussian Splatting rasterizer, PLY/Splat file parsers, and GPU pipeline components (`SHARP/MetalRender/MetalSplatter/`, `SHARP/MetalRender/PLYIO/`, `SHARP/MetalRender/Scene/`) are based on or derived from **[MetalSplatter](https://github.com/scier/MetalSplatter)**, used under the MIT License:

```text
MIT License

Copyright (c) 2026 Sean Cier

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

## 2. Three.js

Three.js is used for the legacy WebGL 2.0 rendering fallback and math utilities, licensed under the MIT License:

```text
The MIT License

Copyright © 2010-2026 three.js authors

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in
all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN
THE SOFTWARE.
```

---

## 3. StereoStudioCore & Apple Depth Pro / Depth Pro 2

- **StereoStudioCore**: Shared foundational Swift package for the StereoStudio Labs family (`ViewStereo`, `2DtoStereo`, `SplatStereo`, `DepthStereo`, `PanorStereo`), providing Dark-First studio UI components, cross-app AI model management (`~/Library/Application Support/StereoStudio/Models/`), 2-layer LDI soft-edge Color Unmixing & `highResTileMode` ROI LaMa clean-plate generation (`StudioCleanPlateGenerator`), MV-HEVC Spatial Photo/Video export, ergonomic calculations, inter-app handoff (`StudioHandoff`), and auto-update support.
- **Apple Depth Pro & Apple Depth Pro 2 (Small / Base / Large / H+ — `depthpro2-{s,b,l,h}_w4.mlpackage`, On-Demand Core ML, Multi-function `res_854x480` / `res_1280x720`)**:
  - Source: [apple/ml-depth-pro](https://github.com/apple/ml-depth-pro) / [apple-aiml-research/ml-depth-pro-2](https://github.com/apple-aiml-research/ml-depth-pro-2) / [apple/DepthPro2-coreml](https://huggingface.co/apple/DepthPro2-coreml)
  - License: Apple Machine Learning Research Model License Agreement (Apple AMLR — Non-commercial / Research Purposes only; user-initiated on-demand download, not bundled)

---

## 4. DDColor (CoreML)

The monochrome photo colorization engine incorporates models and algorithms derived from **[DDColor: Towards Photo-Realistic Image Colorization via Dual Decoders](https://github.com/piddnad/DDColor)** (Kang et al., ICCV 2023), licensed under the Apache License, Version 2.0:
- Source: [piddnad/DDColor](https://github.com/piddnad/DDColor)
- Core ML Packages: `DDColor-Large FP16` ([haeckel/StereoStudio-Models](https://github.com/haeckel/StereoStudio-Models)) and `DDColor-Tiny-CoreML` ([mlboydaisuke/DDColor-Tiny-CoreML](https://huggingface.co/mlboydaisuke/DDColor-Tiny-CoreML), Core ML conversion by Daisuke Majima)
- License: Apache License, Version 2.0 (http://www.apache.org/licenses/LICENSE-2.0)

---

## 5. LaMa Inpainting (CoreML)

The resolution-free high-precision extrapolation, 2-layer LDI clean-plate generation (`highResTileMode` ROI), and peripheral outpainting engine incorporates models derived from **[LaMa: Large Mask Inpainting](https://github.com/advimman/lama)** (Suvorov et al., WACV 2022), with Core ML conversion by Daisuke Majima, licensed under the Apache License, Version 2.0:
- Source: [advimman/lama](https://github.com/advimman/lama) (Copyright (c) 2021 Samsung Research)
- Core ML Package: [mlboydaisuke/LaMa-CoreML](https://huggingface.co/mlboydaisuke/LaMa-CoreML)
- License: Apache License, Version 2.0 (http://www.apache.org/licenses/LICENSE-2.0)

---

## 6. MoGe-2 (Monocular Geometry Estimation with Sharp Normal Maps)

The affine-invariant metric point map, surface normal, and sky segmentation estimation engine incorporates models derived from **[MoGe-2: Accurate Monocular Geometry with Metric Scale and Sharp Details](https://github.com/microsoft/MoGe)** by Microsoft Research, licensed under the MIT License:
- Source: [microsoft/MoGe](https://github.com/microsoft/MoGe) (`Ruicheng/moge-2-vitb-normal`, `Ruicheng/moge-2-vitl-normal`)
- Core ML Packages: [mlboydaisuke/MoGe-2-ViT-B-CoreML](https://huggingface.co/mlboydaisuke/MoGe-2-ViT-B-CoreML), [Kaziko/moge-2-vitl-normal-coreml](https://huggingface.co/Kaziko/moge-2-vitl-normal-coreml)
- License: MIT License (https://opensource.org/licenses/MIT)

---

## 7. Depth Anything 3 & Depth Anything V2

The monocular depth estimation engine supports models from **[Depth Anything 3](https://github.com/ByteDance-Seed/Depth-Anything-3)** (`DA3Mono-Large`) and **[Depth Anything V2](https://github.com/DepthAnything/Depth-Anything-V2)**:
- Depth Anything 3 (`DA3Mono-Large`): Copyright (c) 2025 ByteDance Seed, licensed under the Apache License, Version 2.0 (http://www.apache.org/licenses/LICENSE-2.0). Core ML Package: [sdkv2/DepthAnythingV3Mono-CoreML](https://huggingface.co/sdkv2/DepthAnythingV3Mono-CoreML).
- Depth Anything V2 Small: Licensed under the Apache License, Version 2.0. Core ML Package: [apple/coreml-depth-anything-v2-small](https://huggingface.co/apple/coreml-depth-anything-v2-small).
- Depth Anything V2 Large: Licensed under the CC-BY-NC-4.0 License (Non-commercial evaluation/research). Core ML Package: [coreml-projects/Depth-Anything-V2-Large-coreml](https://huggingface.co/coreml-projects/Depth-Anything-V2-Large-coreml).


