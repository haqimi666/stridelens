///|
/// Widen Int32 metadata before converting element strides to bytes.
fn widen(xs : Array[Int32]) -> Array[Int64] {
  xs.map(v => v.to_int64())
}

///|
/// Offsets are relative to the start of the MoonVec buffer.
pub fn from_moonvec(a : @vec.NDArray) -> Result[@sl.View, @sl.LayoutError] {
  let w = a.dtype().item_size().to_int64()
  @sl.view(
    widen(a.shape()),
    widen(a.strides()).map(s => s * w),
    offset=a.offset().to_int64() * w,
    width=w,
  )
}

///|
/// An affine layout's stride unit may differ from the access width.
pub fn from_moontile(
  layout : @tile.Layout,
  unit_bytes~ : Int32,
  width~ : Int64,
  offset~ : Int64 = 0,
) -> Result[@sl.View, @sl.LayoutError] {
  if unit_bytes <= 0 {
    return Err({ message: "unit_bytes must be positive", })
  }
  @sl.view(
    widen(layout.shape()),
    widen(layout.strides()).map(s => s * unit_bytes.to_int64()),
    offset~,
    width~,
  )
}

///|
/// nb() is in bytes. For packed tensors the first coordinate counts blocks.
pub fn from_moonggml(t : @gg.Tensor) -> Result[@sl.View, @sl.LayoutError] {
  let shape = t.ne()
  let width = t.dtype().block_bytes()
  if t.is_quantized() {
    let block = t.dtype().block_size()
    if shape.is_empty() ||
      block <= 0 ||
      shape[0] % block != 0 ||
      !t.is_contiguous() {
      return Err({ message: "need complete contiguous quantization blocks", })
    }
    shape[0] = shape[0] / block
  }
  @sl.view(
    widen(shape),
    widen(t.nb()),
    offset=t.byte_offset().to_int64(),
    width=width.to_int64(),
  )
}
