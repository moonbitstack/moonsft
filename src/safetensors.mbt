///|
/// A zero-copy view of a single tensor stored inside a Safetensors container.
pub(all) struct TensorView {
  /// Scalar element type of the tensor.
  dtype : DType
  /// Dimensions in row-major order; an empty shape is a scalar.
  shape : Array[Int32]
  /// Slice of the original container buffer, with no bytes copied.
  data : BytesView
}

///|
/// A parsed Safetensors container holding optional string metadata and named tensors.
///
/// Tensor data is exposed as zero-copy `TensorView` slices into the buffer that
/// was passed to `SafeTensors::deserialize`.
pub struct SafeTensors {
  /// String entries from the optional `__metadata__` header object.
  metadata : Map[String, String]
  /// Tensors by name, in ascending byte-offset order.
  tensors : Map[String, TensorView]
  /// Tensor names in ascending byte-offset order.
  names : Array[String]
}

///|
priv struct ParsedSpan {
  name : String
  dtype : DType
  shape : Array[Int32]
  start : Int64
  end : Int64
}

///|
/// Return the number of tensors in this container.
pub fn SafeTensors::length(self : SafeTensors) -> Int32 {
  self.names.length()
}

///|
/// Look up a tensor by name, returning `None` when it is absent.
///
/// ```mbt nocheck
/// let raw_lookup = @moonsft.serialize(
///   [("w", { dtype: @moonsft.DType::U8, shape: [2], data: b"\x01\x02"[:] })],
/// ) catch {
///   _ => abort("serialize failed")
/// }
/// let parsed_lookup = @moonsft.SafeTensors::deserialize(raw_lookup[:]) catch {
///   _ => abort("deserialize failed")
/// }
/// let found_view = parsed_lookup.get("w").unwrap()
/// assert_eq(found_view.shape, [2])
/// assert_eq(found_view.data.length(), 2)
/// assert_eq(parsed_lookup.get("missing") is None, true)
/// ```
pub fn SafeTensors::get(self : SafeTensors, name : String) -> TensorView? {
  self.tensors.get(name)
}

///|
/// Index lookup returning the tensor view for `name`, or `None` when absent.
#alias("_[_]")
pub fn SafeTensors::at(self : SafeTensors, name : String) -> TensorView? {
  self.tensors.get(name)
}

///|
/// Return `true` when this container stores a tensor named `name`.
pub fn SafeTensors::contains(self : SafeTensors, name : String) -> Bool {
  self.tensors.contains(name)
}

///|
/// Iterate `(name, view)` pairs in ascending byte-offset order.
pub fn SafeTensors::iter2(self : SafeTensors) -> Iter2[String, TensorView] {
  let mut idx = 0
  Iter2(
    Iter(
      fn() {
        if idx < self.names.length() {
          let nm = self.names[idx]
          idx += 1
          match self.tensors.get(nm) {
            Some(v) => Some((nm, v))
            None => None
          }
        } else {
          None
        }
      },
      size_hint=self.names.length(),
    ),
  )
}

///|
fn checked_numel(shape : Array[Int32]) -> Int64 raise SftError {
  let mut acc : Int64 = 1L
  for dim in shape {
    if dim < 0 {
      raise Refused("negative dimension in shape")
    }
    let d = dim.to_int64()
    if d > 0L && acc > 2147483647L / d {
      raise Refused("tensor element count overflows Int32 range")
    }
    acc = acc * d
  }
  acc
}

///|
fn checked_byte_len(
  shape : Array[Int32],
  dtype : DType,
) -> Int64 raise SftError {
  let numel = checked_numel(shape)
  let elem_size = dtype.byte_size().to_int64()
  if numel > 2147483647L / elem_size {
    raise Refused("tensor byte length overflows Int32 range")
  }
  numel * elem_size
}

