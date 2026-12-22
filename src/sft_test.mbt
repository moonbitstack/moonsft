///|
fn make_raw(header_json : String, payload : Bytes) -> Bytes {
  let hdr = @utf8.encode(header_json)
  let buf = Buffer()
  @fixed.write_u64(buf, hdr.length().to_uint64(), order=@fixed.Little)
  buf.write_bytesview(hdr[:])
  buf.write_bytesview(payload[:])
  buf.to_bytes()
}

///|
test "roundtrip all 15 DTypes with metadata and 8-byte alignment" {
  let dtypes : Array[@moonsft.DType] = [
    Bool,
    U8,
    I8,
    I16,
    U16,
    I32,
    U32,
    I64,
    U64,
    F16,
    Bf16,
    F8E4M3,
    F8E5M2,
    F32,
    F64,
  ]
  let items : Array[(String, @moonsft.TensorView)] = []
  for i, dt in dtypes {
    let sz = dt.byte_size()
    let data = Bytes::makei(sz, j => ((i + j) & 0xFF).to_byte())
    items.push(("t_\{dt.code()}", { dtype: dt, shape: [1], data: data[:], }))
  }
  let meta : Map[String, String] = { "format": "pt", "author": "moonsft" }
  let raw = @moonsft.serialize(items, metadata=meta)
  let hlen = @fixed.read_u64(raw[:], at=0, order=@fixed.Little).unwrap()
  assert_eq(hlen % 8UL, 0UL)
  let parsed = @moonsft.SafeTensors::deserialize(raw[:])
  assert_eq(parsed.length(), 15)
  assert_eq(parsed.metadata.get("format"), Some("pt"))
  assert_eq(parsed.metadata.get("author"), Some("moonsft"))
  for i, dt in dtypes {
    let tv = parsed.get("t_\{dt.code()}").unwrap()
    assert_eq(tv.dtype, dt)
    assert_eq(tv.shape, [1])
    assert_eq(tv.data[0], (i & 0xFF).to_byte())
  }
}

///|
test "scalar and zero-element tensors roundtrip" {
  let scalar_bytes = b"\x00\x00\x80\x3f"
  let items : Array[(String, @moonsft.TensorView)] = [
    ("empty", { dtype: F32, shape: [0, 3], data: b""[:], }),
    ("scalar", { dtype: F32, shape: [], data: scalar_bytes[:], }),
  ]
  let raw = @moonsft.serialize(items)
  let parsed = @moonsft.SafeTensors::deserialize(raw[:])
  assert_eq(parsed.get("scalar").unwrap().data.to_owned(), scalar_bytes)
  assert_eq(parsed.get("empty").unwrap().data.length(), 0)
}

