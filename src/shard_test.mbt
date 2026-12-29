// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "S01/S02 all 20 DTypes, sub-byte bit_width, storage_bytes, and roundtrip" {
  let all : Array[(@moonsft.DType, String, Int32)] = [
    (Bool, "BOOL", 8),
    (U8, "U8", 8),
    (I8, "I8", 8),
    (I16, "I16", 16),
    (U16, "U16", 16),
    (I32, "I32", 32),
    (U32, "U32", 32),
    (I64, "I64", 64),
    (U64, "U64", 64),
    (F16, "F16", 16),
    (Bf16, "BF16", 16),
    (F8E4M3, "F8_E4M3", 8),
    (F8E5M2, "F8_E5M2", 8),
    (F6E2M3, "F6_E2M3", 6),
    (F6E3M2, "F6_E3M2", 6),
    (F4, "F4", 4),
    (E8M0, "F8_E8M0", 8),
    (F32, "F32", 32),
    (F64, "F64", 64),
    (C64, "C64", 64),
  ]
  for entry in all {
    let (dt, code, bits) = entry
    assert_eq(dt.code(), code)
    assert_eq(@moonsft.DType::of(code), Some(dt))
    assert_eq(dt.bit_width(), bits)
  }
  assert_eq(@moonsft.DType::F4.storage_bytes(0L), 0L)
  assert_eq(@moonsft.DType::F4.storage_bytes(1L), 1L)
  assert_eq(@moonsft.DType::F4.storage_bytes(2L), 1L)
  assert_eq(@moonsft.DType::F4.storage_bytes(3L), 2L)
  assert_eq(@moonsft.DType::F6E2M3.storage_bytes(1L), 1L)
  assert_eq(@moonsft.DType::F6E2M3.storage_bytes(2L), 2L)
  assert_eq(@moonsft.DType::F6E2M3.storage_bytes(4L), 3L)
  assert_eq(@moonsft.DType::F6E3M2.storage_bytes(5L), 4L)
  assert_eq(@moonsft.DType::E8M0.storage_bytes(17L), 17L)
  assert_eq(@moonsft.DType::C64.storage_bytes(3L), 24L)
  // Packed F4 and F6 tensors roundtrip through serialize/deserialize
  let raw = @moonsft.serialize([
    ("q4", { dtype: F4, shape: [3], data: b"\x12\x03"[:], }),
    ("q6", { dtype: F6E2M3, shape: [5], data: b"\x01\x02\x03\x04"[:], }),
    ("scale", { dtype: E8M0, shape: [2], data: b"\x7f\x80"[:], }),
    ("cplx", { dtype: C64, shape: [1], data: Bytes::make(8, b'\x00')[:], }),
  ])
  let st = @moonsft.SafeTensors::deserialize(raw[:])
  assert_eq(st.length(), 4)
  assert_eq(st["q4"].unwrap().numel(), 3L)
  assert_eq(st["q6"].unwrap().data.length(), 4)
  assert_eq(st["scale"].unwrap().dtype, E8M0)
  assert_eq(st["cplx"].unwrap().dtype, C64)
}

///|
test "S04/S05/S06 max_ndim, 64-bit checked_numel overflow, accessors, and 64-byte alignment" {
  assert_eq(@moonsft.checked_numel([2, 3, 4][:]), 24L)
  assert_eq(@moonsft.checked_numel([1073741824, 0][:]), 0L)
  let overflow = Ok(@moonsft.checked_numel([1073741824, 1073741824, 16][:])) catch {
    e => Err(e)
  }
  assert_true(overflow is Err(@moonsft.SftError::Refused(_)))
  let raw = @moonsft.serialize(
    [("w", { dtype: F32, shape: [2, 2], data: Bytes::make(16, b'\x11')[:], })],
    metadata={ "fmt": "mbt" },
    align=64,
  )
  let hlen = @fixed.read_u64(raw[:], at=0, order=@fixed.Little).unwrap()
  assert_eq((8UL + hlen) % 64UL, 0UL)
  let st = @moonsft.SafeTensors::deserialize(raw[:])
  assert_eq(st.names(), ["w"])
  assert_eq(st.metadata().get("fmt"), Some("mbt"))
  let over_ndim = Ok(@moonsft.SafeTensors::deserialize(raw[:], max_ndim=1)) catch {
    e => Err(e)
  }
  assert_true(over_ndim is Err(@moonsft.SftError::Exceeded(_)))
  let bad_align = Ok(
    @moonsft.serialize(
      [("w", { dtype: U8, shape: [1], data: b"\x01"[:], })],
      align=6,
    ),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_align is Err(@moonsft.SftError::Refused(_)))
}

