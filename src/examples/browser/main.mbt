// Transport helpers and JSON adapters for the browser demo. Every format
// decision (parsing, validation, serialization, shard lookup) is delegated to
// the published `moonsft` package; this file only moves bytes in and out.

///|
fn hex_nibble(code : Int32) -> Int32 {
  if code >= 48 && code <= 57 {
    code - 48
  } else if code >= 97 && code <= 102 {
    code - 87
  } else if code >= 65 && code <= 70 {
    code - 55
  } else {
    -1
  }
}

///|
fn hex_decode(text : String) -> Bytes? {
  let n = text.length()
  if n % 2 != 0 {
    return None
  }
  let out = Buffer()
  let mut i = 0
  while i < n {
    let hi = hex_nibble(text.at(i).to_int())
    let lo = hex_nibble(text.at(i + 1).to_int())
    if hi < 0 || lo < 0 {
      return None
    }
    out.write_byte(((hi << 4) | lo).to_byte())
    i += 2
  }
  Some(out.to_bytes())
}

///|
fn hex_encode(bytes : BytesView) -> String {
  let digits = "0123456789abcdef"
  let out = StringBuilder()
  for i = 0; i < bytes.length(); i = i + 1 {
    let v = bytes[i].to_int()
    out.write_char(digits.at((v >> 4) & 15).unsafe_to_char())
    out.write_char(digits.at(v & 15).unsafe_to_char())
  }
  out.to_string()
}

///|
fn error_kind(err : @moonsft.SftError) -> String {
  match err {
    @moonsft.SftError::Refused(_) => "Refused"
    @moonsft.SftError::Exceeded(_) => "Exceeded"
  }
}

///|
fn error_message(err : @moonsft.SftError) -> String {
  match err {
    @moonsft.SftError::Refused(msg) => msg
    @moonsft.SftError::Exceeded(msg) => msg
  }
}

///|
fn json_error(err : @moonsft.SftError) -> Json {
  Json::object({
    "ok": Json::boolean(false),
    "error_kind": Json::string(error_kind(err)),
    "error": Json::string(error_message(err)),
  })
}

///|
fn json_string_array(values : Array[String]) -> Json {
  let arr : Array[Json] = []
  for value in values {
    arr.push(Json::string(value))
  }
  Json::array(arr)
}

///|
fn json_int_array(values : Array[Int32]) -> Json {
  let arr : Array[Json] = []
  for value in values {
    arr.push(Json::number(value.to_double()))
  }
  Json::array(arr)
}

///|
fn json_opt_string(value : String?) -> Json {
  match value {
    Some(text) => Json::string(text)
    None => Json::null()
  }
}

///|
fn json_string_map(values : Map[String, String]) -> Json {
  let map : Map[String, Json] = Map([])
  for key, value in values {
    map[key] = Json::string(value)
  }
  Json::object(map)
}

///|
fn read_header_len(bytes : BytesView) -> Int32? {
  if bytes.length() < 8 {
    return None
  }
  match @fixed.read_u64(bytes, at=0, order=@fixed.Little) {
    Some(value) => Some(value.to_int())
    None => None
  }
}

///|
fn sample_bytes(len : Int32, seed : Int32) -> Bytes {
  Bytes::makei(len, fn(i) { ((i * 37 + seed) & 0xFF).to_byte() })
}

///|
fn sample_container(kind : String) -> Bytes raise @moonsft.SftError {
  let items : Array[(String, @moonsft.TensorView)] = []
  let metadata : Map[String, String] = Map([])
  if kind == "model" {
    metadata["format"] = "pt"
    metadata["architecture"] = "llama"
    metadata["producer"] = "moonsft"
    items.push(
      (
        "model.embed_tokens.weight",
        {
          dtype: @moonsft.DType::F32,
          shape: [2, 3],
          data: sample_bytes(24, 3)[:],
        },
      ),
    )
    items.push(
      (
        "model.layers.0.mlp.up_proj.weight",
        {
          dtype: @moonsft.DType::F16,
          shape: [4, 2],
          data: sample_bytes(16, 17)[:],
        },
      ),
    )
    items.push(
      (
        "model.norm.weight",
        {
          dtype: @moonsft.DType::Bf16,
          shape: [4],
          data: sample_bytes(8, 41)[:],
        },
      ),
    )
    items.push(
      (
        "lm_head.weight",
        {
          dtype: @moonsft.DType::I8,
          shape: [2, 2],
          data: sample_bytes(4, 7)[:],
        },
      ),
    )
  } else {
    metadata["format"] = "pt"
    items.push(
      (
        "weight",
        {
          dtype: @moonsft.DType::F32,
          shape: [2],
          data: b"\x00\x00\x80\x3f\x00\x00\x00\x40"[:],
        },
      ),
    )
  }
  @moonsft.serialize(items, metadata~)
}

