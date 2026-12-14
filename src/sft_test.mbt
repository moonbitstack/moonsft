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
