///|
/// Official Safetensors and OCP Microscaling scalar element data types.
///
/// Each variant maps to one official dtype code through `DType::code`, its
/// element bit width through `DType::bit_width`, and its ceiling byte width
/// through `DType::byte_size`.
#derive(Eq, Compare, Hash, ToJson, FromJson, @debug.Debug)
pub(all) enum DType {
  /// Boolean value stored as one byte (`BOOL`).
  Bool
  /// Unsigned 8-bit integer (`U8`).
  U8
  /// Signed 8-bit integer (`I8`).
  I8
  /// Signed 16-bit integer (`I16`).
  I16
  /// Unsigned 16-bit integer (`U16`).
  U16
  /// Signed 32-bit integer (`I32`).
  I32
  /// Unsigned 32-bit integer (`U32`).
  U32
  /// Signed 64-bit integer (`I64`).
  I64
  /// Unsigned 64-bit integer (`U64`).
  U64
  /// IEEE 754 half-precision float (`F16`).
  F16
  /// Brain floating-point 16-bit value (`BF16`).
  Bf16
  /// 8-bit floating point with 4 exponent and 3 mantissa bits (`F8_E4M3`).
  F8E4M3
  /// 8-bit floating point with 5 exponent and 2 mantissa bits (`F8_E5M2`).
  F8E5M2
  /// 6-bit floating point with 2 exponent and 3 mantissa bits (`F6_E2M3`).
  F6E2M3
  /// 6-bit floating point with 3 exponent and 2 mantissa bits (`F6_E3M2`).
  F6E3M2
  /// 4-bit floating point E2M1 (`F4`).
  F4
  /// 8-bit unsigned block scale exponent (`F8_E8M0`).
  E8M0
  /// IEEE 754 single-precision float (`F32`).
  F32
  /// IEEE 754 double-precision float (`F64`).
  F64
  /// 64-bit complex number (`C64`).
  C64
}

///|
/// Parse an official Safetensors dtype code such as `"F32"`, `"BF16"`, or `"F4"`.
///
/// Returns `None` for codes the format does not define.
///
/// ```mbt nocheck
/// assert_eq(@moonsft.DType::of("F16"), Some(@moonsft.DType::F16))
/// assert_eq(@moonsft.DType::of("F4"), Some(@moonsft.DType::F4))
/// assert_eq(@moonsft.DType::of("F128"), None)
/// ```
pub fn DType::of(code : StringView) -> DType? {
  match code {
    "BOOL" => Some(Bool)
    "U8" => Some(U8)
    "I8" => Some(I8)
    "I16" => Some(I16)
    "U16" => Some(U16)
    "I32" => Some(I32)
    "U32" => Some(U32)
    "I64" => Some(I64)
    "U64" => Some(U64)
    "F16" => Some(F16)
    "BF16" => Some(Bf16)
    "F8_E4M3" => Some(F8E4M3)
    "F8_E5M2" => Some(F8E5M2)
    "F6_E2M3" => Some(F6E2M3)
    "F6_E3M2" => Some(F6E3M2)
    "F4" => Some(F4)
    "F8_E8M0" => Some(E8M0)
    "F32" => Some(F32)
    "F64" => Some(F64)
    "C64" => Some(C64)
    _ => None
  }
}

///|
/// Official Safetensors dtype string code.
///
/// ```mbt nocheck
/// assert_eq(@moonsft.DType::F8E4M3.code(), "F8_E4M3")
/// assert_eq(@moonsft.DType::F6E2M3.code(), "F6_E2M3")
/// assert_eq(@moonsft.DType::E8M0.code(), "F8_E8M0")
/// ```
pub fn DType::code(self : DType) -> String {
  match self {
    Bool => "BOOL"
    U8 => "U8"
    I8 => "I8"
    I16 => "I16"
    U16 => "U16"
    I32 => "I32"
    U32 => "U32"
    I64 => "I64"
    U64 => "U64"
    F16 => "F16"
    Bf16 => "BF16"
    F8E4M3 => "F8_E4M3"
    F8E5M2 => "F8_E5M2"
    F6E2M3 => "F6_E2M3"
    F6E3M2 => "F6_E3M2"
    F4 => "F4"
    E8M0 => "F8_E8M0"
    F32 => "F32"
    F64 => "F64"
    C64 => "C64"
  }
}

///|
/// Element bit width: 4, 6, 8, 16, 32, or 64 bits.
pub fn DType::bit_width(self : DType) -> Int32 {
  match self {
    F4 => 4
    F6E2M3 | F6E3M2 => 6
    Bool | U8 | I8 | F8E4M3 | F8E5M2 | E8M0 => 8
    I16 | U16 | F16 | Bf16 => 16
    I32 | U32 | F32 => 32
    I64 | U64 | F64 | C64 => 64
  }
}

///|
/// Nominal element size in bytes, rounded up for sub-byte formats (1 to 8).
///
/// For packed sub-byte tensors (`F4`, `F6_E2M3`, `F6_E3M2`), use
/// `DType::storage_bytes` to compute the exact packed byte count.
pub fn DType::byte_size(self : DType) -> Int32 {
  (self.bit_width() + 7) / 8
}

///|
/// Exact packed storage byte count for `numel` elements: `ceil(numel * bit_width / 8)`.
///
/// Returns `0` for non-positive element counts.
pub fn DType::storage_bytes(self : DType, numel : Int64) -> Int64 {
  if numel <= 0L {
    return 0L
  }
  let bits = self.bit_width().to_int64()
  let q = numel / 8L
  let r = numel % 8L
  q * bits + (r * bits + 7L) / 8L
}
