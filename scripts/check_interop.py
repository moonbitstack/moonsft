#!/usr/bin/env python3
"""Bidirectional conformance check against HuggingFace `safetensors`."""

import pathlib
import shutil
import subprocess
import sys
import tempfile

import numpy as np
from safetensors import safe_open
from safetensors.numpy import load_file, save_file

ROOT = pathlib.Path(__file__).resolve().parent.parent


def main():
    with tempfile.TemporaryDirectory() as tmp:
        tmp_dir = pathlib.Path(tmp)
        in_path = tmp_dir / "from_py.safetensors"
        out_path = tmp_dir / "from_mbt.safetensors"
        tensors = {
            "w_f32": np.array([[1.0, -2.5], [3.25, 4.0]], dtype=np.float32),
            "w_i32": np.array([7, -11, 42], dtype=np.int32),
            "w_u8": np.array([0, 128, 255], dtype=np.uint8),
            "w_bool": np.array([True, False, True], dtype=bool),
        }
        save_file(tensors, str(in_path), metadata={"source": "py", "step": "1"})
        raw_hex = in_path.read_bytes().hex()

        probe_dir = ROOT / "src" / "interop_probe"
        shutil.rmtree(probe_dir, ignore_errors=True)
        probe_dir.mkdir(parents=True)
        try:
            (probe_dir / "moon.pkg").write_text(
                'import {\n  "moonbitstack/moonsft",\n}\n\npkgtype(kind: "executable")\n',
                encoding="utf-8",
            )
            (probe_dir / "main.mbt").write_text(
                f'''
fn hex_to_bytes(s : String) -> Bytes {{
  let len = s.length() / 2
  Bytes::makei(len, fn(i) {{
    let hi = s.at(i * 2).to_int()
    let lo = s.at(i * 2 + 1).to_int()
    let hv = if hi >= 97 {{ hi - 87 }} else if hi >= 65 {{ hi - 55 }} else {{ hi - 48 }}
    let lv = if lo >= 97 {{ lo - 87 }} else if lo >= 65 {{ lo - 55 }} else {{ lo - 48 }}
    ((hv << 4) | lv).to_byte()
  }})
}}

fn bytes_to_hex(b : Bytes) -> String {{
  let hex = "0123456789abcdef"
  let sb = StringBuilder()
  for i = 0; i < b.length(); i = i + 1 {{
    let v = b[i].to_int()
    sb.write_char(hex.at((v >> 4) & 0xf).unsafe_to_char())
    sb.write_char(hex.at(v & 0xf).unsafe_to_char())
  }}
  sb.to_string()
}}

fn main {{
  let raw = hex_to_bytes("{raw_hex}")
  let parsed = @moonsft.SafeTensors::deserialize(raw[:]) catch {{ _ => abort("deserialize failed") }}
  let items : Array[(String, @moonsft.TensorView)] = []
  for name in parsed.names {{
    items.push((name, parsed.get(name).unwrap()))
  }}
  let re = @moonsft.serialize(items, metadata=parsed.metadata) catch {{ _ => abort("serialize failed") }}
  println(bytes_to_hex(re))
}}
''',
                encoding="utf-8",
            )
            res = subprocess.run(
                ["moon", "run", "src/interop_probe", "--target", "native"],
                cwd=ROOT,
                capture_output=True,
                text=True,
            )
        finally:
            shutil.rmtree(probe_dir, ignore_errors=True)
        if res.returncode != 0:
            print(res.stdout)
            print(res.stderr, file=sys.stderr)
            raise SystemExit(res.returncode)
        out_hex = res.stdout.strip().splitlines()[-1].strip()
        out_path.write_bytes(bytes.fromhex(out_hex))
        reloaded = load_file(str(out_path))
        assert set(reloaded.keys()) == set(tensors.keys())
        for k, arr in tensors.items():
            assert np.array_equal(reloaded[k], arr), f"mismatch on {k}"
        with safe_open(str(out_path), framework="numpy") as f:
            assert f.metadata() == {"source": "py", "step": "1"}
        print(f"interop: {len(tensors)} tensors + metadata round-tripped with safetensors")


if __name__ == "__main__":
    main()
