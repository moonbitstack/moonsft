// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
fn axis_byte_stride(
  shape : ArrayView[Int32],
  dtype : DType,
  from_axis : Int32,
) -> Int64 raise SftError {
  let mut elems : Int64 = 1L
  for i = from_axis; i < shape.length(); i = i + 1 {
    let d = shape[i].to_int64()
    if d == 0L {
      return 0L
    }
    if elems > 9223372036854775807L / d {
      raise Refused("slice stride overflows Int64")
    }
    elems = elems * d
  }
  let bits = dtype.bit_width().to_int64()
  let q = elems / 8L
  let r = elems % 8L
  if r * bits % 8L != 0L {
    raise Refused("sub-byte slice boundary is not byte-aligned")
  }
  let rem_bytes = r * bits / 8L
  if q > (9223372036854775807L - rem_bytes) / bits {
    raise Refused("slice stride overflows Int64")
  }
  q * bits + rem_bytes
}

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
  let stride = axis_byte_stride(self.shape[:], self.dtype, 1)
  let byte_start = (start.to_int64() * stride).to_int()
  let byte_end = (end.to_int64() * stride).to_int()
  let new_shape = self.shape.copy()
  new_shape[0] = end - start
  { dtype: self.dtype, shape: new_shape, data: self.data[byte_start:byte_end], }
}