///|
/// Deserialize a Safetensors buffer into zero-copy `TensorView` slices.
///
/// The 8-byte little-endian header length, the strict JSON header, every dtype
/// code and shape, and every `data_offsets` span are checked. Header ranges
/// must be contiguous from zero to the end of the payload, with no overlap,
/// gaps, truncation, or unreferenced trailing bytes. A header larger than
/// `max_header_size` raises `Exceeded`; every other format violation raises
/// `Refused`.
///
/// ```mbt nocheck
/// let raw_read = @moonsft.serialize(
///   [("w", { dtype: @moonsft.DType::F32, shape: [1], data: b"\x00\x00\x80\x3f"[:] })],
///   metadata={ "format": "pt" },
/// ) catch {
///   _ => abort("serialize failed")
/// }
/// let parsed_read = @moonsft.SafeTensors::deserialize(raw_read[:]) catch {
///   _ => abort("deserialize failed")
/// }
/// assert_eq(parsed_read.length(), 1)
/// assert_eq(parsed_read.metadata.get("format"), Some("pt"))
/// ```
#callsite(autofill(loc))
pub fn SafeTensors::deserialize(
  bytes : BytesView,
  limits~ : Limits = limits,
  max_header_size? : Int32,
  max_tensors? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[Limits] = Ignore,
  loc~ : SourceLoc,
) -> SafeTensors raise SftError {
  let lim = Limits::resolve(
    limits~,
    max_header_size?,
    max_tensors?,
    wins~,
    clash~,
    loc~,
  )
  let max_header_size = lim.max_header_size
  if bytes.length() < 8 {
    raise Refused("buffer shorter than 8-byte header length")
  }
  let raw_len = match @fixed.read_u64(bytes, at=0, order=@fixed.Little) {
    Some(n) => n
    None => raise Refused("failed to read 8-byte header length")
  }
  if raw_len > max_header_size.to_uint64() {
    raise Exceeded("header size \{raw_len} exceeds limit \{max_header_size}")
  }
  let header_len = raw_len.to_int()
  if header_len == 0 {
    raise Refused("empty header")
  }
  if bytes.length() - 8 < header_len {
    raise Refused("truncated header")
  }
  let header_bytes = bytes[8:8 + header_len]
  let root = @moonjson.load(header_bytes, @moonjson.strict) catch {
    err => raise Refused("invalid header JSON: \{err.message()}")
  }
  let obj = match @moonjson.as_object(root) {
    Some(m) => m
    None => raise Refused("header root must be a JSON object")
  }
  let metadata : Map[String, String] = Map([])
  let spans : Array[ParsedSpan] = []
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
    let dtype = match DType::from_code(dtype_str) {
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
    let expected = checked_byte_len(shape, dtype)
    if end - start != expected {
      raise Refused("tensor \{key} offset span does not match shape * dtype")
    }
    spans.push({ name: key, dtype, shape, start, end, })
    if spans.length() > lim.max_tensors {
      raise Exceeded(
        "tensor count \{spans.length()} exceeds limit \{lim.max_tensors}",
      )
    }
  }
  spans.sort_by(fn(a, b) {
    if a.start != b.start {
      a.start.compare(b.start)
    } else {
      a.end.compare(b.end)
    }
  })
  let data_section = bytes[8 + header_len:]
  let data_len = data_section.length().to_int64()
  let mut prev_end : Int64 = 0L
  let tensors : Map[String, TensorView] = Map([])
  let names : Array[String] = []
  for span in spans {
    if span.start != prev_end {
      raise Refused(
        "tensor \{span.name} start \{span.start} breaks contiguous layout at \{prev_end}",
      )
    }
    if span.end > data_len {
      raise Refused("tensor \{span.name} end \{span.end} exceeds data buffer")
    }
    let view = data_section[span.start.to_int():span.end.to_int()]
    tensors[span.name] = { dtype: span.dtype, shape: span.shape, data: view, }
    names.push(span.name)
    prev_end = span.end
  }
  if prev_end != data_len {
    raise Refused("unreferenced trailing bytes in data buffer")
  }
  { metadata, tensors, names, }
}

