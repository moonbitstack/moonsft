// Copyright 2026 Leo Cheng
// SPDX-License-Identifier: Apache-2.0

///|
/// Virtual merged reader spanning one or many sharded Safetensors containers.
///
/// Shards are opened and their headers parsed lazily on first tensor lookup.
pub struct ShardReader {
  index : ShardIndex
  opener : ((String) -> &@slice.ByteSource raise SftError)?
  limits : Limits
  sources : Map[String, &@slice.ByteSource]
  headers : Map[String, Header]
}

///|
/// Open a multi-shard Safetensors checkpoint using `index` and lazy shard `opener`.
#callsite(autofill(loc))
pub fn ShardReader::open(
  index : ShardIndex,
  opener : (String) -> &@slice.ByteSource raise SftError,
  limits~ : Limits = limits,
  max_header_size? : Int32,
  max_tensors? : Int32,
  max_ndim? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[Limits] = Ignore,
  loc~ : SourceLoc,
) -> ShardReader raise SftError {
  let lim = Limits::resolve(
    limits~,
    max_header_size?,
    max_tensors?,
    max_ndim?,
    wins~,
    clash~,
    loc~,
  )
  {
    index,
    opener: Some(opener),
    limits: lim,
    sources: Map([]),
    headers: Map([]),
  }
}

///|
/// Wrap a single Safetensors `&@slice.ByteSource` behind the unified `ShardReader` API.
#callsite(autofill(loc))
pub fn ShardReader::single(
  src : &@slice.ByteSource,
  limits~ : Limits = limits,
  max_header_size? : Int32,
  max_tensors? : Int32,
  max_ndim? : Int32,
  wins~ : @moonknob.Wins = Extra,
  clash~ : @moonknob.OnClash[Limits] = Ignore,
  loc~ : SourceLoc,
) -> ShardReader raise SftError {
  let lim = Limits::resolve(
    limits~,
    max_header_size?,
    max_tensors?,
    max_ndim?,
    wins~,
    clash~,
    loc~,
  )
  let hdr = read_header(src, limits=lim)
  let shard_key = "model.safetensors"
  let wm : Map[String, String] = Map([])
  for name in hdr.names {
    wm[name] = shard_key
  }
  let idx = ShardIndex::new(wm, total_size=hdr.total_size - hdr.data_offset)
  let sources : Map[String, &@slice.ByteSource] = Map([])
  sources[shard_key] = src
  let headers : Map[String, Header] = Map([])
  headers[shard_key] = hdr
  { index: idx, opener: None, limits: lim, sources, headers, }
}

///|
fn ShardReader::ensure_shard(
  self : ShardReader,
  shard_name : String,
) -> (&@slice.ByteSource, Header) raise SftError {
  match (self.sources.get(shard_name), self.headers.get(shard_name)) {
    (Some(s), Some(h)) => (s, h)
    _ => {
      let opener = match self.opener {
        Some(f) => f
        None => raise Refused("shard reader has no opener for \{shard_name}")
      }
      let src = opener(shard_name)
      let hdr = read_header(src, limits=self.limits)
      self.sources[shard_name] = src
      self.headers[shard_name] = hdr
      (src, hdr)
    }
  }
}

///|
fn ShardReader::resolve(
  self : ShardReader,
  name : String,
) -> (&@slice.ByteSource, Header) raise SftError {
  let shard_name = match self.index.shard_of(name) {
    Some(s) => s
    None => raise Refused("unknown tensor \{name}")
  }
  self.ensure_shard(shard_name)
}

///|
/// Return `true` when `name` is present in the shard index.
pub fn ShardReader::contains(self : ShardReader, name : String) -> Bool {
  self.index.contains(name)
}

///|
/// Return the sorted list of tensor names across all shards.
pub fn ShardReader::tensor_names(self : ShardReader) -> Array[String] {
  self.index.tensor_names()
}

///|
/// Return the deduplicated, sorted list of shard filenames.
pub fn ShardReader::shards(self : ShardReader) -> Array[String] {
  self.index.shards()
}

///|
/// Return the `TensorMeta` for `name`, opening only its owning shard lazily.
#alias("_[_]")
pub fn ShardReader::at(
  self : ShardReader,
  name : String,
) -> TensorMeta? raise SftError {
  match self.index.shard_of(name) {
    Some(shard_name) => {
      let (_src, hdr) = self.ensure_shard(shard_name)
      hdr.tensors.get(name)
    }
    None => None
  }
}

///|
/// Lazily read the raw payload bytes of tensor `name` from its owning shard.
pub fn ShardReader::read_tensor(
  self : ShardReader,
  name : String,
) -> Bytes raise SftError {
  let (src, hdr) = self.resolve(name)
  hdr.read_tensor(src, name)
}

///|
/// Lazily read tensor `name` directly into pre-allocated `dst`.
pub fn ShardReader::read_tensor_into(
  self : ShardReader,
  name : String,
  dst : @slice.MutByteSlice,
) -> Unit raise SftError {
  let (src, hdr) = self.resolve(name)
  hdr.read_tensor_into(src, name, dst)
}

///|
/// Lazily read rows `[start, end)` along dimension 0 of tensor `name`.
pub fn ShardReader::read_rows(
  self : ShardReader,
  name : String,
  start~ : Int32,
  end~ : Int32,
) -> Bytes raise SftError {
  let (src, hdr) = self.resolve(name)
  hdr.read_rows(src, name, start~, end~)
}

///|
/// Lazily read an arbitrary multi-dimensional slice of tensor `name`.
pub fn ShardReader::read_slice(
  self : ShardReader,
  name : String,
  ranges : ArrayView[(Int32, Int32)],
) -> Bytes raise SftError {
  let (src, hdr) = self.resolve(name)
  hdr.read_slice(src, name, ranges)
}
