///|
/// Parsed `model.safetensors.index.json` mapping tensor names to shard filenames.
pub struct ShardIndex {
  total_size : Int64?
  weight_map : Map[String, String]
}

///|
/// Parse a HuggingFace `model.safetensors.index.json` manifest.
pub fn ShardIndex::parse(text : StringView) -> ShardIndex raise SftError {
  let root = @moonjson.loads(text, @moonjson.strict) catch {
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
      Some(file) => weight_map[tensor_name] = file
      None => raise Refused("weight_map[\{tensor_name}] must be a string")
    }
  }
  { total_size, weight_map, }
}

///|
/// Look up which shard file holds `tensor_name`.
pub fn ShardIndex::shard_of(self : ShardIndex, tensor_name : String) -> String? {
  self.weight_map.get(tensor_name)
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