///|
/// Serialize named tensors and optional string metadata into deterministic
/// 8-byte aligned Safetensors bytes.
///
/// Tensor entries are written in deterministic sorted name order, the JSON header is
/// padded with spaces to a multiple of 8 bytes, and payloads are laid out back
/// to back. Tensor data length must match shape times element width, duplicate
/// names are refused, and `__metadata__` is reserved for metadata.
///
/// ```mbt nocheck
/// let raw_write = @moonsft.serialize(
///   [
///     ("a", { dtype: @moonsft.DType::U8, shape: [1], data: b"\x01"[:] }),
///     ("b", { dtype: @moonsft.DType::I8, shape: [2], data: b"\x02\x03"[:] }),
///   ],
/// ) catch {
///   _ => abort("serialize failed")
/// }
/// let parsed_write = @moonsft.SafeTensors::deserialize(raw_write[:]) catch {
///   _ => abort("deserialize failed")
/// }
/// assert_eq(parsed_write.names, ["a", "b"])
/// assert_eq(parsed_write.get("b").unwrap().data.length(), 2)
/// ```
pub fn serialize(
  tensors : Array[(String, TensorView)],
  metadata~ : Map[String, String] = Map([]),
) -> Bytes raise SftError {
  let header_map : Map[String, Json] = Map([])
  if !metadata.is_empty() {
    let meta_json : Map[String, Json] = Map([])
    for k, v in metadata {
      meta_json[k] = Json::string(v)
    }
    header_map["__metadata__"] = Json::object(meta_json)
  }
  let sorted = tensors.copy()
  sorted.sort_by(fn(a, b) { a.0.compare(b.0) })
  let mut offset : Int64 = 0L
  for item in sorted {
    let (name, tv) = item
    if name == "__metadata__" {
      raise Refused("tensor name cannot be __metadata__")
    }
    if header_map.contains(name) {
      raise Refused("duplicate tensor name \{name}")
    }
    let expected = checked_byte_len(tv.shape, tv.dtype)
    if tv.data.length().to_int64() != expected {
      raise Refused("tensor \{name} data length does not match shape * dtype")
    }
    let end = offset + expected
    let shape_json : Array[Json] = tv.shape.map(d => Json::number(d.to_double()))
    let entry : Map[String, Json] = {
      "dtype": Json::string(tv.dtype.code()),
      "shape": Json::array(shape_json),
      "data_offsets": Json::array([
        Json::number(offset.to_double()),
        Json::number(end.to_double()),
      ]),
    }
    header_map[name] = Json::object(entry)
    offset = end
  }
  let raw_header = @moonjson.dumps(Json::object(header_map), sort=true)
  let raw_bytes = @utf8.encode(raw_header)
  let rem = raw_bytes.length() % 8
  let pad = if rem == 0 { 0 } else { 8 - rem }
  let padded_len = (raw_bytes.length() + pad).to_uint64()
  let buf = Buffer()
  @fixed.write_u64(buf, padded_len, order=@fixed.Little)
  buf.write_bytesview(raw_bytes[:])
  for _i = 0; _i < pad; _i = _i + 1 {
    buf.write_byte(b' ')
  }
  for item in sorted {
    buf.write_bytesview(item.1.data)
  }
  buf.to_bytes()
}

///|
/// Stream named tensors and optional metadata into `sink` without allocating a contiguous
/// full-container buffer, emitting byte-identical output to `serialize`.
pub fn write_stream(
  tensors : Array[(String, TensorView)],
  metadata~ : Map[String, String] = Map([]),
  sink~ : (BytesView) -> Unit raise SftError,
) -> Unit raise SftError {
  let header_map : Map[String, Json] = Map([])
  if !metadata.is_empty() {
    let meta_json : Map[String, Json] = Map([])
    for k, v in metadata {
      meta_json[k] = Json::string(v)
    }
    header_map["__metadata__"] = Json::object(meta_json)
  }
  let sorted = tensors.copy()
  sorted.sort_by(fn(a, b) { a.0.compare(b.0) })
  let mut offset : Int64 = 0L
  for item in sorted {
    let (name, tv) = item
    if name == "__metadata__" {
      raise Refused("tensor name cannot be __metadata__")
    }
    if header_map.contains(name) {
      raise Refused("duplicate tensor name \{name}")
    }
    let expected = checked_byte_len(tv.shape, tv.dtype)
    if tv.data.length().to_int64() != expected {
      raise Refused("tensor \{name} data length does not match shape * dtype")
    }
    let end = offset + expected
    let shape_json : Array[Json] = tv.shape.map(d => Json::number(d.to_double()))
    header_map[name] = Json::object({
      "dtype": Json::string(tv.dtype.code()),
      "shape": Json::array(shape_json),
      "data_offsets": Json::array([
        Json::number(offset.to_double()),
        Json::number(end.to_double()),
      ]),
    })
    offset = end
  }
  let raw_header = @moonjson.dumps(Json::object(header_map), sort=true)
  let raw_bytes = @utf8.encode(raw_header)
  let rem = raw_bytes.length() % 8
  let pad = if rem == 0 { 0 } else { 8 - rem }
  let padded_len = (raw_bytes.length() + pad).to_uint64()
  let hbuf = Buffer()
  @fixed.write_u64(hbuf, padded_len, order=@fixed.Little)
  hbuf.write_bytesview(raw_bytes[:])
  for _i = 0; _i < pad; _i = _i + 1 {
    hbuf.write_byte(b' ')
  }
  sink(hbuf.to_bytes()[:])
  for item in sorted {
    sink(item.1.data)
  }
}
