///|
/// A zero-copy view of a single tensor stored inside a Safetensors container.
pub(all) struct TensorView {
  /// Scalar element type of the tensor.
  dtype : DType
  /// Dimensions in row-major order; an empty shape is a scalar.
  shape : Array[Int32]
  /// Slice of the original container buffer, with no bytes copied.
  data : BytesView
}

///|
/// Compute the element count of this tensor view with 64-bit overflow checking.
pub fn TensorView::numel(self : TensorView) -> Int64 raise SftError {
  checked_numel(self.shape[:])
}

///|
/// Tensor descriptor parsed lazily from a Safetensors header without reading payload bytes.
#derive(Eq, @debug.Debug)
pub(all) struct TensorMeta {
  /// Scalar element data type.
  dtype : DType
  /// Dimensions in row-major order.
  shape : Array[Int32]
  /// Byte offset relative to the start of the data section (64-bit).
  start : Int64
  /// Exclusive byte offset relative to the start of the data section (64-bit).
  end : Int64
}

///|
/// A parsed Safetensors container holding optional string metadata and named tensors.
///
/// Tensor data is exposed as zero-copy `TensorView` slices into the buffer that
/// was passed to `SafeTensors::deserialize`.
pub struct SafeTensors {
  /// String entries from the optional `__metadata__` header object.
  metadata : Map[String, String]
  /// Tensors by name, in ascending byte-offset order.
  tensors : Map[String, TensorView]
  /// Tensor names in ascending byte-offset order.
  names : Array[String]
}

///|
/// Return the number of tensors in this container.
pub fn SafeTensors::length(self : SafeTensors) -> Int32 {
  self.names.length()
}

///|
/// Return a copy of the tensor names in ascending byte-offset order.
pub fn SafeTensors::names(self : SafeTensors) -> Array[String] {
  self.names.copy()
}

///|
/// Return a copy of the optional `__metadata__` string map.
pub fn SafeTensors::metadata(self : SafeTensors) -> Map[String, String] {
  self.metadata.copy()
}

///|
/// Look up a tensor by name, returning `None` when it is absent.
///
/// ```mbt nocheck
/// let raw_lookup = @moonsft.serialize(
///   [("w", { dtype: @moonsft.DType::U8, shape: [2], data: b"\x01\x02"[:] })],
/// ) catch {
///   _ => abort("serialize failed")
/// }
/// let parsed_lookup = @moonsft.SafeTensors::deserialize(raw_lookup[:]) catch {
///   _ => abort("deserialize failed")
/// }
/// let found_view = parsed_lookup.get("w").unwrap()
/// assert_eq(found_view.shape, [2])
/// assert_eq(found_view.data.length(), 2)
/// assert_eq(parsed_lookup.get("missing") is None, true)
/// ```
pub fn SafeTensors::get(self : SafeTensors, name : String) -> TensorView? {
  self.tensors.get(name)
}

///|
/// Index lookup returning the tensor view for `name`, or `None` when absent.
#alias("_[_]")
pub fn SafeTensors::at(self : SafeTensors, name : String) -> TensorView? {
  self.tensors.get(name)
}

///|
/// Return `true` when this container stores a tensor named `name`.
pub fn SafeTensors::contains(self : SafeTensors, name : String) -> Bool {
  self.tensors.contains(name)
}

///|
/// Iterate `(name, view)` pairs in ascending byte-offset order.
pub fn SafeTensors::iter2(self : SafeTensors) -> Iter2[String, TensorView] {
  let mut idx = 0
  Iter2(
    Iter(
      fn() {
        if idx < self.names.length() {
          let nm = self.names[idx]
          idx += 1
          match self.tensors.get(nm) {
            Some(v) => Some((nm, v))
            None => None
          }
        } else {
          None
        }
      },
      size_hint=self.names.length(),
    ),
  )
}
