<p align="center">
  <img src="docs/assets/logo.svg" width="84" height="84" alt="moonsft logo">
</p>

<h1 align="center">moonsft</h1>

<p align="center">Zero-copy Safetensors weight container and shard index codec for MoonBit.</p>

<p align="center">
  <a href="https://moonbitstack.github.io/moonsft/"><strong>Homepage</strong></a> ·
  <a href="https://moonbitstack.github.io/moonsft/guide.html"><strong>Guide</strong></a> ·
  <a href="https://moonbitstack.github.io/moonsft/api.html"><strong>API reference</strong></a> ·
  <a href="https://mooncakes.io/docs/moonbitstack/moonsft"><strong>mooncakes</strong></a>
</p>

`moonsft` reads and writes Safetensors containers and `model.safetensors.index.json` shard manifests in MoonBit. The container is kept as its three real parts — an 8-byte little-endian header length, a JSON header padded to a multiple of 8 bytes, and contiguous tensor bytes — and parsed tensors are exposed as zero-copy `BytesView` slices into the buffer you pass in.

## Features

| Area | Public surface | What it does |
|:--|:--|:--|
| DType | `DType`, `DType::code`, `DType::from_code`, `DType::byte_size` | All 15 scalar codes (`BOOL`, `U8`, `I8`, `I16`, `U16`, `I32`, `U32`, `I64`, `U64`, `F16`, `BF16`, `F8_E4M3`, `F8_E5M2`, `F32`, `F64`) and their 1–8 byte element widths |
| Read | `SafeTensors`, `SafeTensors::deserialize`, `SafeTensors::get`, `SafeTensors::length`, `TensorView` | Strict header validation with `max_header_size`; returns zero-copy `TensorView` slices and string metadata |
| Write | `serialize` | Deterministic sorted tensor order, space-padded 8-byte header, contiguous payloads, reserved `__metadata__` name |
| Route | `ShardIndex`, `ShardIndex::parse`, `ShardIndex::shard_of`, `ShardIndex::shards` | Parses `weight_map` and optional `total_size`; resolves a tensor name or lists distinct shard files |
| Errors | `SftError` | `Refused` explains malformed input; `Exceeded` reports a header above `max_header_size` |

The library is pure MoonBit and builds for `wasm`, `wasm-gc`, `js` and `native`.

## Install

```bash
moon add moonbitstack/moonsft
```

Add the package to the `moon.pkg` of any package that uses it:

```text
import {
  "moonbitstack/moonsft",
}
```

## Quickstart

```moonbit
fn main {
  let raw = @moonsft.serialize(
    [
      (
        "weight",
        {
          dtype: @moonsft.DType::F32,
          shape: [2],
          data: b"\x00\x00\x80\x3f\x00\x00\x00\x40"[:],
        },
      ),
    ],
    metadata={ "format": "pt" },
  ) catch {
    _ => abort("serialize failed")
  }
  let parsed = @moonsft.SafeTensors::deserialize(raw[:]) catch {
    _ => abort("deserialize failed")
  }
  let view = parsed.get("weight").unwrap()
  assert_eq(parsed.length(), 1)
  assert_eq(view.dtype, @moonsft.DType::F32)
  assert_eq(view.shape, [2])
  assert_eq(view.data.length(), 8)
  assert_eq(parsed.metadata.get("format"), Some("pt"))
}
```

`view.data` is a `BytesView` into `raw`; no tensor payload is copied. Call `to_owned()` when the data must outlive `raw`.

## Shard manifests

```moonbit
let manifest =
  #|{
  #|  "metadata": { "total_size": 4096 },
  #|  "weight_map": {
  #|    "model.embed.weight": "model-00001-of-00002.safetensors",
  #|    "lm_head.weight": "model-00002-of-00002.safetensors"
  #|  }
  #|}
let index = @moonsft.ShardIndex::parse(manifest) catch {
  _ => abort("shard index failed")
}
assert_eq(index.total_size, Some(4096L))
assert_eq(
  index.shard_of("lm_head.weight"),
  Some("model-00002-of-00002.safetensors"),
)
assert_eq(index.shards(), [
  "model-00001-of-00002.safetensors", "model-00002-of-00002.safetensors",
])
```

`shard_of` returns `None` for a name that is not in `weight_map`. `shards()` returns the deduplicated, sorted list of shard filenames.

## Validation

`SafeTensors::deserialize` checks the header before returning any view:

- `max_header_size` bounds the 8-byte header length; larger values raise `Exceeded`.
- The header must be strict JSON describing a JSON object.
- Every tensor entry needs a known string `dtype`, an integer `shape` array, and exactly two integer `data_offsets`.
- Shape element count times dtype width must equal the `data_offsets` span, within `Int32` range.
- Offset spans must be contiguous from `0` to the end of the payload, with no overlaps, gaps, or trailing unreferenced bytes.
- `__metadata__`, when present, must be an object whose values are all strings.

```moonbit
let truncated = b"\x35\x00\x00\x00\x00\x00\x00\x00{\"a\":{\"dtype\":\"U8\",\"shape\":[2],\"data_offsets\":[0,2]}}"
let outcome = Ok(@moonsft.SafeTensors::deserialize(truncated[:])) catch {
  e => Err(e)
}
assert_true(outcome is Err(@moonsft.SftError::Refused(_)))
```

`serialize` also rejects duplicate tensor names, the reserved name `__metadata__`, data lengths that do not match `shape`, and negative dimensions.

## Documentation

| Page | Contents |
|:--|:--|
| [Homepage](https://moonbitstack.github.io/moonsft/) | Resin-slab overview, etched container section, spectral core plane and live bench |
| [Guide](https://moonbitstack.github.io/moonsft/guide.html) | Seven progressive steps from install to shard manifests, each with compiled code and real output |
| [API reference](https://moonbitstack.github.io/moonsft/api.html) | Every public value, type, method, field, variant and error |
| [Showcase](https://moonbitstack.github.io/moonsft/showcase.html) | Browser bench compiled from MoonBit, live slices, core plane, shard routing and dtype spectrum |

## Conformance

CI verifies all targets on `ubuntu-26.04`, `macos-26`, and `windows-2025`, and runs a parallel `conformance` job covering `scripts/check_interop.py`, formal law invariants under `src/laws/`.

## Licence

Apache-2.0. See [LICENSE](LICENSE).