///|
/// Slice `[start, end)` along `axis`. Zero-copy when `axis == 0` or all outer dims are 1.
pub fn TensorView::slice_axis(
  self : TensorView,
  axis~ : Int32,
  start~ : Int32,
  end~ : Int32,
) -> TensorView raise SftError {
  let ndim = self.shape.length()
  if axis < 0 || axis >= ndim {
    raise Refused("axis \{axis} out of bounds for rank \{ndim}")
  }
  let dim = self.shape[axis]
  if start < 0 || end < start || end > dim {
    raise Refused(
      "slice [\{start}, \{end}) out of bounds for axis \{axis} of length \{dim}",
    )
  }
  let new_shape = self.shape.copy()
  new_shape[axis] = end - start
  if end == start {
    return { dtype: self.dtype, shape: new_shape, data: b""[:], }
  }
  let row_bytes = axis_byte_stride(self.shape[:], self.dtype, axis + 1)
  let mut outer : Int64 = 1L
  for i = 0; i < axis; i = i + 1 {
    outer = outer * self.shape[i].to_int64()
  }
  if outer == 0L || row_bytes == 0L {
    return { dtype: self.dtype, shape: new_shape, data: b""[:], }
  }
  let axis_bytes = dim.to_int64() * row_bytes
  let skip_bytes = start.to_int64() * row_bytes
  let take_bytes = (end - start).to_int64() * row_bytes
  if outer == 1L {
    let s = skip_bytes.to_int()
    let e = (skip_bytes + take_bytes).to_int()
    return { dtype: self.dtype, shape: new_shape, data: self.data[s:e], }
  }
  let buf = Buffer()
  let take_i = take_bytes.to_int()
  for o = 0L; o < outer; o = o + 1L {
    let s = (o * axis_bytes + skip_bytes).to_int()
    buf.write_bytesview(self.data[s:s + take_i])
  }
  { dtype: self.dtype, shape: new_shape, data: buf.to_bytes()[:], }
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
/// Lazily parse only the 8-byte header length and JSON header from a 64-bit `@slice.ByteSource`,
/// supporting containers larger than 2 GiB without loading tensor payloads.
#callsite(autofill(loc))
pub fn read_header(
  src : &@slice.ByteSource,
  limits~ : Limits = limits,
  max_header_size? : Int32,
  max_tensors? : Int32,
  max_ndim? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[Limits] = Ignore,
  loc~ : SourceLoc,
) -> Header raise SftError {
  let lim = Limits::resolve(
    limits~,
    max_header_size?,
    max_tensors?,
    max_ndim?,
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
  let root = @moonjson.load(header_bytes[:], flavor=@moonjson.strict) catch {
    err => raise Refused("invalid header JSON: \{err.message()}")
  }
  let (metadata, spans) = parse_header_obj(root, lim)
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
/// Read the raw payload bytes of tensor `name` directly into pre-allocated `dst`.
pub fn Header::read_tensor_into(
  self : Header,
  src : &@slice.ByteSource,
  name : String,
  dst : @slice.MutByteSlice,
) -> Unit raise SftError {
  let tm = match self.tensors.get(name) {
    Some(m) => m
    None => raise Refused("unknown tensor \{name}")
  }
  let span = tm.end - tm.start
  if dst.length().to_int64() != span {
    raise Refused(
      "destination length \{dst.length()} does not match tensor \{name} size \{span}",
    )
  }
  @slice.read_exact_at(src, self.data_offset + tm.start, dst) catch {
    e => raise Refused("failed reading tensor \{name} into buffer: \{e}")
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
  let stride = axis_byte_stride(tm.shape[:], tm.dtype, 1)
  let abs_start = self.data_offset + tm.start + start.to_int64() * stride
  let byte_len = (end - start).to_int64() * stride
  if byte_len > 2147483647L {
    raise Exceeded("row slice exceeds single Bytes capacity")
  }
  @slice.read_bytes_at(src, abs_start, byte_len.to_int()) catch {
    e => raise Refused("failed reading rows of \{name}: \{e}")
  }
}

///|
/// Lazily read rows `[start, end)` along dimension 0 of tensor `name` directly into `dst`.
pub fn Header::read_rows_into(
  self : Header,
  src : &@slice.ByteSource,
  name : String,
  start~ : Int32,
  end~ : Int32,
  dst : @slice.MutByteSlice,
) -> Unit raise SftError {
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
  let stride = axis_byte_stride(tm.shape[:], tm.dtype, 1)
  let abs_start = self.data_offset + tm.start + start.to_int64() * stride
  let byte_len = (end - start).to_int64() * stride
  if dst.length().to_int64() != byte_len {
    raise Refused(
      "destination length \{dst.length()} does not match row slice size \{byte_len}",
    )
  }
  @slice.read_exact_at(src, abs_start, dst) catch {
    e => raise Refused("failed reading rows of \{name} into buffer: \{e}")
  }
}

///|
/// Lazily read an arbitrary multi-dimensional hyper-rectangle from tensor `name`.
///
/// Each pair `(start, end)` in `ranges` bounds the corresponding axis `[start, end)`.
pub fn Header::read_slice(
  self : Header,
  src : &@slice.ByteSource,
  name : String,
  ranges : ArrayView[(Int32, Int32)],
) -> Bytes raise SftError {
  let tm = match self.tensors.get(name) {
    Some(m) => m
    None => raise Refused("unknown tensor \{name}")
  }
  let ndim = tm.shape.length()
  if ranges.length() != ndim {
    raise Refused(
      "slice rank \{ranges.length()} does not match tensor rank \{ndim}",
    )
  }
  if ndim == 0 {
    return self.read_tensor(src, name)
  }
  let mut total_elems : Int64 = 1L
  for i = 0; i < ndim; i = i + 1 {
    let (s, e) = ranges[i]
    let d = tm.shape[i]
    if s < 0 || e < s || e > d {
      raise Refused(
        "slice [\{s}, \{e}) out of bounds for axis \{i} of length \{d}",
      )
    }
    total_elems = total_elems * (e - s).to_int64()
  }
  if total_elems == 0L {
    return b""
  }
  let elem_bytes = axis_byte_stride(tm.shape[:], tm.dtype, ndim)
  let strides : Array[Int64] = Array::make(ndim, elem_bytes)
  for i = ndim - 2; i >= 0; i = i - 1 {
    strides[i] = strides[i + 1] * tm.shape[i + 1].to_int64()
  }
  let mut contig = ndim
  while contig > 0 {
    let (s, e) = ranges[contig - 1]
    if s == 0 && e == tm.shape[contig - 1] {
      contig = contig - 1
    } else {
      break
    }
  }
  let block_axis = if contig > 0 { contig - 1 } else { 0 }
  let block_len = (ranges[block_axis].1 - ranges[block_axis].0).to_int64() *
    strides[block_axis]
  if block_len > 2147483647L {
    raise Exceeded("slice block exceeds single Bytes capacity")
  }
  let out = Buffer()
  let base = self.data_offset + tm.start
  fn emit(axis : Int32, off : Int64) -> Unit raise SftError {
    let (s, e) = ranges[axis]
    let stride = strides[axis]
    if axis == block_axis {
      let chunk = @slice.read_bytes_at(
        src,
        base + off + s.to_int64() * stride,
        block_len.to_int(),
      ) catch {
        err => raise Refused("failed reading slice of \{name}: \{err}")
      }
      out.write_bytesview(chunk[:])
    } else {
      for idx = s; idx < e; idx = idx + 1 {
        emit(axis + 1, off + idx.to_int64() * stride)
      }
    }
  }
  emit(0, 0L)
  out.to_bytes()
}
