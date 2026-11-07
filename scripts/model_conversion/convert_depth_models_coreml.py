#!/usr/bin/env python3
"""
DepthStereo 単眼深度推定モデル Core ML (.mlpackage) 変換スクリプト
================================================================
提案A: MoGe-2 (Ruicheng/moge-2-vitb-normal, Ruicheng/moge-2-vitl-normal) [MIT License]
提案B: Depth Anything 3 Mono-Large (depth-anything/DA3MONO-LARGE) [Apache 2.0]
       Depth Anything V2 Large (depth-anything/Depth-Anything-V2-Large-hf)

注意:
DepthStereo アプリ本体にはワンクリックの Hugging Face Core ML 自動ダウンローダー
(`ModelDownloader.swift`) が組み込まれているため、通常利用時は本スクリプトの実行は不要です。
独自解像度やカスタム量子化 (FP16 / INT8) で `.mlpackage` を再ビルドしたい場合に使用してください。
"""

import argparse
from pathlib import Path
import numpy as np
import torch
import torch.nn as nn

DEFAULT_OUTPUT_DIR = (
    Path.home() / "Library" / "Application Support" / "DepthStereo" / "Models"
)


class MoGe2CoreMLWrapper(nn.Module):
    """MoGe-2 (ViT-B / ViT-L Normal) を Core ML エクスポート用にラップするモジュール"""

    def __init__(self, moge_model: nn.Module):
        super().__init__()
        self.model = moge_model

    def forward(self, image: torch.Tensor):
        # image: (1, 3, H, W) in [0, 1]
        out = self.model.forward(image, num_tokens=None)
        points = out["points"]  # (1, H, W, 3) or (1, 3, H, W)
        if points.shape[-1] == 3:
            points = points.permute(0, 3, 1, 2).contiguous()
        depth = points[:, 2:3, :, :]
        normal = out.get("normal", torch.zeros_like(points))
        if normal.shape[-1] == 3:
            normal = normal.permute(0, 3, 1, 2).contiguous()
        mask = out.get("mask", torch.ones_like(depth))
        if mask.ndim == 3:
            mask = mask.unsqueeze(1)
        metric_scale = out.get("metric_scale", torch.ones((1,), dtype=points.dtype))
        return depth, normal, mask.float(), metric_scale


def convert_moge2(variant: str = "vitb", resolution: int = 504, output_dir: Path = DEFAULT_OUTPUT_DIR):
    import coremltools as ct
    from moge.model.v2 import MoGeModel

    repo_id = (
        "Ruicheng/moge-2-vitb-normal"
        if variant == "vitb"
        else "Ruicheng/moge-2-vitl-normal"
    )
    package_name = (
        "MoGe2_ViTB_Normal_504.mlpackage"
        if variant == "vitb"
        else "moge2-vitl-normal-mixed.mlpackage"
    )
    print(f"[MoGe-2] Loading {repo_id} ...")
    base_model = MoGeModel.from_pretrained(repo_id).cpu().eval()
    wrapper = MoGe2CoreMLWrapper(base_model).eval()

    dummy_input = torch.rand(1, 3, resolution, resolution, dtype=torch.float32)
    with torch.no_grad():
        traced = torch.jit.trace(wrapper, dummy_input, strict=False)

    print(f"[MoGe-2] Converting to Core ML FP16 ({resolution}x{resolution}) ...")
    mlmodel = ct.convert(
        traced,
        inputs=[ct.TensorType(name="image", shape=dummy_input.shape, dtype=np.float32)],
        outputs=[
            ct.TensorType(name="depth", dtype=np.float32),
            ct.TensorType(name="normal", dtype=np.float32),
            ct.TensorType(name="mask", dtype=np.float32),
            ct.TensorType(name="metric_scale", dtype=np.float32),
        ],
        compute_precision=ct.precision.FLOAT16,
        minimum_deployment_target=ct.target.macOS14,
    )

    output_dir.mkdir(parents=True, exist_ok=True)
    save_path = output_dir / package_name
    mlmodel.save(str(save_path))
    print(f"[MoGe-2] Saved Core ML package to: {save_path}")


def convert_hf_depth(repo_id: str, package_name: str, resolution: int, output_dir: Path = DEFAULT_OUTPUT_DIR):
    import coremltools as ct
    from transformers import AutoModelForDepthEstimation

    class HFDepthWrapper(nn.Module):
        def __init__(self, model: nn.Module):
            super().__init__()
            self.model = model

        def forward(self, image: torch.Tensor):
            outputs = self.model(image)
            return outputs.predicted_depth

    print(f"[HF Depth] Loading {repo_id} ...")
    model = AutoModelForDepthEstimation.from_pretrained(repo_id).cpu().eval()
    wrapper = HFDepthWrapper(model).eval()

    dummy_input = torch.rand(1, 3, resolution, resolution, dtype=torch.float32)
    with torch.no_grad():
        traced = torch.jit.trace(wrapper, dummy_input, strict=False)

    print(f"[HF Depth] Converting to Core ML FP16 ({resolution}x{resolution}) ...")
    mlmodel = ct.convert(
        traced,
        inputs=[
            ct.ImageType(
                name="image",
                shape=dummy_input.shape,
                scale=1.0 / (255.0 * 0.226),
                bias=[-0.485 / 0.229, -0.456 / 0.224, -0.406 / 0.225],
                color_layout=ct.colorlayout.RGB,
            )
        ],
        outputs=[ct.TensorType(name="depth", dtype=np.float32)],
        compute_precision=ct.precision.FLOAT16,
        minimum_deployment_target=ct.target.macOS14,
    )

    output_dir.mkdir(parents=True, exist_ok=True)
    save_path = output_dir / package_name
    mlmodel.save(str(save_path))
    print(f"[HF Depth] Saved Core ML package to: {save_path}")


def main():
    parser = argparse.ArgumentParser(description="Convert MoGe-2 / Depth Anything V3 / V2 to Core ML")
    parser.add_argument(
        "--model",
        choices=["moge2-vitb", "moge2-vitl", "da3-mono-large", "dav2-large"],
        required=True,
        help="Target depth model to convert",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=DEFAULT_OUTPUT_DIR,
        help="Destination directory for .mlpackage",
    )
    args = parser.parse_args()

    if args.model == "moge2-vitb":
        convert_moge2("vitb", 504, args.output_dir)
    elif args.model == "moge2-vitl":
        convert_moge2("vitl", 728, args.output_dir)
    elif args.model == "da3-mono-large":
        convert_hf_depth("depth-anything/DA3MONO-LARGE", "DepthAnythingV3Mono.mlpackage", 504, args.output_dir)
    elif args.model == "dav2-large":
        convert_hf_depth(
            "depth-anything/Depth-Anything-V2-Large-hf",
            "DepthAnything_v2_large.mlpackage",
            518,
            args.output_dir,
        )


if __name__ == "__main__":
    main()
