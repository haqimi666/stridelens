///|
/// Look for two *different* logical coordinates sharing a byte.
/// Distinct elements may overlap even when neither starts at the same byte.
pub fn View::internal(self : View, budget~ : Int32 = 16384) -> Verdict {
  guard self.span() is Some(s) else { return Disjoint }
  if budget <= 0 {
    return Unknown
  }
  if self.packing() != Irregular {
    return Disjoint
  }
  let mut part = root_block(self, s)
  for axis, step in self.steps {
    if self.dims[axis] > 1 && wide(step).abs() < wide(self.width) {
      let other = part.anchor.copy()
      other[axis] = if step < 0 { other[axis] - 1 } else { other[axis] + 1 }
      return Overlap({
        left: part.anchor,
        right: other,
        byte: part.low + wide(step).abs(),
      })
    }
  }
  let pending = []
  let mut remaining = budget
  // A pair is either in different halves or internal to one half.
  // The smaller half is a translated subset of the larger, so any
  // internal collision there also occurs in the larger half.
  while part.split_axis >= 0 {
    if remaining <= 0 {
      return Unknown
    }
    remaining = remaining - 1
    let (a, b) = part.halves(self)
    if a.high > b.low {
      pending.push((a, b))
    }
    part = b
  }
  search(self, self, pending, remaining)
}
