///|
/// A diagnostic for invalid input, separate from a proven layout conflict.
#derive(Eq, Debug)
pub(all) struct LayoutError {
  message : String
}

///|
/// A view over one byte address space. Construction snapshots caller arrays.
#derive(Debug)
pub struct View {
  priv dims : Array[Int64]
  priv steps : Array[Int64]
  priv origin : Int64
  priv width : Int64
}

///|
/// Supply strides, offset and width in bytes. A scalar has zero axes.
pub fn view(
  shape : Array[Int64],
  strides : Array[Int64],
  offset~ : Int64 = 0,
  width~ : Int64 = 1,
) -> Result[View, LayoutError] {
  if shape.length() != strides.length() {
    return Err({ message: "shape and strides must have the same rank", })
  }
  if width <= 0 {
    return Err({ message: "element width must be positive", })
  }
  for i, size in shape {
    if size < 0 {
      return Err({ message: "negative extent on axis \{i}", })
    }
  }
  Ok({ dims: shape.copy(), steps: strides.copy(), origin: offset, width, })
}

///|
/// Exact count, including zero-sized axes and products above 2^63.
pub fn View::elements(self : View) -> BigInt {
  let mut total = 1N
  for size in self.dims {
    total = total * @bigint.BigInt::from_int64(size)
  }
  total
}
