///|
/// Parsed `model.safetensors.index.json` mapping tensor names to shard filenames.
pub struct ShardIndex {
  /// Optional `metadata.total_size` value when the manifest provides one.
  total_size : Int64?
  /// Map from tensor name to the shard filename that stores it.
  weight_map : Map[String, String]
}

///|
/// Parse a HuggingFace `model.safetensors.index.json` manifest.
///
/// `weight_map` is required and must map tensor names to string filenames. A
/// present `metadata` object may carry an integer `total_size`.
///
/// ```mbt nocheck
/// let manifest_inline = "{\"metadata\":{\"total_size\":64},\"weight_map\":{\"a\":\"m-1.safetensors\",\"b\":\"m-2.safetensors\"}}"
/// let index_inline = @moonsft.ShardIndex::parse(manifest_inline) catch {
///   _ => abort("shard index failed")
/// }
/// assert_eq(index_inline.total_size, Some(64L))
/// assert_eq(index_inline.shard_of("b"), Some("m-2.safetensors"))
/// assert_eq(index_inline.shards(), ["m-1.safetensors", "m-2.safetensors"])
/// ```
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
/// Look up which shard file holds `tensor_name`, or `None` when it is not listed.
///
/// ```mbt nocheck
/// let manifest_probe = "{\"weight_map\":{\"a\":\"m-1.safetensors\"}}"
/// let index_probe = @moonsft.ShardIndex::parse(manifest_probe) catch {
///   _ => abort("shard index failed")
/// }
/// assert_eq(index_probe.shard_of("a"), Some("m-1.safetensors"))
/// assert_eq(index_probe.shard_of("missing") is None, true)
/// ```
pub fn ShardIndex::shard_of(self : ShardIndex, tensor_name : String) -> String? {
  self.weight_map.get(tensor_name)
}

///|
/// Return the deduplicated, lexicographically sorted list of shard filenames.
///
/// ```mbt nocheck
/// let manifest_list = "{\"weight_map\":{\"a\":\"z.safetensors\",\"b\":\"a.safetensors\",\"c\":\"z.safetensors\"}}"
/// let index_list = @moonsft.ShardIndex::parse(manifest_list) catch {
///   _ => abort("shard index failed")
/// }
/// assert_eq(index_list.shards(), ["a.safetensors", "z.safetensors"])
/// ```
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