///|
test "S09/S10 read_tensor_into, read_rows_into, slice_axis, and read_slice" {
  // 3D tensor [2, 4, 3] of U8 with sequential bytes 0..24
  let data = Bytes::makei(24, fn(i) { i.to_byte() })
  let raw = @moonsft.serialize([
    ("t", { dtype: U8, shape: [2, 4, 3], data: data[:], }),
  ])
  let st = @moonsft.SafeTensors::deserialize(raw[:])
  let tv = st["t"].unwrap()
  // slice_axis along axis 1: [:, 1:3, :] -> shape [2, 2, 3]
  let sub = tv.slice_axis(axis=1, start=1, end=3)
  assert_eq(sub.shape, [2, 2, 3])
  assert_eq(
    sub.data.to_owned(),
    b"\x03\x04\x05\x06\x07\x08\x0f\x10\x11\x12\x13\x14",
  )
  // Header lazy read_tensor_into, read_rows_into, read_slice
  let src = @slice.BytesSource::of(raw[:])
  let hdr = @moonsft.read_header(src)
  let dst = @slice.MutByteSlice::alloc(24)
  hdr.read_tensor_into(src, "t", dst)
  assert_eq(dst.to_bytes(), data)
  let bad_dst = @slice.MutByteSlice::alloc(10)
  let bad_res = Ok(hdr.read_tensor_into(src, "t", bad_dst)) catch {
    e => Err(e)
  }
  assert_true(bad_res is Err(@moonsft.SftError::Refused(_)))
  let row_dst = @slice.MutByteSlice::alloc(12)
  hdr.read_rows_into(src, "t", start=1, end=2, row_dst)
  assert_eq(row_dst.to_bytes(), data[12:24].to_owned())
  // read_slice [0:2, 1:3, 1:3]
  let sliced = hdr.read_slice(src, "t", [(0, 2), (1, 3), (1, 3)][:])
  assert_eq(sliced, b"\x04\x05\x07\x08\x10\x11\x13\x14")
}

