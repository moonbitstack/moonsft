///|
/// Rounds a byte length up to an 8-byte boundary for Safetensors header padding.
///
/// Requires `0 <= n <= 2147483639`; ensures the result is in `[n, n + 8)` and
/// divisible by 8, matching the space padding written by `serialize`.
///
/// ```mbt nocheck
/// assert_eq(@laws.pad8(0), 0)
/// assert_eq(@laws.pad8(1), 8)
/// assert_eq(@laws.pad8(13), 16)
/// ```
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
/// Verifies that `[start, stop]` continues `prev_end` contiguously without
/// overlap, gaps, or overflow.
///
/// Requires `prev_end >= 0` and `total >= 0`; ensures a true result implies
/// `start == prev_end`, `start <= stop`, and `stop <= total`.
///
/// ```mbt nocheck
/// assert_eq(@laws.span_contiguous(0, 0, 4, 8), true)
/// assert_eq(@laws.span_contiguous(0, 1, 4, 8), false)
/// ```
pub fn span_contiguous(
  prev_end : Int32,
  start : Int32,
  stop : Int32,
  total : Int32,
) -> Bool where {
  proof_require: prev_end >= 0 && total >= 0,
  proof_ensure: ok => {
    !ok || (start == prev_end && start <= stop && stop <= total)
  },
} {
  start == prev_end && start <= stop && stop <= total
}