///|
/// Return the dtype table read from `DType::code` and `DType::byte_size`.
#export_name("sft_dtypes")
pub fn sft_dtypes(_unused : String) -> String {
  let all : Array[@moonsft.DType] = [
    @moonsft.DType::Bool,
    @moonsft.DType::U8,
    @moonsft.DType::I8,
    @moonsft.DType::I16,
    @moonsft.DType::U16,
    @moonsft.DType::I32,
    @moonsft.DType::U32,
    @moonsft.DType::I64,
    @moonsft.DType::U64,
    @moonsft.DType::F16,
    @moonsft.DType::Bf16,
    @moonsft.DType::F8E4M3,
    @moonsft.DType::F8E5M2,
    @moonsft.DType::F32,
    @moonsft.DType::F64,
  ]
  let rows : Array[Json] = []
  for dtype in all {
    let code = dtype.code()
    rows.push(
      Json::object({
        "code": Json::string(code),
        "bytes": Json::number(dtype.byte_size().to_double()),
        "roundtrip": Json::boolean(
          match @moonsft.DType::from_code(code) {
            Some(other) => other == dtype
            None => false
          },
        ),
      }),
    )
  }
  Json::array(rows).stringify()
}

///|
/// Build a canonical container from a real `serialize` call and return its
/// raw hex, header text, payload hex and counts.
#export_name("sft_sample")
pub fn sft_sample(kind : String) -> String {
  let raw = sample_container(kind) catch {
    err => return json_error(err).stringify()
  }
  let header_len = match read_header_len(raw[:]) {
    Some(n) => n
    None => 0
  }
  let header_bytes = raw[8:8 + header_len]
  let header_json = @utf8.decode_lossy(header_bytes)
  let payload = raw[8 + header_len:]
  Json::object({
    "ok": Json::boolean(true),
    "raw_hex": Json::string(hex_encode(raw[:])),
    "header_json": Json::string(header_json),
    "payload_hex": Json::string(hex_encode(payload)),
    "header_len": Json::number(header_len.to_double()),
    "data_len": Json::number(payload.length().to_double()),
  }).stringify()
}

///|
/// Frame a raw JSON header and payload hex into container bytes. The framing
/// follows the format's 8-byte little-endian length prefix; padding is applied
/// when `pad_flag` equals `"true"`.
#export_name("sft_build")
pub fn sft_build(
  header_json : String,
  payload_hex : String,
  pad_flag : String,
) -> String {
  let payload = match hex_decode(payload_hex) {
    Some(bytes) => bytes
    None =>
      return Json::object({
        "ok": Json::boolean(false),
        "error": Json::string("payload is not valid even-length hex"),
      }).stringify()
  }
  let raw_header = @utf8.encode(header_json)
  let pad = if pad_flag == "true" && raw_header.length() % 8 != 0 {
    8 - raw_header.length() % 8
  } else {
    0
  }
  let header_len = raw_header.length() + pad
  let buf = Buffer()
  @fixed.write_u64(buf, header_len.to_uint64(), order=@fixed.Little)
  buf.write_bytesview(raw_header[:])
  for _i = 0; _i < pad; _i = _i + 1 {
    buf.write_byte(b' ')
  }
  buf.write_bytesview(payload[:])
  Json::object({
    "ok": Json::boolean(true),
    "raw_hex": Json::string(hex_encode(buf.to_bytes()[:])),
    "header_len": Json::number(header_len.to_double()),
    "padded": Json::number(pad.to_double()),
    "data_len": Json::number(payload.length().to_double()),
  }).stringify()
}

///|
/// Deserialize a container hex string through `SafeTensors::deserialize` and
/// report each tensor view, its span and its dtype.
#export_name("sft_parse")
pub fn sft_parse(raw_hex : String) -> String {
  let raw = match hex_decode(raw_hex) {
    Some(bytes) => bytes
    None =>
      return Json::object({
        "ok": Json::boolean(false),
        "error_kind": Json::string("Input"),
        "error": Json::string("container is not valid even-length hex"),
      }).stringify()
  }
  let header_len = match read_header_len(raw[:]) {
    Some(n) => n
    None => 0
  }
  let parsed = @moonsft.SafeTensors::deserialize(raw[:]) catch {
    err => {
      let base : Map[String, Json] = Map([])
      base["ok"] = Json::boolean(false)
      base["error_kind"] = Json::string(error_kind(err))
      base["error"] = Json::string(error_message(err))
      base["header_len"] = Json::number(header_len.to_double())
      base["header_aligned"] = Json::boolean(header_len % 8 == 0)
      return Json::object(base).stringify()
    }
  }
  let data_len = raw.length() - 8 - header_len
  let tensors : Array[Json] = []
  let mut offset = 0
  for name in parsed.names {
    let tv = parsed.get(name).unwrap()
    let len = tv.data.length()
    let end = offset + len
    let mut elements : Int64 = 1L
    for dim in tv.shape {
      elements = elements * dim.to_int64()
    }
    let preview_len = if len > 8 { 8 } else { len }
    tensors.push(
      Json::object({
        "name": Json::string(name),
        "dtype": Json::string(tv.dtype.code()),
        "shape": json_int_array(tv.shape),
        "bytes": Json::number(len.to_double()),
        "elements": Json::number(elements.to_double()),
        "start": Json::number(offset.to_double()),
        "end": Json::number(end.to_double()),
        "preview": Json::string(hex_encode(tv.data[:preview_len])),
      }),
    )
    offset = end
  }
  Json::object({
    "ok": Json::boolean(true),
    "header_len": Json::number(header_len.to_double()),
    "header_aligned": Json::boolean(header_len % 8 == 0),
    "data_len": Json::number(data_len.to_double()),
    "metadata": json_string_map(parsed.metadata),
    "names": json_string_array(parsed.names),
    "tensors": Json::array(tensors),
  }).stringify()
}