///|
test "malformed and adversarial headers are refused or exceeded" {
  // Too short (< 8 bytes)
  assert_true(
    (Ok(@moonsft.SafeTensors::deserialize(b"\x01\x02"[:])) catch {
      e => Err(e)
    })
    is Err(_),
  )
  // Exceeded max_header_size
  let big = make_raw(
    "{\"a\":{\"dtype\":\"U8\",\"shape\":[1],\"data_offsets\":[0,1]}}", b"\x07",
  )
  let exc = Ok(@moonsft.SafeTensors::deserialize(big[:], max_header_size=8)) catch {
    e => Err(e)
  }
  assert_true(exc is Err(@moonsft.SftError::Exceeded(_)))
  // Overlapping offsets
  let overlap = make_raw(
    "{\"a\":{\"dtype\":\"U8\",\"shape\":[2],\"data_offsets\":[0,2]},\"b\":{\"dtype\":\"U8\",\"shape\":[2],\"data_offsets\":[1,3]}}",
    b"\x01\x02\x03",
  )
  assert_true(
    (Ok(@moonsft.SafeTensors::deserialize(overlap[:])) catch { e => Err(e) })
    is Err(_),
  )
  // Gap / hole in offsets
  let hole = make_raw(
    "{\"a\":{\"dtype\":\"U8\",\"shape\":[1],\"data_offsets\":[0,1]},\"b\":{\"dtype\":\"U8\",\"shape\":[1],\"data_offsets\":[2,3]}}",
    b"\x01\x02\x03",
  )
  assert_true(
    (Ok(@moonsft.SafeTensors::deserialize(hole[:])) catch { e => Err(e) })
    is Err(_),
  )
  // Non-zero start
  let nonzero = make_raw(
    "{\"a\":{\"dtype\":\"U8\",\"shape\":[1],\"data_offsets\":[1,2]}}", b"\x00\x01",
  )
  assert_true(
    (Ok(@moonsft.SafeTensors::deserialize(nonzero[:])) catch { e => Err(e) })
    is Err(_),
  )
  // Trailing unreferenced bytes
  let trailing = make_raw(
    "{\"a\":{\"dtype\":\"U8\",\"shape\":[1],\"data_offsets\":[0,1]}}", b"\x01\x02",
  )
  assert_true(
    (Ok(@moonsft.SafeTensors::deserialize(trailing[:])) catch { e => Err(e) })
    is Err(_),
  )
  // Unknown dtype
  let bad_dt = make_raw(
    "{\"a\":{\"dtype\":\"F128\",\"shape\":[1],\"data_offsets\":[0,16]}}",
    Bytes::make(16, b'\x00'),
  )
  assert_true(
    (Ok(@moonsft.SafeTensors::deserialize(bad_dt[:])) catch { e => Err(e) })
    is Err(_),
  )
  // Non-string __metadata__ value
  let bad_meta = make_raw(
    "{\"__metadata__\":{\"ver\":1},\"a\":{\"dtype\":\"U8\",\"shape\":[1],\"data_offsets\":[0,1]}}",
    b"\x01",
  )
  assert_true(
    (Ok(@moonsft.SafeTensors::deserialize(bad_meta[:])) catch { e => Err(e) })
    is Err(_),
  )
  // Shape overflow
  let overflow = make_raw(
    "{\"a\":{\"dtype\":\"F32\",\"shape\":[1000000,1000000],\"data_offsets\":[0,1]}}",
    b"\x00",
  )
  assert_true(
    (Ok(@moonsft.SafeTensors::deserialize(overflow[:])) catch { e => Err(e) })
    is Err(_),
  )
}

///|
test "ShardIndex parses metadata and deduplicated shard list" {
  let json =
    #|{
    #|  "metadata": { "total_size": 1024 },
    #|  "weight_map": {
    #|    "model.embed.weight": "model-00001-of-00002.safetensors",
    #|    "lm_head.weight": "model-00002-of-00002.safetensors",
    #|    "model.norm.weight": "model-00002-of-00002.safetensors"
    #|  }
    #|}
  let idx = @moonsft.ShardIndex::parse(json)
  assert_eq(idx.total_size, Some(1024L))
  assert_eq(
    idx.shard_of("model.embed.weight"),
    Some("model-00001-of-00002.safetensors"),
  )
  assert_eq(idx.shards(), [
    "model-00001-of-00002.safetensors", "model-00002-of-00002.safetensors",
  ])
}

///|
test "DType code and width table covers every official scalar type" {
  let codes : Array[String] = [
    "BOOL", "U8", "I8", "I16", "U16", "I32", "U32", "I64", "U64", "F16", "BF16",
    "F8_E4M3", "F8_E5M2", "F32", "F64",
  ]
  let widths : Array[Int32] = [1, 1, 1, 2, 2, 4, 4, 8, 8, 2, 2, 1, 1, 4, 8]
  assert_eq(codes.length(), 15)
  for i, code in codes {
    let parsed = @moonsft.DType::from_code(code)
    assert_true(parsed is Some(_))
    let dtype = parsed.unwrap()
    assert_eq(dtype.code(), code)
    assert_eq(dtype.byte_size(), widths[i])
  }
  assert_eq(@moonsft.DType::from_code("F128") is None, true)
  assert_eq(@moonsft.DType::from_code("f32") is None, true)
  assert_eq(@moonsft.DType::from_code("") is None, true)
}

