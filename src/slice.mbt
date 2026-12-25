// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Return a zero-copy sub-view spanning rows `[start, end)` along leading dimension 0.
pub fn TensorView::slice_rows(
  self : TensorView,
  start~ : Int32,
  end~ : Int32,
) -> TensorView raise SftError {
  if self.shape.is_empty() {
    raise Refused("cannot slice rows of a scalar tensor")
  }
  let rows = self.shape[0]
  if start < 0 || end < start || end > rows {
    raise Refused("row slice [\{start}, \{end}) out of bounds for \{rows} rows")
  }
  let mut stride = self.dtype.byte_size().to_int64()
  for i = 1; i < self.shape.length(); i = i + 1 {
    stride = stride * self.shape[i].to_int64()
  }
  let byte_start = (start.to_int64() * stride).to_int()
  let byte_end = (end.to_int64() * stride).to_int()
  let new_shape = self.shape.copy()
  new_shape[0] = end - start
  { dtype: self.dtype, shape: new_shape, data: self.data[byte_start:byte_end], }
}

///|
/// Tensor descriptor parsed lazily from a Safetensors header without reading payload bytes.
#derive(Eq, @debug.Debug)
pub(all) struct TensorMeta {
  /// Scalar element data type.
  dtype : DType
  /// Dimensions in row-major order.
  shape : Array[Int32]
  /// Byte offset relative to the start of the data section (64-bit).
  start : Int64
  /// Exclusive byte offset relative to the start of the data section (64-bit).
  end : Int64
}

///|
/// Parsed Safetensors header backed by a 64-bit `@slice.ByteSource` for lazy payload loading.
pub struct Header {
  /// Optional string entries from `__metadata__`.
  metadata : Map[String, String]
  /// Tensor metadata indexed by name.
  tensors : Map[String, TensorMeta]
  /// Tensor names in ascending byte-offset order.
  names : Array[String]
  /// Absolute byte offset where the payload data section begins.
  data_offset : Int64
  /// Total byte length of the container reported by the source.
  total_size : Int64
}

///|
fn checked_byte_len_i64(
  shape : Array[Int32],
  dtype : DType,
) -> Int64 raise SftError {
  let mut acc : Int64 = dtype.byte_size().to_int64()
  for dim in shape {
    if dim < 0 {
      raise Refused("negative dimension in shape")
    }
    let d = dim.to_int64()
    if d > 0L && acc > 9223372036854775807L / d {
      raise Refused("tensor byte length overflows Int64")
    }
    acc = acc * d
  }
  acc
}

