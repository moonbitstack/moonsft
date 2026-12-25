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
}

///|
/// Default container limits matching upstream safetensors conventions:
/// 100 MB header ceiling and 65,536 tensors.
pub let limits : Limits = { max_header_size: 100_000_000, max_tensors: 65_536, }

///|
/// Build a `Limits` value, falling back to [`limits`] for omitted fields.
pub fn Limits::new(
  max_header_size~ : Int32 = limits.max_header_size,
  max_tensors~ : Int32 = limits.max_tensors,
) -> Limits {
  { max_header_size, max_tensors, }
}

///|
/// Merge preset, `limits`, and flat overrides via `@moonknob` three-tier
/// precedence (`Preset < Config < Flat`), settling conflicts with `clash`.
#callsite(autofill(loc))
pub fn Limits::resolve(
  limits~ : Limits = limits,
  max_header_size? : Int32,
  max_tensors? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[Limits] = Ignore,
  loc~ : SourceLoc,
) -> Limits raise SftError {
  let merge = @moonknob.Merge::new(wins)
  let h = merge.pick("max_header_size", limits.max_header_size, max_header_size)
  let t = merge.pick("max_tensors", limits.max_tensors, max_tensors)
  let merged : Limits = { max_header_size: h, max_tensors: t, }
  if merged.max_header_size < 0 {
    raise Refused("max_header_size must be non-negative")
  }
  if merged.max_tensors < 0 {
    raise Refused("max_tensors must be non-negative")
  }
  merge.settle(clash, limits, merged, "Limits::resolve", loc~)
}
