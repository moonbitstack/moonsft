---
name: moonsft
description: Read and write Safetensors tensor weight containers and shard index manifests in MoonBit with zero-copy BytesView slices; use when handling .safetensors files or model.safetensors.index.json in MoonBit.
---

# moonsft

`moonbitstack/moonsft` is a pure MoonBit codec for Safetensors containers and HuggingFace-style shard manifests. Parsed tensors are `TensorView` values whose `data` field is a zero-copy `BytesView` slice of the input buffer.

## Install and import

```bash
moon add moonbitstack/moonsft
```

```text
import {
  "moonbitstack/moonsft",
}
```

## Common tasks

Write a container, read it back without copying tensor bytes, then resolve a tensor name in a shard manifest:

```moonbit
fn main {
  let raw = @moonsft.serialize(
    [
      ("bias", {
        dtype: @moonsft.DType::F32,
        shape: [1],
        data: b"\x00\x00\x80\x3f"[:],
      }),
    ],
    metadata={ "format": "pt" },
  ) catch {
    _ => abort("serialize failed")
  }
  let parsed = @moonsft.SafeTensors::deserialize(raw[:]) catch {
    e => abort("deserialize failed: \{e}")
  }
  let view = parsed.get("bias").unwrap()
  assert_eq(view.data.length(), 4)

  let manifest =
    #|{
    #|  "weight_map": {
    #|    "bias": "model-00001-of-00002.safetensors"
    #|  }
    #|}
  let index = @moonsft.ShardIndex::parse(manifest) catch {
    _ => abort("shard index failed")
  }
  assert_eq(
    index.shard_of("bias"),
    Some("model-00001-of-00002.safetensors"),
  )
  assert_eq(index.shards(), ["model-00001-of-00002.safetensors"])
}
```

## Rules

- Set `max_header_size` on `SafeTensors::deserialize` for untrusted input; a larger header raises `SftError::Exceeded` and malformed headers raise `SftError::Refused`.
- Validate that every tensor's `data` length equals `shape` element count times `DType::byte_size`. `serialize` enforces this and also rejects duplicate names, negative dimensions, and the reserved name `__metadata__`.
- `serialize` writes tensors in deterministic sorted name order with the JSON header space-padded to a multiple of 8 bytes, so equal inputs produce equal bytes.
- `TensorView::data` borrows the parsed buffer; call `to_owned()` when bytes must outlive the input.
- `ShardIndex::parse` requires a `weight_map` of string filenames; `metadata.total_size` is optional and must be an integer if present. `shard_of` returns `None` for unknown names.
