"""Convert Real-ESRGAN's compact general model (realesr-general-x4v3, BSD-3) to a
Core ML program that takes a 256x256 RGB tile and returns the 1024x1024 tile.

Rebuild Seurat/Enlarge4x.mlpackage: in a throwaway venv, pip install torch coremltools
numpy pillow, download realesr-general-x4v3.pth from the Real-ESRGAN v0.2.5.0 release,
then: python convert-enlarge-model.py realesr-general-x4v3.pth Enlarge4x.mlpackage
"""
import sys

import coremltools as ct
import numpy as np
import torch
import torch.nn as nn
import torch.nn.functional as F

TILE = 256


class SRVGGNetCompact(nn.Module):
    """The compact super-resolution network from Real-ESRGAN (basicsr, BSD-3)."""

    def __init__(self, num_in_ch=3, num_out_ch=3, num_feat=64, num_conv=32, upscale=4):
        super().__init__()
        self.upscale = upscale
        self.body = nn.ModuleList()
        self.body.append(nn.Conv2d(num_in_ch, num_feat, 3, 1, 1))
        self.body.append(nn.PReLU(num_parameters=num_feat))
        for _ in range(num_conv):
            self.body.append(nn.Conv2d(num_feat, num_feat, 3, 1, 1))
            self.body.append(nn.PReLU(num_parameters=num_feat))
        self.body.append(nn.Conv2d(num_feat, num_out_ch * upscale * upscale, 3, 1, 1))
        self.upsampler = nn.PixelShuffle(upscale)

    def forward(self, x):
        out = x
        for layer in self.body:
            out = layer(out)
        out = self.upsampler(out)
        return out + F.interpolate(x, scale_factor=self.upscale, mode="nearest")


class ImageWrapper(nn.Module):
    """0-255 image in, 0-255 image out, as Core ML image types expect."""

    def __init__(self, net):
        super().__init__()
        self.net = net

    def forward(self, x):
        return torch.clamp(self.net(x / 255.0), 0, 1) * 255.0


def main(weights, out):
    state = torch.load(weights, map_location="cpu", weights_only=True)
    state = state.get("params_ema", state.get("params", state))
    net = SRVGGNetCompact()
    net.load_state_dict(state, strict=True)
    model = ImageWrapper(net).eval()

    example = torch.rand(1, 3, TILE, TILE) * 255
    traced = torch.jit.trace(model, example)
    mlmodel = ct.convert(
        traced,
        inputs=[ct.ImageType(name="image", shape=example.shape, color_layout=ct.colorlayout.RGB)],
        outputs=[ct.ImageType(name="enlarged", color_layout=ct.colorlayout.RGB)],
        convert_to="mlprogram",
        minimum_deployment_target=ct.target.macOS14,
    )
    mlmodel.short_description = "Real-ESRGAN compact general model (realesr-general-x4v3): 4x super-resolution of a 256x256 tile."
    mlmodel.author = "Xintao Wang et al., Real-ESRGAN (BSD 3-Clause)"
    mlmodel.license = "BSD 3-Clause; see https://github.com/xinntao/Real-ESRGAN"
    mlmodel.save(out)

    # Check Core ML agrees with PyTorch on a real-looking tile.
    from PIL import Image
    rng = np.random.default_rng(1)
    base = np.kron(rng.integers(0, 255, (16, 16, 3)), np.ones((16, 16, 1))).astype(np.uint8)
    with torch.no_grad():
        ref = model(torch.from_numpy(base).permute(2, 0, 1)[None].float())[0].permute(1, 2, 0).numpy()
    got = np.asarray(mlmodel.predict({"image": Image.fromarray(base)})["enlarged"].convert("RGB")).astype(np.float32)
    print("output", got.shape, "mean abs diff vs PyTorch", float(np.abs(got - ref).mean()))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
