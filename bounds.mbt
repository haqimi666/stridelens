///|
/// Half-open byte range [start, end_exclusive).
#derive(Eq, Debug)
pub(all) struct Span {
  start : BigInt
  end_exclusive : BigInt
}

///|
fn wide(n : Int64) -> BigInt {
  @bigint.BigInt::from_int64(n)
}

///|
/// An empty view touches no bytes. The hull may contain gaps.
pub fn View::span(self : View) -> Span? {
  let mut lo = wide(self.origin)
  let mut hi = lo + wide(self.width)
  for i, n in self.dims {
    if n == 0 {
      return None
    }
    let delta = wide(n - 1) * wide(self.steps[i])
    if delta < 0N {
      lo = lo + delta
    } else {
      hi = hi + delta
    }
  }
  Some({ start: lo, end_exclusive: hi, })
}

///|
/// Convert one logical coordinate to the exact interval it occupies.
pub fn View::at(self : View, index : Array[Int64]) -> Result[Span, LayoutError] {
  if index.length() != self.dims.length() {
    return Err({ message: "coordinate rank mismatch", })
  }
  let mut a = wide(self.origin)
  for i, x in index {
    if x < 0 || x >= self.dims[i] {
      return Err({ message: "index outside axis \{i}", })
    }
    a = a + wide(x) * wide(self.steps[i])
  }
  Ok({ start: a, end_exclusive: a + wide(self.width), })
}

///|
/// On failure return a logical coordinate touching a byte outside [0, capacity).
pub fn View::violation(
  self : View,
  capacity : Int64,
) -> Result[Array[Int64]?, LayoutError] {
  if capacity < 0 {
    return Err({ message: "negative capacity", })
  }
  guard self.span() is Some(s) else { return Ok(None) }
  let below = s.start < 0N
  if !below && s.end_exclusive <= wide(capacity) {
    return Ok(None)
  }
  let index = Array::make(self.dims.length(), 0L)
  for k, stride in self.steps {
    if (below && stride < 0) || (!below && stride > 0) {
      index[k] = self.dims[k] - 1
    }
  }
  Ok(Some(index))
}
