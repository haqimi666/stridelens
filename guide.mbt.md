# StrideLens library guide

The public package is `haqimi666/stridelens`. In the checkout, run `moon test` to execute the examples below. Use `@stridelens` from a package that imports the library.

## Validate a reversed slice

A coordinate starts at `offset + sum(index[k] * stride[k])`. The end of the element is exclusive. Each axis contributes its smallest offset at one endpoint and its largest at the other. Choosing these endpoints independently gives the exact extrema in one pass over the axes.

```mbt check
///|
test "move the slice so both ends fit" {
  let a = @stridelens.view([3], [-3], offset=5, width=2).unwrap()
  let i = a.violation(8).unwrap().unwrap()
  assert_eq(i, [2L])
  assert_eq(a.at(i).unwrap().start, -1N)
  let b = @stridelens.parse_view("3:-3:6:2").unwrap()
  assert_eq(b.violation(8).unwrap(), None)
}
```

Inputs are signed 64-bit integers. Products, address bounds and element counts are computed using arbitrary-precision integers. An invalid descriptor yields a layout error. Negative offsets are representable so a caller can diagnose a slice extending before the start of a buffer.

## Distinguish broadcast from independent rows

Sorting active axes by absolute stride gives a quick sufficient test. If each new step covers the entire preceding slab, the slabs cannot intersect. The resulting packing is dense or padded. An irregular result means this test did not decide. A zero extent always gives an empty view.

```mbt check
///|
test "replace shared rows with separate writable rows" {
  let src = @stridelens.parse_view("2,3:0,4:0:4").unwrap()
  guard src.internal() is Overlap(w) else { fail("expected a broadcast") }
  assert_true(w.left != w.right)
  assert_eq(w.byte, 0N)
  let dst = @stridelens.parse_view("2,3:12,4:0:4").unwrap()
  assert_eq(dst.violation(24).unwrap(), None)
  assert_eq(dst.internal(), Disjoint)
}
```

## Replay a mixed-width witness

Compare views only after placing both offsets relative to a common base. A shared byte must be inside both element intervals. Merely comparing the two start addresses misses partial collisions.

```mbt check
///|
test "a scalar moves one byte into the gap" {
  let a = @stridelens.parse_view("4:8:0:4").unwrap()
  let b = @stridelens.parse_view("::19:2").unwrap()
  guard @stridelens.overlap(a, b) is Overlap(w) else { fail("missing overlap") }
  assert_eq(w.byte, 19N)
  for s in [a.at(w.left).unwrap(), b.at(w.right).unwrap()] {
    assert_true(s.start <= w.byte && w.byte < s.end_exclusive)
  }
  let c = @stridelens.parse_view("::20:2").unwrap()
  assert_eq(@stridelens.overlap(a, c), Disjoint)
}
```

## Checking an unordered phase

Use one binding per named view in a shared allocation. Here one channel is read twice and the other is written independently. Sliding the destination by one byte makes it overlap both readers.

```mbt check
///|
test "stereo output may reuse padding between samples" {
  let a = @stridelens.parse_view("4:4:0:2").unwrap()
  let left : @stridelens.Binding = { name: "left", access: Read, view: a, }
  let meter : @stridelens.Binding = { ..left, name: "meter", }
  let right : @stridelens.Binding = {
    name: "right",
    access: Write,
    view: @stridelens.parse_view("4:4:2:2").unwrap(),
  }
  let ok = @stridelens.inspect_buffer(16, [left, meter, right]).unwrap()
  assert_eq(ok.decision, Clear)
  assert_eq(ok.pairs_checked, 2)
  let shifted = { ..right, view: @stridelens.parse_view("4:4:1:2").unwrap(), }
  let bad = @stridelens.inspect_buffer(16, [left, meter, shifted]).unwrap()
  assert_eq(bad.decision, Conflict)
  assert_eq(bad.findings.length(), 2)
}
```

The checker scans views in order of their lowest occupied byte. It retires expired intervals and skips reader pairs. For intersecting spans with a writer, it checks actual byte overlap. Within each finding, the names and coordinates follow input order. Out-of-bounds views participate in the comparisons.

`max_pairs` limits the number of candidate pairs to 4,096 by default. `PairLimit` means some pairs remain unchecked. `Unresolved` identifies an individual check that ran out of budget. Either yields `Inconclusive` unless a known conflict takes precedence. Both limits accept zero.

## Comparing two cropped images

When all active inner axes form a contiguous run and only the outer axis can introduce a gap, two views reduce to two sequences of rows. Reversing an axis changes how a coordinate is decoded, but preserves the sequence of byte intervals in increasing address order. Broadcasts add no distinct addresses.

Let the left and right starts be `x + i*p` and `y + j*q`, with row widths `u` and `v`. Two integer intervals share a byte exactly when

```text
0 <= t(i) - j*q < band
t(i) = x - y + u - 1 + i*p
band = u + v - 1
```

For `m` right rows, first restrict `i` to valid left indices with `0 <= t(i) <= (m-1)*q + band - 1`. The best right index for that row is `min(m-1, floor(t(i)/q))`. When `band >= q`, every clipped left row has a match. Otherwise a match requires `t(i) mod q < band`.

For the latter case, the following difference is 1 on a miss and 0 on a hit.

```text
floor((t(i) + q - band) / q) - floor(t(i) / q)
```

[The implementation](rows.mbt) sums this difference over a prefix using integer division with decreasing divisors. Binary search finds the first prefix with a hit. This takes at most logarithmically many prefix queries in the row count. Each query takes logarithmically many arithmetic steps in the pitch, with integer costs depending on bit length. It does not materialize rows. The larger of the two matched starts is a shared byte. Dividing out the pitch before decoding the inner axes handles padding that is not a multiple of the element size.

## Set a work limit

The search discards separated blocks and incompatible byte lanes. If the active strides have common divisor g, every difference between element starts has the same residue modulo g. A collision requires one such difference in the range from `1 - left_width` through `right_width - 1`, inclusive. The row calculation applies only to eligible pairs of complete views. Other unresolved cases split blocks along the axis with the largest byte reach.

For internal checks each split compares its two halves and continues within the larger half. Any collision wholly within the smaller half translates into the larger one. Repeated addresses along zero-stride axes are handled directly.

```mbt check
///|
test "insufficient work is inconclusive" {
  let v = @stridelens.view([2, 2, 2], [6, 10, 16]).unwrap()
  assert_eq(v.internal(budget=1), Unknown)
  guard v.internal() is Overlap(w) else { fail("6 + 10 equals 16") }
  assert_eq(w.byte, 16N)
}
```

The default budget is 16,384 block visits per check. Each visit compares one block pair. Internal checks also count the initial subdivisions. For sparse layouts that return `Unknown`, increase `budget` to explore more blocks.
