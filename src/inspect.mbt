// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Lightweight model topology and memory summary derived purely from headers.
pub(all) struct ModelSummary {
  /// Total number of tensors inspected.
  tensor_count : Int32
  /// Total number of shards inspected.
  shard_count : Int32
  /// Total scalar parameter count across all tensors.
  total_params : Int64
  /// Total tensor payload size in bytes.
  total_bytes : Int64
  /// Parameter count grouped by official dtype code.
  by_dtype : Map[String, Int64]
  /// Parameter count grouped by leading dot-delimited tensor prefix.
  by_prefix : Map[String, Int64]
}

///|
fn leading_prefix(name : String) -> String {
  let buf = StringBuilder()
  for ch in name {
    if ch == '.' {
      return buf.to_string()
    }
    buf.write_char(ch)
  }
  name
}

///|
fn add_count(map : Map[String, Int64], key : String, delta : Int64) -> Unit {
  let prev = match map.get(key) {
    Some(v) => v
    None => 0L
  }
  map[key] = prev + delta
}

///|
fn accumulate_header(
  header : Header,
  by_dtype : Map[String, Int64],
  by_prefix : Map[String, Int64],
) -> (Int32, Int64, Int64) raise SftError {
  let mut count = 0
  let mut params = 0L
  let mut bytes = 0L
  for name in header.names {
    match header.tensors.get(name) {
      Some(tm) => {
        let p = checked_numel(tm.shape[:])
        let b = tm.end - tm.start
        count += 1
        params += p
        bytes += b
        add_count(by_dtype, tm.dtype.code(), p)
        add_count(by_prefix, leading_prefix(name), p)
      }
      None => ()
    }
  }
  (count, params, bytes)
}

///|
/// Summarize parameter counts and byte sizes from a single parsed `Header`.
pub fn inspect_header(header : Header) -> ModelSummary raise SftError {
  let by_dtype : Map[String, Int64] = Map([])
  let by_prefix : Map[String, Int64] = Map([])
  let (tensor_count, total_params, total_bytes) = accumulate_header(
    header, by_dtype, by_prefix,
  )
  {
    tensor_count,
    shard_count: 1,
    total_params,
    total_bytes,
    by_dtype,
    by_prefix,
  }
}

///|
/// Summarize a multi-shard checkpoint by reading only shard headers via `opener`.
#callsite(autofill(loc))
pub fn inspect_shards(
  index : ShardIndex,
  opener : (String) -> &@slice.ByteSource raise SftError,
  limits~ : Limits = limits,
  max_header_size? : Int32,
  max_tensors? : Int32,
  max_ndim? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[Limits] = Ignore,
  loc~ : SourceLoc,
) -> ModelSummary raise SftError {
  let lim = Limits::resolve(
    limits~,
    max_header_size?,
    max_tensors?,
    max_ndim?,
    wins~,
    clash~,
    loc~,
  )
  let shard_list = index.shards()
  let by_dtype : Map[String, Int64] = Map([])
  let by_prefix : Map[String, Int64] = Map([])
  let mut tensor_count = 0
  let mut total_params = 0L
  let mut total_bytes = 0L
  for shard_name in shard_list {
    let src = opener(shard_name)
    let hdr = read_header(src, limits=lim)
    let (c, p, b) = accumulate_header(hdr, by_dtype, by_prefix)
    tensor_count += c
    total_params += p
    total_bytes += b
  }
  {
    tensor_count,
    shard_count: shard_list.length(),
    total_params,
    total_bytes,
    by_dtype,
    by_prefix,
  }
}
