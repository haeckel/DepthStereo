#!/usr/bin/env python3
"""
LaMa (Large Mask Inpainting) -> CoreML (LaMaOutpaint.mlpackage) 変換スクリプト

SplatStereo の「高速補完 (Fast Outpaint)」モードで使用する軽量インペイントモデルを生成します。
入力:
  - image: Float32 (1, 3, 512, 512) [0.0 - 1.0]
  - mask:  Float32 (1, 1, 512, 512) [0.0 (保持) or 1.0 (補完領域)]
出力:
  - inpainted: Float32 (1, 3, 512, 512) [0.0 - 1.0]
"""

import argparse
from pathlib import Path
import numpy as np
import torch
import coremltools as ct
import coremltools.optimize.coreml as cto


def convert_lama_torchscript(jit_path: Path, output_dir: Path, resolution: int = 512):
    print(f"Loading TorchScript LaMa from {jit_path}...")
    model = torch.jit.load(str(jit_path), map_location="cpu").eval()

    print(f"Converting to CoreML ({resolution}x{resolution})...")
    mlmodel = ct.convert(
        model,
        inputs=[
            ct.TensorType(name="image", shape=(1, 3, resolution, resolution), dtype=np.float32),
            ct.TensorType(name="mask", shape=(1, 1, resolution, resolution), dtype=np.float32),
        ],
        outputs=[ct.TensorType(name="inpainted", dtype=np.float32)],
        minimum_deployment_target=ct.target.macOS14,
        compute_precision=ct.precision.FLOAT16,
    )

    print("Applying 8-bit palettization...")
    op_config = cto.OpPalettizerConfig(mode="kmeans", nbits=8, weight_threshold=512)
    opt_config = cto.OptimizationConfig(global_config=op_config)
    mlmodel = cto.palettize_weights(mlmodel, config=opt_config)

    output_dir.mkdir(parents=True, exist_ok=True)
    out_path = output_dir / "LaMaOutpaint.mlpackage"
    mlmodel.save(str(out_path))
    print(f"Saved: {out_path}")


def main():
    parser = argparse.ArgumentParser(description="Convert LaMa TorchScript model to CoreML")
    parser.add_argument("--jit-model", type=Path, required=True, help="Path to big-lama.pt TorchScript file")
    parser.add_argument("--output-dir", type=Path, default=Path("./Models"))
    parser.add_argument("--resolution", type=int, default=512)
    args = parser.parse_args()

    convert_lama_torchscript(args.jit_model, args.output_dir, args.resolution)


if __name__ == "__main__":
    main()
