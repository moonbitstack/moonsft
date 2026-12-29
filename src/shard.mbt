///|
/// Parsed `model.safetensors.index.json` mapping tensor names to shard filenames.
pub struct ShardIndex {
  /// Optional `metadata.total_size` value when the manifest provides one.
  total_size : Int64?
  /// Map from tensor name to the shard filename that stores it.
  weight_map : Map[String, String]
}

///|
fn validate_shard_name(name : String) -> Unit raise SftError {
  if name.is_empty() {
    raise Refused("shard filename must not be empty")
  }
  if name.has_prefix("/") || name.has_prefix("\\") {
    raise Refused("shard filename must be relative: \{name}")
  }
  if name.contains("\u{0}") {
    raise Refused("shard filename contains null byte")
  }
  let mut seg = StringBuilder()
  let mut len = 0
  for ch in name {
    if ch == '/' || ch == '\\' {
      let s = seg.to_string()
      if s == ".." {
        raise Refused("shard filename contains path traversal: \{name}")
      }
      seg = StringBuilder()
      len = 0
    } else {
      seg.write_char(ch)
      len += 1
    }
  }
  if len > 0 && seg.to_string() == ".." {
    raise Refused("shard filename contains path traversal: \{name}")
  }
}

///|
/// Construct a validated `ShardIndex` from a `weight_map` and optional `total_size`.
pub fn ShardIndex::new(
  weight_map : Map[String, String],
  total_size? : Int64,
) -> ShardIndex raise SftError {
  match total_size {
    Some(n) =>
      if n < 0L {
        raise Refused("metadata.total_size must be non-negative")
      }
    None => ()
  }
  let copied : Map[String, String] = Map([])
  for tensor_name, shard_file in weight_map {
    validate_shard_name(shard_file)
    copied[tensor_name] = shard_file
  }
  { total_size, weight_map: copied, }
}

///|
/// Parse a HuggingFace `model.safetensors.index.json` manifest.
///
/// `weight_map` is required and must map tensor names to safe relative filenames.
/// A present `metadata` object may carry a non-negative integer `total_size`.
pub fn ShardIndex::parse(text : StringView) -> ShardIndex raise SftError {
  let root = @moonjson.loads(text, flavor=@moonjson.strict) catch {
    err => raise Refused("invalid shard index JSON: \{err.message()}")
  }
  let obj = match @moonjson.as_object(root) {
    Some(m) => m
    None => raise Refused("shard index root must be a JSON object")
  }
  let total_size = match obj.get("metadata") {
    Some(meta_val) =>
      match @moonjson.as_object(meta_val) {
        Some(meta) =>
          match meta.get("total_size") {
            Some(ts) =>
              match @moonjson.as_int64(ts) {
                Some(n) => Some(n)
                None => raise Refused("metadata.total_size must be an integer")
              }
            None => None
          }
        None => raise Refused("metadata must be an object")
      }
    None => None
  }
  let wm_val = match obj.get("weight_map") {
    Some(v) => v
    None => raise Refused("shard index missing weight_map")
  }
  let wm_obj = match @moonjson.as_object(wm_val) {
    Some(m) => m
    None => raise Refused("weight_map must be an object")
  }
  let weight_map : Map[String, String] = Map([])
  for tensor_name, shard_val in wm_obj {
    match @moonjson.as_string(shard_val) {
      Some(file) => {
        validate_shard_name(file)
        weight_map[tensor_name] = file
      }
      None => raise Refused("weight_map[\{tensor_name}] must be a string")
    }
  }
  ShardIndex::new(weight_map, total_size?)
}

///|
/// Serialize this shard index to deterministic `model.safetensors.index.json` text.
pub fn ShardIndex::encode(self : ShardIndex) -> String {
  let root : Map[String, Json] = Map([])
  match self.total_size {
    Some(n) =>
      root["metadata"] = Json::object({
        "total_size": Json::number(n.to_double()),
      })
    None => ()
  }
  let wm : Map[String, Json] = Map([])
  for k, v in self.weight_map {
    wm[k] = Json::string(v)
  }
  root["weight_map"] = Json::object(wm)
  @moonjson.dumps(Json::object(root), sort=true)
}

///|
/// Look up which shard file holds `tensor_name`, or `None` when it is not listed.
pub fn ShardIndex::shard_of(self : ShardIndex, tensor_name : String) -> String? {
  self.weight_map.get(tensor_name)
}

///|
/// Return `true` when `tensor_name` is listed in `weight_map`.
pub fn ShardIndex::contains(self : ShardIndex, tensor_name : String) -> Bool {
  self.weight_map.contains(tensor_name)
}

///|
/// Return the lexicographically sorted list of tensor names in this index.
pub fn ShardIndex::tensor_names(self : ShardIndex) -> Array[String] {
  let out : Array[String] = []
  for name, _ in self.weight_map {
    out.push(name)
  }
  out.sort()
  out
}

///|
/// Return the deduplicated, lexicographically sorted list of shard filenames.
pub fn ShardIndex::shards(self : ShardIndex) -> Array[String] {
  let seen : Map[String, Bool] = Map([])
  let out : Array[String] = []
  for _, file in self.weight_map {
    if !seen.contains(file) {
      seen[file] = true
      out.push(file)
    }
  }
  out.sort()
  out
}
