///|
fn shared_step(left : View, right : View) -> BigInt {
  let mut g = 0N
  for v in [left, right] {
    for i, step in v.steps {
      if v.dims[i] <= 1 {
        continue
      }
      let mut b = wide(step).abs()
      while b != 0N {
        let t = g % b
        g = b
        b = t
      }
      if g == 1N {
        return g
      }
    }
  }
  g
}

///|
/// If two bytes coincide, the difference of element starts must fall in
/// [1 - left_width, right_width - 1]. Every start difference is congruent
/// to delta modulo g. Test the closest nonnegative and negative residues.
fn incompatible_offsets(
  delta : BigInt,
  left_width : BigInt,
  right_width : BigInt,
  g : BigInt,
) -> Bool {
  if g <= 1N {
    return false
  }
  let r = (delta % g + g) % g
  r >= right_width && g - r >= left_width
}
