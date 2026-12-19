///|
/// An independently replayable witness. The byte is shared, even for
/// differently sized elements whose start addresses do not coincide.
#derive(Eq, Debug)
pub(all) struct Witness {
  left : Array[Int64]
  right : Array[Int64]
  byte : BigInt
}

///|
/// Only Disjoint certifies absence of overlap. Unknown is never a safe pass.
#derive(Eq, Debug)
pub(all) enum Verdict {
  Disjoint
  Overlap(Witness)
  Unknown
}

///|
/// One pending rectangular subview. The anchor always minimizes the address.
priv struct Block {
  anchor : Array[Int64]
  counts : Array[Int64]
  low : BigInt
  high : BigInt
  split_axis : Int32
  reach : BigInt
}

///|
fn block(
  v : View,
  anchor : Array[Int64],
  counts : Array[Int64],
  low : BigInt,
) -> Block {
  let mut high = low + wide(v.width)
  let mut reach = 0N
  let mut split_axis = -1
  for k, count in counts {
    let extent = wide(v.steps[k]).abs() * wide(count - 1)
    high = high + extent
    if extent > reach {
      reach = extent
      split_axis = k
    }
  }
  { anchor, counts, low, high, split_axis, reach, }
}

///|
fn root_block(v : View, s : Span) -> Block {
  let anchor = Array::make(v.dims.length(), 0L)
  for i, step in v.steps {
    if step < 0 {
      anchor[i] = v.dims[i] - 1
    }
  }
  block(v, anchor, v.dims, s.start)
}

///|
fn Block::halves(self : Block, v : View) -> (Block, Block) {
  let k = self.split_axis
  let cut = self.counts[k] / 2
  let a = self.counts.copy()
  let b = self.counts.copy()
  a[k] = cut
  b[k] = b[k] - cut
  let other = self.anchor.copy()
  let step = v.steps[k]
  other[k] = other[k] + (if step < 0 { -cut } else { cut })
  let start = self.low + wide(cut) * wide(step).abs()
  (block(v, self.anchor, a, self.low), block(v, other, b, start))
}

///|
/// Compare two views of the same underlying storage. Each budget unit
/// visits one block pair. No physical memory is accessed.
pub fn overlap(left : View, right : View, budget~ : Int32 = 16384) -> Verdict {
  guard left.span() is Some(a) else { return Disjoint }
  guard right.span() is Some(b) else { return Disjoint }
  let pending = [(root_block(left, a), root_block(right, b))]
  search(left, right, pending, budget, full_views=true)
}

///|
fn search(
  left : View,
  right : View,
  pending : Array[(Block, Block)],
  budget : Int32,
  full_views~ : Bool = false,
) -> Verdict {
  let mut remaining = budget
  let modulus = shared_step(left, right)
  while pending.length() > 0 {
    if remaining <= 0 {
      return Unknown
    }
    remaining = remaining - 1
    let (x, y) = pending.pop().unwrap()
    if x.high <= y.low || y.high <= x.low {
      continue
    }
    if incompatible_offsets(
        x.low - y.low,
        wide(left.width),
        wide(right.width),
        modulus,
      ) {
      continue
    }
    if x.low + wide(left.width) > y.low && y.low + wide(right.width) > x.low {
      let byte = if x.low > y.low { x.low } else { y.low }
      return Overlap({ left: x.anchor, right: y.anchor, byte, })
    }
    // The row representation describes whole views, never an internal
    // subproblem. Try it once, after the inexpensive root checks.
    if full_views && remaining == budget - 1 {
      if row_overlap(left, x, right, y) is Some(result) {
        return result
      }
    }
    // At this point at least one block has a nonzero reach. Repeated
    // addresses along broadcast axes never need a separate branch.
    if x.reach >= y.reach {
      let (p, q) = x.halves(left)
      pending.push((q, y))
      pending.push((p, y))
    } else {
      let (p, q) = y.halves(right)
      pending.push((x, q))
      pending.push((x, p))
    }
  }
  Disjoint
}
