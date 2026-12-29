name = "moonbitstack/moonsft"

version = "0.2.0"

readme = "README.md"

repository = "https://github.com/moonbitstack/moonsft"

license = "Apache-2.0"

keywords = [
  "safetensors",
  "tensors",
  "weights",
  "sharded-weights",
  "model-checkpoint",
  "huggingface",
  "fp8",
  "fp4",
  "microscaling",
  "quantization",
  "ml",
  "ai",
  "zero-copy",
  "serialization",
]

description = "Zero-copy Safetensors weight container and shard index codec for MoonBit."

source = "src"

import {
  "moonbitstack/moonvar@0.6.0",
  "moonbitstack/moonjson@0.8.0",
  "moonbitstack/moonknob@0.5.0",
}
