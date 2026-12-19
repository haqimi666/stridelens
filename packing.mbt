///|
/// A sufficient certificate for non-overlapping layouts, independent of axis
/// order and sign. Irregular says that this fast path did not decide.
#derive(Eq, Debug)
pub(all) enum Packing {
  Empty
  Dense
  Padded
  Irregular
}

///|
/// Sort the active axes by absolute stride. Each new slab must start beyond
/// the entire previous slab. A gap can never be filled by a subsequent axis
/// under this condition, so Padded is a certificate as well.
pub fn View::packing(self : View) -> Packing {
  let axes : Array[(BigInt, Int64)] = []
  for k, extent in self.dims {
    if extent == 0 {
      return Empty
    }
    if extent > 1 {
      axes.push((wide(self.steps[k]).abs(), extent))
    }
  }
  axes.sort_by(fn(a, b) { a.0.compare(b.0) })
  let mut span = wide(self.width)
  let mut padded = false
  for axis in axes {
    let (step, n) = axis
    if step < span {
      return Irregular
    }
    if step > span {
      padded = true
    }
    span = span + step * wide(n - 1)
  }
  if padded {
    Padded
  } else {
    Dense
  }
}
