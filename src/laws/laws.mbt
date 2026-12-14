///|
/// Rounds a byte length up to an 8-byte boundary for Safetensors header padding.
pub fn pad8(
  n : Int32,
) -> Int32 where {
  proof_require: n >= 0 && n <= 2147483639,
  proof_ensure: r => r >= n && r < n + 8 && r % 8 == 0,
} {
  let rem = n % 8
  if rem == 0 {
    n
  } else {
    n + (8 - rem)
  }
}

///|
/// Verifies that `[start, end]` continues `prev_end` contiguously without overlap, gaps, or overflow.
pub fn span_contiguous(
  prev_end : Int32,
  start : Int32,
  end : Int32,
  total : Int32,
) -> Bool where {
  proof_require: prev_end >= 0 && total >= 0,
  proof_ensure: ok => !ok || (start == prev_end && start <= end && end <= total),
} {
  start == prev_end && start <= end && end <= total
}
