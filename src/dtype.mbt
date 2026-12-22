///|
/// Official Safetensors scalar element data types.
///
/// Each variant maps to one official dtype code through `DType::code` and to
/// its element width in bytes through `DType::byte_size`.
#derive(Eq, @debug.Debug)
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
  /// IEEE 754 single-precision float (`F32`).
  F32
  /// IEEE 754 double-precision float (`F64`).
  F64
}

///|
/// Parse an official Safetensors dtype code such as `"F32"` or `"BF16"`.
///
/// Returns `None` for codes the format does not define.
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
    "F32" => Some(F32)
    "F64" => Some(F64)
    _ => None
  }
}

///|
/// Alias for `DType::of`: parse an official Safetensors dtype code such as `"F32"` or `"BF16"`.
///
/// Returns `None` for codes the format does not define.
///
/// ```mbt nocheck
/// let dtype_from = @moonsft.DType::from_code("F16")
/// assert_eq(dtype_from, Some(@moonsft.DType::F16))
/// assert_eq(@moonsft.DType::from_code("F128"), None)
/// ```
pub fn DType::from_code(code : StringView) -> DType? {
  DType::of(code)
}

///|
/// Official Safetensors dtype string code.
///
/// ```mbt nocheck
/// assert_eq(@moonsft.DType::F8E4M3.code(), "F8_E4M3")
/// assert_eq(@moonsft.DType::Bf16.code(), "BF16")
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
    F32 => "F32"
    F64 => "F64"
  }
}

///|
/// Element size in bytes, from 1 to 8.
///
/// ```mbt nocheck
/// assert_eq(@moonsft.DType::Bool.byte_size(), 1)
/// assert_eq(@moonsft.DType::F32.byte_size(), 4)
/// assert_eq(@moonsft.DType::F64.byte_size(), 8)
/// ```
pub fn DType::byte_size(self : DType) -> Int32 {
  match self {
    Bool | U8 | I8 | F8E4M3 | F8E5M2 => 1
    I16 | U16 | F16 | Bf16 => 2
    I32 | U32 | F32 => 4
    I64 | U64 | F64 => 8
  }
}
