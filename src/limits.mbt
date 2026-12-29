// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Resource limits enforced when parsing Safetensors headers.
#derive(Eq, @debug.Debug)
pub(all) struct Limits {
  /// Maximum permitted JSON header length in bytes.
  max_header_size : Int32
  /// Maximum permitted number of tensor entries in a header.
  max_tensors : Int32
  /// Maximum permitted tensor rank (number of shape dimensions).
  max_ndim : Int32
}

///|
/// Default container limits matching upstream safetensors conventions:
/// 100 MB header ceiling, 65,536 tensors, and rank 32.
pub let limits : Limits = {
  max_header_size: 100_000_000,
  max_tensors: 65_536,
  max_ndim: 32,
}

///|
/// Build a `Limits` value, falling back to [`limits`] for omitted fields.
pub fn Limits::new(
  max_header_size~ : Int32 = limits.max_header_size,
  max_tensors~ : Int32 = limits.max_tensors,
  max_ndim~ : Int32 = limits.max_ndim,
) -> Limits {
  { max_header_size, max_tensors, max_ndim, }
}

///|
/// Merge preset, `limits`, and flat overrides via `@moonknob` three-tier
/// precedence (`Preset < Config < Flat`), settling conflicts with `clash`.
#callsite(autofill(loc))
pub fn Limits::resolve(
  limits~ : Limits = limits,
  max_header_size? : Int32,
  max_tensors? : Int32,
  max_ndim? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[Limits] = Ignore,
  loc~ : SourceLoc,
) -> Limits raise SftError {
  let merge = @moonknob.Merge::new(wins)
  let h = merge.pick("max_header_size", limits.max_header_size, max_header_size)
  let t = merge.pick("max_tensors", limits.max_tensors, max_tensors)
  let d = merge.pick("max_ndim", limits.max_ndim, max_ndim)
  let merged : Limits = { max_header_size: h, max_tensors: t, max_ndim: d, }
  if merged.max_header_size < 0 {
    raise Refused("max_header_size must be non-negative")
  }
  if merged.max_tensors < 0 {
    raise Refused("max_tensors must be non-negative")
  }
  if merged.max_ndim < 0 {
    raise Refused("max_ndim must be non-negative")
  }
  merge.settle(clash, limits, merged, "Limits::resolve", loc~)
}

///|
/// Compute the element count of `shape` in `Int64`, refusing negative dimensions
/// and 64-bit multiplication overflow.
pub fn checked_numel(shape : ArrayView[Int32]) -> Int64 raise SftError {
  let mut acc : Int64 = 1L
  for dim in shape {
    if dim < 0 {
      raise Refused("negative dimension in shape")
    }
    let d = dim.to_int64()
    if d == 0L {
      acc = 0L
    } else if acc > 9223372036854775807L / d {
      raise Refused("tensor element count overflows Int64")
    } else {
      acc = acc * d
    }
  }
  acc
}

///|
fn checked_storage_bytes(
  shape : ArrayView[Int32],
  dtype : DType,
  max_ndim : Int32,
) -> Int64 raise SftError {
  if shape.length() > max_ndim {
    raise Exceeded("tensor rank \{shape.length()} exceeds limit \{max_ndim}")
  }
  let numel = checked_numel(shape)
  if numel == 0L {
    return 0L
  }
  let bits = dtype.bit_width().to_int64()
  let q = numel / 8L
  let r = numel % 8L
  let rem_bytes = (r * bits + 7L) / 8L
  if q > (9223372036854775807L - rem_bytes) / bits {
    raise Refused("tensor byte length overflows Int64")
  }
  q * bits + rem_bytes
}
