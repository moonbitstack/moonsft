///|
/// Rounds a 64-bit byte length up to an 8-byte boundary for Safetensors header padding.
///
/// Requires `0 <= n <= 9223372036854775799`; ensures the result is in `[n, n + 8)` and
/// divisible by 8, matching the space padding written by `serialize`.
pub fn pad8(
  n : Int64,
) -> Int64 where {
  proof_require: n >= 0L && n <= 9223372036854775799L,
  proof_ensure: r => r >= n && r < n + 8L && r % 8L == 0L,
} {
  let rem = n % 8L
  if rem == 0L {
    n
  } else {
    n + (8L - rem)
  }
}

///|
/// Proves that 8-byte alignment padding is idempotent on the 64-bit domain.
pub fn pad8_idempotent(
  n : Int64,
) -> Bool where {
  proof_require: n >= 0L && n <= 9223372036854775792L,
  proof_ensure: ok => ok,
} {
  pad8(pad8(n)) == pad8(n)
}

///|
/// Verifies that `[start, stop]` continues `prev_end` contiguously without
/// overlap, gaps, or overflow in 64-bit offset space.
pub fn span_contiguous(
  prev_end : Int64,
  start : Int64,
  stop : Int64,
  total : Int64,
) -> Bool where {
  proof_require: prev_end >= 0L && total >= 0L,
  proof_ensure: ok => {
    !ok || (start == prev_end && start <= stop && stop <= total)
  },
} {
  start == prev_end && start <= stop && stop <= total
}

///|
/// Verifies that two consecutive spans `[a_start, a_stop)` and `[b_start, b_stop)`
/// are contiguous, strictly within `[0, total]`, and disjoint (no overlap).
pub fn span_disjoint(
  a_start : Int64,
  a_stop : Int64,
  b_start : Int64,
  b_stop : Int64,
  total : Int64,
) -> Bool where {
  proof_require: a_start >= 0L && total >= 0L,
  proof_ensure: ok => {
    !ok ||
    (
      a_start <= a_stop &&
      a_stop == b_start &&
      b_start <= b_stop &&
      b_stop <= total &&
      !(a_start < b_stop && b_start < a_stop)
    )
  },
} {
  a_start <= a_stop && a_stop == b_start && b_start <= b_stop && b_stop <= total
}

///|
/// Proves that packed bit-width storage size `ceil(n * bits / 8)` is monotone
/// and non-negative across all Safetensors and OCP Microscaling bit widths.
pub fn storage_bytes_monotone(
  a : Int64,
  b : Int64,
  bits : Int64,
) -> Bool where {
  proof_require: a >= 0L &&
  b >= a &&
  b <= 1000000000000L &&
  (
    bits == 4L ||
    bits == 6L ||
    bits == 8L ||
    bits == 16L ||
    bits == 32L ||
    bits == 64L
  ),
  proof_ensure: ok => ok,
} {
  let sa = (a * bits + 7L) / 8L
  let sb = (b * bits + 7L) / 8L
  sa >= 0L && sa <= sb
}

///|
/// Verifies 64-bit cumulative `total_size` conservation across shard emission
/// without arithmetic overflow or underflow.
pub fn shard_total_conserved(
  prev_total : Int64,
  shard_bytes : Int64,
  next_total : Int64,
) -> Bool where {
  proof_require: prev_total >= 0L &&
  shard_bytes >= 0L &&
  prev_total <= 4611686018427387903L &&
  shard_bytes <= 4611686018427387903L,
  proof_ensure: ok => {
    !ok ||
    (
      next_total >= prev_total &&
      next_total >= shard_bytes &&
      next_total - prev_total == shard_bytes
    )
  },
} {
  next_total == prev_total + shard_bytes
}
