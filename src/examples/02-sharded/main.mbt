///|
fn main {
  let manifest =
    #|{
    #|  "metadata": { "total_size": 4096 },
    #|  "weight_map": {
    #|    "tok_embeddings.weight": "model-00001-of-00002.safetensors",
    #|    "output.weight": "model-00002-of-00002.safetensors"
    #|  }
    #|}
  let idx = @moonsft.ShardIndex::parse(manifest) catch {
    _ => abort("shard index failed")
  }
  let head = idx.shard_of("output.weight").unwrap()
  println("moonsft 02-sharded: shards=\{idx.shards().length()} head=\{head}")
}