///|
test "serialize sorts tensor names and refuses invalid tensor inputs" {
  let raw_empty = @moonsft.serialize([]) catch {
    _ => abort("serialize failed")
  }
  let parsed_empty = @moonsft.SafeTensors::deserialize(raw_empty[:]) catch {
    _ => abort("deserialize failed")
  }
  assert_eq(parsed_empty.length(), 0)
  assert_eq(parsed_empty.names.length(), 0)
  let raw = @moonsft.serialize([
    ("c", { dtype: @moonsft.DType::U8, shape: [1], data: b"\x03"[:], }),
    ("a", { dtype: @moonsft.DType::U8, shape: [1], data: b"\x01"[:], }),
    ("b", { dtype: @moonsft.DType::U8, shape: [1], data: b"\x02"[:], }),
  ]) catch {
    _ => abort("serialize failed")
  }
  let parsed = @moonsft.SafeTensors::deserialize(raw[:]) catch {
    _ => abort("deserialize failed")
  }
  assert_eq(parsed.names, ["a", "b", "c"])
  assert_eq(parsed.get("a").unwrap().data[0], b'\x01')
  assert_eq(parsed.get("b").unwrap().data[0], b'\x02')
  assert_eq(parsed.get("c").unwrap().data[0], b'\x03')
  let duplicate = Ok(
    @moonsft.serialize([
      ("a", { dtype: @moonsft.DType::U8, shape: [1], data: b"\x01"[:], }),
      ("a", { dtype: @moonsft.DType::U8, shape: [1], data: b"\x02"[:], }),
    ]),
  ) catch {
    e => Err(e)
  }
  assert_true(duplicate is Err(@moonsft.SftError::Refused(_)))
  let reserved = Ok(
    @moonsft.serialize([
      (
        "__metadata__",
        { dtype: @moonsft.DType::U8, shape: [1], data: b"\x01"[:], },
      ),
    ]),
  ) catch {
    e => Err(e)
  }
  assert_true(reserved is Err(@moonsft.SftError::Refused(_)))
  let short = Ok(
    @moonsft.serialize([
      ("a", { dtype: @moonsft.DType::F32, shape: [2], data: b"\x00"[:], }),
    ]),
  ) catch {
    e => Err(e)
  }
  assert_true(short is Err(@moonsft.SftError::Refused(_)))
  let negative = Ok(
    @moonsft.serialize([
      ("a", { dtype: @moonsft.DType::U8, shape: [-1], data: b""[:], }),
    ]),
  ) catch {
    e => Err(e)
  }
  assert_true(negative is Err(@moonsft.SftError::Refused(_)))
}

