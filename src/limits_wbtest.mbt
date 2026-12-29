// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
test "Limits::resolve merges preset, config, flat overrides and warns on clash" {
  let warnings : Array[String] = []
  let cfg = Limits::new(max_header_size=4096, max_tensors=8)
  let extra = Limits::resolve(
    limits=cfg,
    max_tensors=4,
    wins=Extra,
    clash=Warn(fn(msg) { warnings.push(msg) }),
  )
  assert_eq(extra, { max_header_size: 4096, max_tensors: 4, max_ndim: 32, })
  assert_eq(warnings.length(), 1)
  let base = Limits::resolve(limits=cfg, max_tensors=4, wins=Base)
  assert_eq(base, { max_header_size: 4096, max_tensors: 8, max_ndim: 32, })
}

///|
test "SafeTensors::deserialize enforces max_tensors limit with Exceeded" {
  let raw = serialize([
    ("a", { dtype: DType::U8, shape: [1], data: b"\x01"[:], }),
    ("b", { dtype: DType::U8, shape: [1], data: b"\x02"[:], }),
  ])
  let res : Result[SafeTensors, SftError] = Ok(
    SafeTensors::deserialize(raw[:], max_tensors=1),
  ) catch {
    e => Err(e)
  }
  assert_true(res is Err(Exceeded(_)))
}

///|
test "Limits::resolve rejects negative values" {
  let res : Result[Limits, SftError] = Ok(Limits::resolve(max_tensors=-1)) catch {
    e => Err(e)
  }
  assert_true(res is Err(Refused(_)))
}
