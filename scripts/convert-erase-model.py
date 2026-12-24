"""Convert MI-GAN (Places2, 512; MIT) to the Core ML program that Erase Object uses.

It takes a 1x4x512x512 array (which pixels are known, as 0.5 or -0.5, then red, green
and blue from -1 to 1 with 0 in the hole) and returns the 1x3x512x512 filled picture.

Rebuild Seurat/EraseFill.mlpackage: in a throwaway venv, pip install "torch==2.7.*"
"coremltools>=8.3,<9" onnx onnxruntime onnx2torch "numpy<2", download migan.onnx from
huggingface.co/andraniksargsyan/migan (a copy of github.com/Picsart-AI-Research/MI-GAN),
then: python convert-erase-model.py migan.onnx EraseFill.mlpackage
"""
import os
import sys
import tempfile

import coremltools as ct
import numpy as np
import onnx
import onnxruntime as ort
import torch
from onnx2torch import convert
from onnxruntime.tools.onnx_model_utils import make_dim_param_fixed

SIDE = 512
source, destination = sys.argv[1:3]

with tempfile.TemporaryDirectory() as folder:
    def at(name):
        return os.path.join(folder, name)

    # Fix the size and let ONNX Runtime work out everything that depends only on it.
    model = onnx.load(source)
    for name, value in dict(batch_size=1, height=SIDE, width=SIDE).items():
        make_dim_param_fixed(model.graph, name, value)
    onnx.save(model, at("fixed.onnx"))
    options = ort.SessionOptions()
    options.graph_optimization_level = ort.GraphOptimizationLevel.ORT_ENABLE_BASIC
    options.optimized_model_filepath = at("folded.onnx")
    ort.InferenceSession(at("fixed.onnx"), options, providers=["CPUExecutionProvider"])

    # Keep only the network, from its four-layer input (the one Concat) to its raw
    # output (1299): Seurat does the resizing and blending around it itself.
    model = onnx.shape_inference.infer_shapes(onnx.load(at("folded.onnx")))
    onnx.save(model, at("shaped.onnx"))
    start = next(node for node in model.graph.node if node.op_type == "Concat").output[0]
    onnx.utils.extract_model(at("shaped.onnx"), at("core.onnx"), [start], ["1299"])

    network = convert(at("core.onnx")).eval()
    example = torch.randn(1, 4, SIDE, SIDE).clamp(-1, 1)
    expected = ort.InferenceSession(at("core.onnx"), providers=["CPUExecutionProvider"]).run(None, {start: example.numpy()})[0]
    program = ct.convert(torch.jit.trace(network, example),
                         inputs=[ct.TensorType(name="input", shape=example.shape)],
                         outputs=[ct.TensorType(name="filled")],
                         minimum_deployment_target=ct.target.macOS14, compute_precision=ct.precision.FLOAT16)
    program.author = "Picsart AI Research (PAIR)"
    program.license = "MIT"
    program.short_description = "MI-GAN: fills in the unknown part of a 512 x 512 picture."
    program.save(destination)

difference = np.abs(program.predict({"input": example.numpy()})["filled"] - expected)
print(f"Differs from the original by {difference.mean():.4f} on average, {difference.max():.4f} at most (of 2)")