///|
test "deserialize refuses malformed JSON, shapes, offsets and limits" {
  let empty_header = Ok(@moonsft.SafeTensors::deserialize(make_raw("", b"")[:])) catch {
    e => Err(e)
  }
  assert_true(empty_header is Err(@moonsft.SftError::Refused(_)))
  let truncated = Ok(
    @moonsft.SafeTensors::deserialize(b"\x10\x00\x00\x00\x00\x00\x00\x00{}"[:]),
  ) catch {
    e => Err(e)
  }
  assert_true(truncated is Err(@moonsft.SftError::Refused(_)))
  let bad_json = Ok(
    @moonsft.SafeTensors::deserialize(make_raw("{not json", b"")[:]),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_json is Err(@moonsft.SftError::Refused(_)))
  let array_root = Ok(@moonsft.SafeTensors::deserialize(make_raw("[]", b"")[:])) catch {
    e => Err(e)
  }
  assert_true(array_root is Err(@moonsft.SftError::Refused(_)))
  let entry_scalar = Ok(
    @moonsft.SafeTensors::deserialize(make_raw("{\"a\":1}", b"")[:]),
  ) catch {
    e => Err(e)
  }
  assert_true(entry_scalar is Err(@moonsft.SftError::Refused(_)))
  let missing_dtype = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw("{\"a\":{\"shape\":[1],\"data_offsets\":[0,1]}}", b"\x01")[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(missing_dtype is Err(@moonsft.SftError::Refused(_)))
  let missing_shape = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw("{\"a\":{\"dtype\":\"U8\",\"data_offsets\":[0,1]}}", b"\x01")[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(missing_shape is Err(@moonsft.SftError::Refused(_)))
  let shape_not_array = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw(
        "{\"a\":{\"dtype\":\"U8\",\"shape\":1,\"data_offsets\":[0,1]}}", b"\x01",
      )[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(shape_not_array is Err(@moonsft.SftError::Refused(_)))
  let shape_string = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw(
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[\"1\"],\"data_offsets\":[0,1]}}", b"\x01",
      )[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(shape_string is Err(@moonsft.SftError::Refused(_)))
  let shape_negative = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw(
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[-1],\"data_offsets\":[0,1]}}", b"\x01",
      )[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(shape_negative is Err(@moonsft.SftError::Refused(_)))
  let shape_too_large = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw(
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[2147483648],\"data_offsets\":[0,1]}}",
        b"\x01",
      )[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(shape_too_large is Err(@moonsft.SftError::Refused(_)))
  let offsets_missing = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw("{\"a\":{\"dtype\":\"U8\",\"shape\":[1]}}", b"\x01")[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(offsets_missing is Err(@moonsft.SftError::Refused(_)))
  let offsets_short = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw(
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[1],\"data_offsets\":[0]}}", b"\x01",
      )[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(offsets_short is Err(@moonsft.SftError::Refused(_)))
  let offsets_negative = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw(
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[1],\"data_offsets\":[-1,0]}}", b"\x00",
      )[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(offsets_negative is Err(@moonsft.SftError::Refused(_)))
  let offsets_reversed = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw(
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[1],\"data_offsets\":[1,0]}}", b"\x00",
      )[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(offsets_reversed is Err(@moonsft.SftError::Refused(_)))
  let offsets_float = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw(
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[1],\"data_offsets\":[0.5,1]}}", b"\x00",
      )[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(offsets_float is Err(@moonsft.SftError::Refused(_)))
  let bad_meta_holder = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw(
        "{\"__metadata__\":\"x\",\"a\":{\"dtype\":\"U8\",\"shape\":[1],\"data_offsets\":[0,1]}}",
        b"\x01",
      )[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_meta_holder is Err(@moonsft.SftError::Refused(_)))
  let span_mismatch = Ok(
    @moonsft.SafeTensors::deserialize(
      make_raw(
        "{\"a\":{\"dtype\":\"U8\",\"shape\":[2],\"data_offsets\":[0,1]}}", b"\x01",
      )[:],
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(span_mismatch is Err(@moonsft.SftError::Refused(_)))
  let negative_limit = Ok(
    @moonsft.SafeTensors::deserialize(b"", max_header_size=-1),
  ) catch {
    e => Err(e)
  }
  assert_true(negative_limit is Err(@moonsft.SftError::Refused(_)))
  let header_exact = "{\"a\":{\"dtype\":\"U8\",\"shape\":[1],\"data_offsets\":[0,1]}}"
  let raw_exact = make_raw(header_exact, b"\x01")
  let hlen = @fixed.read_u64(raw_exact[:], at=0, order=@fixed.Little)
    .unwrap()
    .to_int()
  let accepted = Ok(
    @moonsft.SafeTensors::deserialize(raw_exact[:], max_header_size=hlen),
  ) catch {
    e => Err(e)
  }
  assert_true(accepted is Ok(_))
  let over = Ok(
    @moonsft.SafeTensors::deserialize(raw_exact[:], max_header_size=hlen - 1),
  ) catch {
    e => Err(e)
  }
  assert_true(over is Err(@moonsft.SftError::Exceeded(_)))
}

///|
test "ShardIndex refuses malformed manifests and handles optional metadata" {
  let bad_json = Ok(@moonsft.ShardIndex::parse("{bad")) catch { e => Err(e) }
  assert_true(bad_json is Err(@moonsft.SftError::Refused(_)))
  let missing_map = Ok(@moonsft.ShardIndex::parse("{\"metadata\":{}}")) catch {
    e => Err(e)
  }
  assert_true(missing_map is Err(@moonsft.SftError::Refused(_)))
  let map_not_object = Ok(@moonsft.ShardIndex::parse("{\"weight_map\":[]}")) catch {
    e => Err(e)
  }
  assert_true(map_not_object is Err(@moonsft.SftError::Refused(_)))
  let shard_not_string = Ok(
    @moonsft.ShardIndex::parse("{\"weight_map\":{\"a\":1}}"),
  ) catch {
    e => Err(e)
  }
  assert_true(shard_not_string is Err(@moonsft.SftError::Refused(_)))
  let meta_not_object = Ok(
    @moonsft.ShardIndex::parse(
      "{\"metadata\":1,\"weight_map\":{\"a\":\"s.safetensors\"}}",
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(meta_not_object is Err(@moonsft.SftError::Refused(_)))
  let total_not_int = Ok(
    @moonsft.ShardIndex::parse(
      "{\"metadata\":{\"total_size\":\"64\"},\"weight_map\":{\"a\":\"s.safetensors\"}}",
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(total_not_int is Err(@moonsft.SftError::Refused(_)))
  let no_metadata = @moonsft.ShardIndex::parse(
    "{\"weight_map\":{\"b\":\"z.safetensors\",\"a\":\"a.safetensors\",\"c\":\"z.safetensors\"}}",
  ) catch {
    _ => abort("shard index failed")
  }
  assert_eq(no_metadata.total_size is None, true)
  assert_eq(no_metadata.shards(), ["a.safetensors", "z.safetensors"])
  assert_eq(no_metadata.shard_of("missing") is None, true)
  let empty_map = @moonsft.ShardIndex::parse("{\"weight_map\":{}}") catch {
    _ => abort("shard index failed")
  }
  assert_eq(empty_map.shards().length(), 0)
  assert_eq(empty_map.total_size is None, true)
}

///|
priv struct Virtual8GiBSource {
  header : Bytes
  mut bytes_read : Int64
  total : Int64
}

///|
impl @slice.ByteSource for Virtual8GiBSource with fn length(self) {
  self.total
}

///|
impl @slice.ByteSource for Virtual8GiBSource with fn read_at(self, offset, dst) {
  let n = dst.length()
  self.bytes_read += n.to_int64()
  let hlen = self.header.length().to_int64()
  for i = 0; i < n; i = i + 1 {
    let pos = offset + i.to_int64()
    if pos < hlen {
      dst[i] = self.header[pos.to_int()]
    } else {
      dst[i] = ((pos - hlen) & 0xFFL).to_byte()
    }
  }
  n
}

///|
test "S01/S02/S05/S06 DType::of, indexing, slice_rows, write_stream, and virtual 8GiB ByteSource" {
  assert_eq(@moonsft.DType::of("BF16"), Some(@moonsft.DType::Bf16))
  assert_eq(@moonsft.DType::of("F8_E4M3"), Some(@moonsft.DType::F8E4M3))
  let payload = Bytes::makei(12, fn(i) { i.to_byte() })
  let items : Array[(String, @moonsft.TensorView)] = [
    ("mat", { dtype: U8, shape: [3, 4], data: payload[:], }),
  ]
  let meta : Map[String, String] = { "fmt": "pt" }
  let raw = @moonsft.serialize(items, metadata=meta)
  // Streaming writer must be byte-identical to serialize
  let sbuf = Buffer()
  @moonsft.write_stream(items, metadata=meta, sink=fn(chunk) {
    sbuf.write_bytesview(chunk)
  })
  assert_eq(sbuf.to_bytes(), raw)
  // Indexing, contains, iter2, and zero-copy slice_rows
  let st = @moonsft.SafeTensors::deserialize(raw[:])
  assert_true(st.contains("mat"))
  assert_eq(st["mat"].unwrap().shape, [3, 4])
  let mut count = 0
  for k, _v in st.iter2() {
    assert_eq(k, "mat")
    count += 1
  }
  assert_eq(count, 1)
  let sliced = st["mat"].unwrap().slice_rows(start=1, end=3)
  assert_eq(sliced.shape, [2, 4])
  assert_eq(sliced.data.length(), 8)
  assert_eq(sliced.data[0], b'\x04')
  assert_eq(sliced.data[7], b'\x0B')
  // Virtual 8 GiB ByteSource lazy read reads < 64 KiB
  let big_len : Int64 = 8L * 1024L * 1024L * 1024L
  let big_hdr_json = "{\"big\":{\"dtype\":\"U8\",\"shape\":[2147483647,4],\"data_offsets\":[0,8589934588]}}"
  let hdr_bytes = @utf8.encode(big_hdr_json)
  let hbuf = Buffer()
  @fixed.write_u64(hbuf, hdr_bytes.length().to_uint64(), order=@fixed.Little)
  hbuf.write_bytesview(hdr_bytes[:])
  let hdr_raw = hbuf.to_bytes()
  let vsrc : Virtual8GiBSource = {
    header: hdr_raw,
    bytes_read: 0L,
    total: hdr_raw.length().to_int64() + 8589934588L,
  }
  ignore(big_len)
  let hdr = @moonsft.read_header(vsrc)
  let row_bytes = hdr.read_rows(vsrc, "big", start=10, end=12)
  assert_eq(row_bytes.length(), 8)
  assert_true(vsrc.bytes_read < 65536L)
}
