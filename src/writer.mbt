// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn pad5(n : Int32) -> String {
  let s = n.to_string()
  if s.length() >= 5 {
    return s
  }
  let buf = StringBuilder()
  for _i = 0; _i < 5 - s.length(); _i = _i + 1 {
    buf.write_char('0')
  }
  buf.write_string(s)
  buf.to_string()
}

///|
/// Split `tensors` into deterministic shards bounded by `max_shard_size` bytes
/// of payload data per shard, stream each shard to `sink(filename, chunk)`, and
/// return the matching `ShardIndex`.
pub fn write_sharded(
  tensors : Array[(String, TensorView)],
  metadata~ : Map[String, String] = Map([]),
  max_shard_size~ : Int64 = 5_368_709_120L,
  prefix~ : String = "model",
  align~ : Int32 = 8,
  sink~ : (String, BytesView) -> Unit raise SftError,
) -> ShardIndex raise SftError {
  if max_shard_size <= 0L {
    raise Refused("max_shard_size must be positive")
  }
  validate_shard_name(prefix)
  check_align(align)
  let sorted = tensors.copy()
  sorted.sort_by(fn(a, b) { a.0.compare(b.0) })
  let seen : Map[String, Bool] = Map([])
  let groups : Array[Array[(String, TensorView)]] = []
  let mut current : Array[(String, TensorView)] = []
  let mut current_bytes : Int64 = 0L
  let mut total_bytes : Int64 = 0L
  for item in sorted {
    let (name, tv) = item
    if name == "__metadata__" {
      raise Refused("tensor name cannot be __metadata__")
    }
    if seen.contains(name) {
      raise Refused("duplicate tensor name \{name}")
    }
    seen[name] = true
    let expected = checked_storage_bytes(tv.shape[:], tv.dtype, limits.max_ndim)
    if tv.data.length().to_int64() != expected {
      raise Refused("tensor \{name} data length does not match shape * dtype")
    }
    total_bytes = total_bytes + expected
    if !current.is_empty() && current_bytes + expected > max_shard_size {
      groups.push(current)
      current = []
      current_bytes = 0L
    }
    current.push(item)
    current_bytes = current_bytes + expected
  }
  if !current.is_empty() {
    groups.push(current)
  }
  let weight_map : Map[String, String] = Map([])
  let shard_count = groups.length()
  for i, group in groups {
    let fname = "\{prefix}-\{pad5(i + 1)}-of-\{pad5(shard_count)}.safetensors"
    for item in group {
      weight_map[item.0] = fname
    }
    write_stream(group, metadata~, align~, sink=chunk => sink(fname, chunk))
  }
  ShardIndex::new(weight_map, total_size=total_bytes)
}