///|
/// Lazily parse only the 8-byte header length and JSON header from a 64-bit `@slice.ByteSource`,
/// supporting containers larger than 2 GiB without loading tensor payloads.
#callsite(autofill(loc))
pub fn read_header(
  src : &@slice.ByteSource,
  limits~ : Limits = limits,
  max_header_size? : Int32,
  max_tensors? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[Limits] = Ignore,
  loc~ : SourceLoc,
) -> Header raise SftError {
  let lim = Limits::resolve(
    limits~,
    max_header_size?,
    max_tensors?,
    wins~,
    clash~,
    loc~,
  )
  let max_header_size = lim.max_header_size
  let total_size = src.length()
  if total_size < 8L {
    raise Refused("source shorter than 8-byte header length")
  }
  let len_bytes = @slice.read_bytes_at(src, 0L, 8) catch {
    e => raise Refused("failed reading header length: \{e}")
  }
  let raw_len = match @fixed.read_u64(len_bytes[:], at=0, order=@fixed.Little) {
    Some(n) => n
    None => raise Refused("failed to decode 8-byte header length")
  }
  if raw_len > max_header_size.to_uint64() {
    raise Exceeded("header size \{raw_len} exceeds limit \{max_header_size}")
  }
  let header_len = raw_len.to_int()
  if header_len == 0 {
    raise Refused("empty header")
  }
  if total_size - 8L < header_len.to_int64() {
    raise Refused("truncated header")
  }
  let header_bytes = @slice.read_bytes_at(src, 8L, header_len) catch {
    e => raise Refused("failed reading header bytes: \{e}")
  }
  let root = @moonjson.load(header_bytes[:], @moonjson.strict) catch {
    err => raise Refused("invalid header JSON: \{err.message()}")
  }
  let obj = match @moonjson.as_object(root) {
    Some(m) => m
    None => raise Refused("header root must be a JSON object")
  }
  let metadata : Map[String, String] = Map([])
  let spans : Array[(String, TensorMeta)] = []
  for key, val in obj {
    if key == "__metadata__" {
      let meta_obj = match @moonjson.as_object(val) {
        Some(m) => m
        None => raise Refused("__metadata__ must be an object")
      }
      for mk, mv in meta_obj {
        match @moonjson.as_string(mv) {
          Some(s) => metadata[mk] = s
          None => raise Refused("__metadata__ values must be strings")
        }
      }
      continue
    }
    let entry = match @moonjson.as_object(val) {
      Some(m) => m
      None => raise Refused("tensor entry \{key} must be an object")
    }
    let dtype_str = match @moonjson.get_string(val, "dtype") {
      Some(s) => s
      None => raise Refused("tensor \{key} missing string dtype")
    }
    let dtype = match DType::of(dtype_str) {
      Some(d) => d
      None => raise Refused("tensor \{key} has unsupported dtype \{dtype_str}")
    }
    let shape_arr = match entry.get("shape") {
      Some(s) =>
        match @moonjson.as_array(s) {
          Some(arr) => arr
          None => raise Refused("tensor \{key} shape must be an array")
        }
      None => raise Refused("tensor \{key} missing shape")
    }
    let shape : Array[Int32] = []
    for dim_val in shape_arr {
      match @moonjson.as_int64(dim_val) {
        Some(d) => {
          if d < 0L || d > 2147483647L {
            raise Refused("tensor \{key} shape dimension out of range")
          }
          shape.push(d.to_int())
        }
        None => raise Refused("tensor \{key} shape must contain integers")
      }
    }
    let offsets_arr = match entry.get("data_offsets") {
      Some(o) =>
        match @moonjson.as_array(o) {
          Some(arr) => arr
          None => raise Refused("tensor \{key} data_offsets must be an array")
        }
      None => raise Refused("tensor \{key} missing data_offsets")
    }
    if offsets_arr.length() != 2 {
      raise Refused("tensor \{key} data_offsets must have length 2")
    }
    let start = match @moonjson.as_int64(offsets_arr[0]) {
      Some(n) => n
      None => raise Refused("tensor \{key} start offset must be an integer")
    }
    let end = match @moonjson.as_int64(offsets_arr[1]) {
      Some(n) => n
      None => raise Refused("tensor \{key} end offset must be an integer")
    }
    if start < 0L || end < start {
      raise Refused("tensor \{key} has invalid offset interval")
    }
    let expected = checked_byte_len_i64(shape, dtype)
    if end - start != expected {
      raise Refused("tensor \{key} offset span does not match shape * dtype")
    }
    spans.push((key, { dtype, shape, start, end, }))
    if spans.length() > lim.max_tensors {
      raise Exceeded(
        "tensor count \{spans.length()} exceeds limit \{lim.max_tensors}",
      )
    }
  }
  spans.sort_by(fn(a, b) {
    if a.1.start != b.1.start {
      a.1.start.compare(b.1.start)
    } else {
      a.1.end.compare(b.1.end)
    }
  })
  let data_offset = 8L + header_len.to_int64()
  let data_len = total_size - data_offset
  let mut prev_end = 0L
  let tensors : Map[String, TensorMeta] = Map([])
  let names : Array[String] = []
  for item in spans {
    let (nm, tm) = item
    if tm.start != prev_end {
      raise Refused(
        "tensor \{nm} start \{tm.start} breaks contiguous layout at \{prev_end}",
      )
    }
    if tm.end > data_len {
      raise Refused("tensor \{nm} end \{tm.end} exceeds source length")
    }
    tensors[nm] = tm
    names.push(nm)
    prev_end = tm.end
  }
  if prev_end != data_len {
    raise Refused("unreferenced trailing bytes in source")
  }
  { metadata, tensors, names, data_offset, total_size, }
}

///|
/// Read the raw payload bytes of tensor `name` from `src`.
pub fn Header::read_tensor(
  self : Header,
  src : &@slice.ByteSource,
  name : String,
) -> Bytes raise SftError {
  let tm = match self.tensors.get(name) {
    Some(m) => m
    None => raise Refused("unknown tensor \{name}")
  }
  let span = tm.end - tm.start
  if span > 2147483647L {
    raise Exceeded("tensor \{name} exceeds single Bytes capacity")
  }
  @slice.read_bytes_at(src, self.data_offset + tm.start, span.to_int()) catch {
    e => raise Refused("failed reading tensor \{name}: \{e}")
  }
}

///|
/// Lazily read only the bytes covering rows `[start, end)` along dimension 0 of tensor `name`.
pub fn Header::read_rows(
  self : Header,
  src : &@slice.ByteSource,
  name : String,
  start~ : Int32,
  end~ : Int32,
) -> Bytes raise SftError {
  let tm = match self.tensors.get(name) {
    Some(m) => m
    None => raise Refused("unknown tensor \{name}")
  }
  if tm.shape.is_empty() {
    raise Refused("cannot slice rows of scalar tensor \{name}")
  }
  let rows = tm.shape[0]
  if start < 0 || end < start || end > rows {
    raise Refused("row slice [\{start}, \{end}) out of bounds for \{rows} rows")
  }
  let mut stride = tm.dtype.byte_size().to_int64()
  for i = 1; i < tm.shape.length(); i = i + 1 {
    stride = stride * tm.shape[i].to_int64()
  }
  let abs_start = self.data_offset + tm.start + start.to_int64() * stride
  let byte_len = (end - start).to_int64() * stride
  if byte_len > 2147483647L {
    raise Exceeded("row slice exceeds single Bytes capacity")
  }
  @slice.read_bytes_at(src, abs_start, byte_len.to_int()) catch {
    e => raise Refused("failed reading rows of \{name}: \{e}")
  }
}
