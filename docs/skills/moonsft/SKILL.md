---
name: moonsft
description: Zero-copy Safetensors tensor weight container and shard index codec for MoonBit.
---

# moonsft

Use `moonbitstack/moonsft` to read and write Safetensors files and `model.safetensors.index.json` manifests with zero-copy `BytesView` tensor slices.

```moonbit
fn main {
  let raw = @moonsft.serialize(
    [("bias", { dtype: F32, shape: [1], data: b"\x00\x00\x80\x3f"[:] })],
  ) catch {
    _ => abort("serialize failed")
  }
  let parsed = @moonsft.SafeTensors::deserialize(raw[:]) catch {
    _ => abort("deserialize failed")
  }
  ignore(parsed.get("bias"))
}
```
