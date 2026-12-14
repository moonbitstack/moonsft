///|
fn main {
  let raw = @moonsft.serialize(
    [
      (
        "weight",
        {
          dtype: F32,
          shape: [2],
          data: b"\x00\x00\x80\x3f\x00\x00\x00\x40"[:],
        },
      ),
    ],
    metadata={ "format": "pt" },
  ) catch {
    _ => abort("serialize failed")
  }
  let parsed = @moonsft.SafeTensors::deserialize(raw[:]) catch {
    _ => abort("deserialize failed")
  }
  let w = parsed.get("weight").unwrap()
  println(
    "moonsft 01-basic: tensors=\{parsed.length()} bytes=\{w.data.length()}",
  )
}
