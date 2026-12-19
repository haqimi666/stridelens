///|
/// Each row is a contiguous interval, with at most one outer stride
/// crossing gaps. Axes are kept in ascending order of byte stride.
priv struct Rows {
  axes : Array[(BigInt, Int32)]
  count : BigInt
  pitch : BigInt
  width : BigInt
}

///|
/// Ignore broadcast axes and singletons: they add no distinct addresses.
/// A reversed axis starts at the root block's minimum-address anchor.
fn rows(v : View) -> Rows? {
  let axes = []
  for i, step in v.steps {
    if v.dims[i] > 1 && step != 0 {
      axes.push((wide(step).abs(), i))
    }
  }
  axes.sort_by(fn(a, b) { a.0.compare(b.0) })
  let mut width = wide(v.width)
  for k, axis in axes {
    let (step, i) = axis
    let count = wide(v.dims[i])
    if step == width {
      width = width * count
    } else if step > width && k == axes.length() - 1 {
      return Some({ axes, count, pitch: step, width, })
    } else {
      return None
    }
  }
  Some({ axes, count: 1N, pitch: width, width, })
}

///|
/// Undo the outer pitch before decoding inner coordinates. Padding need
/// not be an integer multiple of the pixel width.
fn Rows::coordinate(
  self : Rows,
  v : View,
  root : Block,
  byte : BigInt,
) -> Array[Int64] {
  let index = root.anchor.copy()
  let mut d = byte - root.low
  for k = self.axes.length() - 1; k >= 0; k = k - 1 {
    let (step, axis) = self.axes[k]
    let x = (d / step).to_int64()
    d = d % step
    index[axis] = if v.steps[axis] < 0 { index[axis] - x } else { x }
  }
  index
}

///|
/// Sum floor((a*i+b)/m) over 0 <= i < n. Inputs are nonnegative and
/// m is positive. Remove whole multiples, then count the same integer
/// points by columns. The next divisor is the reduced slope, below m.
fn floor_sum(n : BigInt, m : BigInt, a : BigInt, b : BigInt) -> BigInt {
  let mut total = 0N
  for n = n, m = m, a = a, b = b {
    if a >= m {
      total = total + n * (n - 1N) / 2N * (a / m)
    }
    if b >= m {
      total = total + n * (b / m)
    }
    let slope = a % m
    let end = slope * n + b % m
    if end < m {
      return total
    }
    continue end / m, slope, m, end % m
  }
}

///|
/// Detect a residue below band in a prefix. Adding m-band advances the
/// quotient by one on misses only. Called only when 0 < band < m.
fn has_row_hit(
  n : BigInt,
  m : BigInt,
  step : BigInt,
  start : BigInt,
  band : BigInt,
) -> Bool {
  let misses = floor_sum(n, m, step, start + m - band) -
    floor_sum(n, m, step, start)
  misses < n
}

///|
/// Two rows overlap exactly when 0 <= z + i*p - j*q < band.
/// Clip the left row indices to the right view, then locate a feasible
/// left row by binary search on the number of hits in its prefix.
fn common_byte(a : Rows, x : BigInt, b : Rows, y : BigInt) -> BigInt? {
  let p = a.pitch
  let q = b.pitch
  let z = x - y + a.width - 1N
  let band = a.width + b.width - 1N
  let limit = (b.count - 1N) * q + band - 1N
  if z > limit {
    return None
  }
  let first = if z < 0N { (-z + p - 1N) / p } else { 0N }
  let last = @cmp.minimum(a.count - 1N, (limit - z) / p)
  if first > last {
    return None
  }
  let start = z + first * p
  let mut i = first
  if band < q && start % q >= band {
    let mut lo = 1N
    let mut hi = last - first + 1N
    if !has_row_hit(hi, q, p, start, band) {
      return None
    }
    while hi - lo > 1N {
      let mid = (lo + hi) / 2N
      if has_row_hit(mid, q, p, start, band) {
        hi = mid
      } else {
        lo = mid
      }
    }
    i = first + hi - 1N
  }
  let j = @cmp.minimum(b.count - 1N, (z + i * p) / q)
  Some(@cmp.maximum(x + i * p, y + j * q))
}

///|
fn row_overlap(left : View, x : Block, right : View, y : Block) -> Verdict? {
  guard rows(left) is Some(a) else { return None }
  guard rows(right) is Some(b) else { return None }
  guard common_byte(a, x.low, b, y.low) is Some(byte) else {
    return Some(Disjoint)
  }
  Some(
    Overlap({
      left: a.coordinate(left, x, byte),
      right: b.coordinate(right, y, byte),
      byte,
    }),
  )
}
