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

## Set a work limit

The search discards separated blocks and incompatible byte lanes. If the active strides have common divisor g, every difference between element starts has the same residue modulo g. A collision requires one such difference in the range from `1 - left_width` through `right_width - 1`, inclusive. The remaining search splits blocks along the axis with the largest byte reach.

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

The default budget is 16,384 work units. Each search visit counts one block pair. The internal check also counts its initial subdivisions. It can take many visits to separate sparse interleaved views. The budget limits visits, not elapsed time, memory or input rank. There is no guarantee of a decision for every layout under a fixed budget.
