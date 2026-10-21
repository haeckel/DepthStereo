#!/usr/bin/env python3
"""
EmbeddingGemma 2 (google/embeddinggemma-2) -> CoreML 変換スクリプト
および SplatStereo 周辺拡張 (Outpainting) 用 シーンプロンプト埋め込み辞書の事前計算ツール

使用方法:
  pip install torch transformers sentence-transformers coremltools pillow numpy
  python scripts/model_conversion/convert_embeddinggemma2.py --output-dir ./Models
"""

import argparse
import json
from pathlib import Path
import numpy as np
import torch
import torch.nn as nn

MODEL_ID = "google/embeddinggemma-2"
IMAGE_SIZE = 448


class EmbeddingGemma2VisionWrapper(nn.Module):
    """
    google/embeddinggemma-2 から不要な Audio エンコーダー (300M) を除外し、
    画像テンソル (1, 3, H, W) から L2 正規化済みの 768 次元マルチモーダル埋め込みを出力するラッパー。
    """

    def __init__(self, base_model: nn.Module):
        super().__init__()
        if hasattr(base_model, "audio_tower"):
            delattr(base_model, "audio_tower")
        self.model = base_model.eval()

    def forward(self, pixel_values: torch.Tensor) -> torch.Tensor:
        if hasattr(self.model, "get_image_features"):
            emb = self.model.get_image_features(pixel_values=pixel_values)
        else:
            outputs = self.model(pixel_values=pixel_values)
            emb = outputs.image_embeds if hasattr(outputs, "image_embeds") else outputs[0]
        return torch.nn.functional.normalize(emb, p=2, dim=-1)


def convert_vision_to_coreml(output_dir: Path, quantize_nbits: int = 8) -> Path:
    import coremltools as ct
    import coremltools.optimize.coreml as cto
    from transformers import AutoModel

    print(f"[1/2] Loading {MODEL_ID} for Vision CoreML export...")
    base_model = AutoModel.from_pretrained(MODEL_ID, torch_dtype=torch.float32)
    wrapper = EmbeddingGemma2VisionWrapper(base_model)

    dummy_input = torch.randn(1, 3, IMAGE_SIZE, IMAGE_SIZE, dtype=torch.float32)
    with torch.no_grad():
        traced = torch.jit.trace(wrapper, dummy_input)

    print("Converting to CoreML (.mlpackage)...")
    mlmodel = ct.convert(
        traced,
        inputs=[
            ct.ImageType(
                name="image",
                shape=(1, 3, IMAGE_SIZE, IMAGE_SIZE),
                scale=1.0 / (255.0 * 0.5),
                bias=[-1.0, -1.0, -1.0],
                color_layout=ct.colorlayout.RGB,
            )
        ],
        outputs=[ct.TensorType(name="embedding", dtype=np.float32)],
        minimum_deployment_target=ct.target.macOS14,
        compute_precision=ct.precision.FLOAT16,
    )

    if quantize_nbits in (4, 6, 8):
        print(f"Quantizing weights to {quantize_nbits}-bit...")
        op_config = cto.OpPalettizerConfig(mode="kmeans", nbits=quantize_nbits, weight_threshold=512)
        opt_config = cto.OptimizationConfig(global_config=op_config)
        mlmodel = cto.palettize_weights(mlmodel, config=opt_config)

    output_dir.mkdir(parents=True, exist_ok=True)
    out_path = output_dir / "EmbeddingGemma2Vision.mlpackage"
    mlmodel.save(str(out_path))
    print(f"Saved CoreML model to: {out_path}")
    return out_path


def build_prompt_bank(prompt_json_path: Path, output_bin_path: Path):
    from sentence_transformers import SentenceTransformer

    print(f"[2/2] Computing 768-dim text embeddings for prompt bank ({prompt_json_path})...")
    with open(prompt_json_path, "r", encoding="utf-8") as f:
        catalog = json.load(f)

    queries = [entry["query"] for entry in catalog]
    st_model = SentenceTransformer(MODEL_ID)
    embeddings = st_model.encode(queries, normalize_embeddings=True)
    embeddings_f32 = np.asarray(embeddings, dtype=np.float32)

    output_bin_path.parent.mkdir(parents=True, exist_ok=True)
    embeddings_f32.tofile(str(output_bin_path))
    print(f"Saved binary prompt matrix ({embeddings_f32.shape}) to: {output_bin_path}")


def main():
    parser = argparse.ArgumentParser(description="Convert EmbeddingGemma 2 Vision to CoreML")
    parser.add_argument("--output-dir", type=Path, default=Path("./Models"))
    parser.add_argument("--quantize-bits", type=int, default=8, choices=[0, 4, 6, 8])
    parser.add_argument(
        "--prompt-json",
        type=Path,
        default=Path(__file__).resolve().parents[2] / "SHARP" / "outpaint_prompt_bank.json",
    )
    parser.add_argument("--skip-vision", action="store_true")
    parser.add_argument("--skip-prompt-bank", action="store_true")
    args = parser.parse_args()

    if not args.skip_vision:
        convert_vision_to_coreml(args.output_dir, quantize_nbits=args.quantize_bits)

    if not args.skip_prompt_bank and args.prompt_json.exists():
        bin_out = args.output_dir / "outpaint_prompt_bank.bin"
        build_prompt_bank(args.prompt_json, bin_out)


if __name__ == "__main__":
    main()