///|
test "S11/S12/S13/S14/S15 ShardIndex encode, traversal guard, write_sharded, ShardReader, MetaBuilder, inspect" {
  // Path traversal rejected
  let bad_path = Ok(
    @moonsft.ShardIndex::parse("{\"weight_map\":{\"a\":\"../../etc/passwd\"}}"),
  ) catch {
    e => Err(e)
  }
  assert_true(bad_path is Err(@moonsft.SftError::Refused(_)))
  let abs_path = Ok(
    @moonsft.ShardIndex::parse("{\"weight_map\":{\"a\":\"/abs.safetensors\"}}"),
  ) catch {
    e => Err(e)
  }
  assert_true(abs_path is Err(@moonsft.SftError::Refused(_)))
  // MetaBuilder fluent API & typed getters
  let meta = @moonsft.MetaBuilder::new()
    .format("mbt")
    .arch("llama")
    .step(4200L)
    .lora_rank(16)
    .lora_alpha(32.5)
    .quantization("mxfp4")
    .set("author", "hb")
  assert_eq(meta.get_format(), Some("mbt"))
  assert_eq(meta.get_arch(), Some("llama"))
  assert_eq(meta.get_step(), Some(4200L))
  assert_eq(meta.get_lora_rank(), Some(16))
  assert_eq(meta.get_lora_alpha(), Some(32.5))
  assert_eq(meta.get_quantization(), Some("mxfp4"))
  assert_eq(meta.get("author"), Some("hb"))
  // write_sharded splits into multiple shards
  let items : Array[(String, @moonsft.TensorView)] = [
    (
      "model.a",
      { dtype: F32, shape: [2, 2], data: Bytes::make(16, b'\x01')[:], },
    ),
    (
      "model.b",
      { dtype: F32, shape: [2, 2], data: Bytes::make(16, b'\x02')[:], },
    ),
    ("lm_head.w", { dtype: F16, shape: [4], data: Bytes::make(8, b'\x03')[:], }),
  ]
  let files : Map[String, Buffer] = Map([])
  let idx = @moonsft.write_sharded(
    items,
    metadata=meta.build(),
    max_shard_size=20L,
    prefix="m",
    sink=fn(name, chunk) {
      let buf = match files.get(name) {
        Some(b) => b
        None => {
          let b = Buffer()
          files[name] = b
          b
        }
      }
      buf.write_bytesview(chunk)
    },
  )
  assert_eq(idx.total_size, Some(40L))
  assert_eq(idx.shards().length(), 3)
  assert_eq(idx.tensor_names(), ["model.a", "model.b", "lm_head.w"])
  assert_true(idx.contains("model.a"))
  // ShardIndex encode -> parse roundtrip
  let encoded = idx.encode()
  let reparsed = @moonsft.ShardIndex::parse(encoded)
  assert_eq(reparsed.total_size, Some(40L))
  assert_eq(reparsed.shards(), idx.shards())
  // ShardReader lazily opens only touched shards
  let opened : Array[String] = []
  let sr = @moonsft.ShardReader::open(reparsed, fn(name) {
    opened.push(name)
    let raw = files.get(name).unwrap().to_bytes()
    @slice.BytesSource::of(raw[:])
  })
  assert_eq(opened.length(), 0)
  assert_true(sr.contains("model.a"))
  assert_eq(sr["model.a"].unwrap().shape, [2, 2])
  assert_eq(opened.length(), 1)
  assert_eq(sr.read_tensor("model.a"), Bytes::make(16, b'\x01'))
  assert_eq(opened.length(), 1)
  let dst = @slice.MutByteSlice::alloc(8)
  sr.read_tensor_into("lm_head.w", dst)
  assert_eq(dst.to_bytes(), Bytes::make(8, b'\x03'))
  assert_eq(opened.length(), 2)
  // inspect_shards summarizes without loading payload bytes
  let summary = @moonsft.inspect_shards(reparsed, fn(name) {
    let raw = files.get(name).unwrap().to_bytes()
    @slice.BytesSource::of(raw[:])
  })
  assert_eq(summary.tensor_count, 3)
  assert_eq(summary.shard_count, 3)
  assert_eq(summary.total_params, 12L)
  assert_eq(summary.total_bytes, 40L)
  assert_eq(summary.by_dtype.get("F32"), Some(8L))
  assert_eq(summary.by_dtype.get("F16"), Some(4L))
  assert_eq(summary.by_prefix.get("model"), Some(8L))
  assert_eq(summary.by_prefix.get("lm_head"), Some(4L))
  // Single-file ShardReader compatibility
  let one_raw = @moonsft.serialize(items)
  let one_src = @slice.BytesSource::of(one_raw[:])
  let one_sr = @moonsft.ShardReader::single(one_src)
  assert_eq(one_sr.read_tensor("model.b"), Bytes::make(16, b'\x02'))
  let one_hdr = @moonsft.read_header(one_src)
  let one_sum = @moonsft.inspect_header(one_hdr)
  assert_eq(one_sum.total_params, 12L)
  assert_eq(one_sum.shard_count, 1)
}
