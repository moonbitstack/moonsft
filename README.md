# moonsft

Zero-copy [Safetensors](https://huggingface.co/docs/safetensors) weight container and shard index (`model.safetensors.index.json`) codec for MoonBit.

## Install

```bash
moon add moonbitstack/moonsft
```

## Quickstart

```moonbit
fn main {
  let raw = @moonsft.serialize(
    [
      (
        "weight",
        { dtype: F32, shape: [2], data: b"\x00\x00\x80\x3f\x00\x00\x00\x40"[:] },
      ),
    ],
    metadata={ "format": "pt" },
  ) catch {
    _ => abort("serialize failed")
  }
  let parsed = @moonsft.SafeTensors::deserialize(raw[:]) catch {
    _ => abort("deserialize failed")
  }
  assert_eq(parsed.length(), 1)
}
```

## Conformance

`moonsft` is verified against the official Safetensors specification and Python `safetensors`:

- **Bidirectional interop**: `scripts/check_interop.py` tests round-trip byte and tensor equality across all supported DTypes against Python `safetensors` in CI.
- **Adversarial & malformed header checks**: `src/sft_test.mbt` rejects truncated headers, `max_header_size` bombs (`Exceeded`), integer shape overflows, overlapping offsets, gaps/holes, non-zero starts, trailing unreferenced bytes, and non-string metadata.
- **Formal laws**: `src/laws` proves 8-byte header alignment (`pad8`) and contiguous non-overlapping span invariants (`moon prove src/laws`).

## Licence

Apache-2.0. See [LICENSE](LICENSE).
