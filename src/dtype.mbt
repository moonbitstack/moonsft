///|
/// Official Safetensors scalar element data types.
#derive(Eq, @debug.Debug)
pub(all) enum DType {
  Bool
  U8
  I8
  I16
  U16
  I32
  U32
  I64
  U64
  F16
  Bf16
  F8E4M3
  F8E5M2
  F32
  F64
}

///|
/// Parse an official Safetensors dtype code such as `"F32"` or `"BF16"`.
pub fn DType::from_code(code : StringView) -> DType? {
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
/// Official Safetensors dtype string code.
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
/// Element size in bytes (1..8).
pub fn DType::byte_size(self : DType) -> Int32 {
  match self {
    Bool | U8 | I8 | F8E4M3 | F8E5M2 => 1
    I16 | U16 | F16 | Bf16 => 2
    I32 | U32 | F32 => 4
    I64 | U64 | F64 => 8
  }
}
