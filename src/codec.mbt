///|
fn parse_header_obj(
  root : Json,
  lim : Limits,
) -> (Map[String, String], Array[(String, TensorMeta)]) raise SftError {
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
    let expected = checked_storage_bytes(shape[:], dtype, lim.max_ndim)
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
  (metadata, spans)
}

///|
fn check_align(align : Int32) -> Unit raise SftError {
  if align <= 0 || (align & (align - 1)) != 0 {
    raise Refused("align must be a positive power of two, got \{align}")
  }
}

///|
fn build_framed_header(
  tensors : Array[(String, TensorView)],
  metadata : Map[String, String],
  align : Int32,
) -> (Array[(String, TensorView)], Bytes) raise SftError {
  check_align(align)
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
    let expected = checked_storage_bytes(tv.shape[:], tv.dtype, limits.max_ndim)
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
  let rem = (8 + raw_bytes.length()) % align
  let pad = if rem == 0 { 0 } else { align - rem }
  let padded_len = (raw_bytes.length() + pad).to_uint64()
  let hbuf = Buffer()
  @fixed.write_u64(hbuf, padded_len, order=@fixed.Little)
  hbuf.write_bytesview(raw_bytes[:])
  for _i = 0; _i < pad; _i = _i + 1 {
    hbuf.write_byte(b' ')
  }
  (sorted, hbuf.to_bytes())
}

///|
/// Deserialize a Safetensors buffer into zero-copy `TensorView` slices.
///
/// The 8-byte little-endian header length, strict JSON header, dtype codes,
/// shapes, rank limits, and `data_offsets` spans are verified. Spans must be
/// contiguous from zero to the end of the payload, with no overlap, gaps,
/// truncation, or unreferenced trailing bytes.
#callsite(autofill(loc))
pub fn SafeTensors::deserialize(
  bytes : BytesView,
  limits~ : Limits = limits,
  max_header_size? : Int32,
  max_tensors? : Int32,
  max_ndim? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[Limits] = Ignore,
  loc~ : SourceLoc,
) -> SafeTensors raise SftError {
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
  let root = @moonjson.load(header_bytes, flavor=@moonjson.strict) catch {
    err => raise Refused("invalid header JSON: \{err.message()}")
  }
  let (metadata, spans) = parse_header_obj(root, lim)
  let data_section = bytes[8 + header_len:]
  let data_len = data_section.length().to_int64()
  let mut prev_end : Int64 = 0L
  let tensors : Map[String, TensorView] = Map([])
  let names : Array[String] = []
  for item in spans {
    let (nm, tm) = item
    if tm.start != prev_end {
      raise Refused(
        "tensor \{nm} start \{tm.start} breaks contiguous layout at \{prev_end}",
      )
    }
    if tm.end > data_len {
      raise Refused("tensor \{nm} end \{tm.end} exceeds data buffer")
    }
    let view = data_section[tm.start.to_int():tm.end.to_int()]
    tensors[nm] = { dtype: tm.dtype, shape: tm.shape, data: view, }
    names.push(nm)
    prev_end = tm.end
  }
  if prev_end != data_len {
    raise Refused("unreferenced trailing bytes in data buffer")
  }
  { metadata, tensors, names, }
}

///|
/// Serialize named tensors and optional string metadata into deterministic
/// Safetensors bytes with the data section aligned to `align` bytes (default 8).
pub fn serialize(
  tensors : Array[(String, TensorView)],
  metadata~ : Map[String, String] = Map([]),
  align~ : Int32 = 8,
) -> Bytes raise SftError {
  let (sorted, hbytes) = build_framed_header(tensors, metadata, align)
  let buf = Buffer()
  buf.write_bytesview(hbytes[:])
  for item in sorted {
    buf.write_bytesview(item.1.data)
  }
  buf.to_bytes()
}

///|
/// Stream named tensors and optional metadata into `sink` without allocating a
/// contiguous full-container buffer, emitting byte-identical output to `serialize`.
pub fn write_stream(
  tensors : Array[(String, TensorView)],
  metadata~ : Map[String, String] = Map([]),
  align~ : Int32 = 8,
  sink~ : (BytesView) -> Unit raise SftError,
) -> Unit raise SftError {
  let (sorted, hbytes) = build_framed_header(tensors, metadata, align)
  sink(hbytes[:])
  for item in sorted {
    sink(item.1.data)
  }
}