///|
/// Parse then serialize the parsed views with `serialize`, checking whether
/// the canonical output is byte-identical and reloads to the same tensors.
#export_name("sft_roundtrip")
pub fn sft_roundtrip(raw_hex : String) -> String {
  let raw = match hex_decode(raw_hex) {
    Some(bytes) => bytes
    None =>
      return Json::object({
        "ok": Json::boolean(false),
        "error_kind": Json::string("Input"),
        "error": Json::string("container is not valid even-length hex"),
      }).stringify()
  }
  let parsed = @moonsft.SafeTensors::deserialize(raw[:]) catch {
    err => return json_error(err).stringify()
  }
  let items : Array[(String, @moonsft.TensorView)] = []
  for name in parsed.names {
    items.push((name, parsed.get(name).unwrap()))
  }
  let canonical = @moonsft.serialize(items, metadata=parsed.metadata) catch {
    err => return json_error(err).stringify()
  }
  let reloaded = @moonsft.SafeTensors::deserialize(canonical[:]) catch {
    err => return json_error(err).stringify()
  }
  let same_bytes = hex_encode(canonical[:]) == hex_encode(raw[:])
  let names_match = reloaded.length() == parsed.length()
  let canonical_header_len = match read_header_len(canonical[:]) {
    Some(n) => n
    None => 0
  }
  Json::object({
    "ok": Json::boolean(true),
    "canonical_hex": Json::string(hex_encode(canonical[:])),
    "canonical_header_len": Json::number(canonical_header_len.to_double()),
    "same_bytes": Json::boolean(same_bytes),
    "tensor_count": Json::number(reloaded.length().to_double()),
    "same_tensor_count": Json::boolean(names_match),
  }).stringify()
}

///|
/// Parse a shard manifest through `ShardIndex::parse` and resolve every tensor
/// name with `ShardIndex::shard_of` / `ShardIndex::shards`.
#export_name("sft_index")
pub fn sft_index(index_text : String, query : String) -> String {
  let idx = @moonsft.ShardIndex::parse(index_text) catch {
    err => return json_error(err).stringify()
  }
  let root = @moonjson.loads(index_text, @moonjson.strict) catch {
    _ =>
      return Json::object({
        "ok": Json::boolean(false),
        "error_kind": Json::string("Input"),
        "error": Json::string("manifest is not valid JSON"),
      }).stringify()
  }
  let names : Array[String] = []
  match @moonjson.as_object(root) {
    Some(obj) =>
      match obj.get("weight_map") {
        Some(weight_map) =>
          match @moonjson.as_object(weight_map) {
            Some(entries) =>
              for name, _ in entries {
                names.push(name)
              }
            None => ()
          }
        None => ()
      }
    None => ()
  }
  names.sort()
  let shard_names = idx.shards()
  let counts : Map[String, Json] = Map([])
  for shard_name in shard_names {
    let mut count = 0
    for name in names {
      if idx.shard_of(name) == Some(shard_name) {
        count = count + 1
      }
    }
    counts[shard_name] = Json::number(count.to_double())
  }
  let entries : Array[Json] = []
  for name in names {
    match idx.shard_of(name) {
      Some(shard_name) =>
        entries.push(
          Json::object({
            "tensor": Json::string(name),
            "shard": Json::string(shard_name),
          }),
        )
      None => ()
    }
  }
  let total_size = match idx.total_size {
    Some(size) => Json::string(size.to_string())
    None => Json::null()
  }
  let query_result = if query == "" {
    Json::null()
  } else {
    json_opt_string(idx.shard_of(query))
  }
  Json::object({
    "ok": Json::boolean(true),
    "total_size": total_size,
    "shards": json_string_array(shard_names),
    "shard_counts": Json::object(counts),
    "entries": Json::array(entries),
    "tensor_count": Json::number(names.length().to_double()),
    "query": Json::string(query),
    "query_result": query_result,
  }).stringify()
}
