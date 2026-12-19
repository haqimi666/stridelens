///|
test "MoonVec: one buffer, disjoint lanes, then a backwards overlapping slice" {
  let src = @vec.zeros([8], dtype=@vec.F32)
  let a = @vec.slice(src, [@vec.span(0, 8, step=2)])
  let b = @vec.slice(src, [@vec.span(1, 8, step=2)])
  let c = @vec.slice(src, [@vec.span(6, 1, step=-2)])
  assert_true(physical_equal(a.buffer(), b.buffer()))
  assert_true(physical_equal(a.buffer(), c.buffer()))
  let n = src.buffer().byte_len().to_int64()
  let x = from_moonvec(a).unwrap()
  let y = from_moonvec(b).unwrap()
  let z = from_moonvec(c).unwrap()
  assert_eq(x.describe(), "4:8:0:4")
  assert_eq(y.describe(), "4:8:4:4")
  assert_eq(z.describe(), "3:-8:24:4")
  let reads : @sl.Binding = { name: "even", access: Read, view: x, }
  let write : @sl.Binding = { name: "odd", access: Write, view: y, }
  assert_eq(@sl.inspect_buffer(n, [reads, write]).unwrap().decision, Clear)
  let r = @sl.inspect_buffer(n, [
    reads,
    write,
    { name: "back", access: Write, view: z, },
  ]).unwrap()
  guard r.findings is [SharedByte("even", "back", w)] else {
    fail("only even and back intersect")
  }
  assert_eq(w.byte, 8N)
  assert_eq(w.left, [1L])
  assert_eq(w.right, [2L])
}

///|
test "MoonVec: zero-stride broadcasts are fine as inputs" {
  let src = @vec.zeros([1, 3], dtype=@vec.F32)
  let v = from_moonvec(@vec.broadcast_to(src, [2, 3])).unwrap()
  let read : @sl.Binding = { name: "features", access: Read, view: v, }
  assert_eq(@sl.inspect_buffer(12, [read]).unwrap().decision, Clear)
  let r = @sl.inspect_buffer(12, [{ ..read, access: Write, }]).unwrap()
  guard r.findings is [InternalOverlap("features", w)] else {
    fail("shared rows")
  }
  assert_eq(w.byte, 0N)
}

///|
test "MoonTile: distinct starting offsets can still share a byte" {
  let layout = @tile.mode(size=4, stride=3)
  assert_true(@tile.verify_bijective(layout))
  let bytes = from_moontile(layout, unit_bytes=1, width=4).unwrap()
  guard bytes.internal() is Overlap(w) else { fail("expected one common byte") }
  assert_eq(w.byte, 3N)
  let elements = from_moontile(layout, unit_bytes=4, width=4).unwrap()
  assert_eq(elements.internal(), Disjoint)
  guard from_moontile(layout, unit_bytes=0, width=4) is Err(_) else {
    fail("invalid unit")
  }
}

///|
test "MoonTile: nested affine coordinates preserve axis order" {
  let layout : @tile.Layout = Tuple([
    Mode(2, 12),
    Tuple([Mode(2, 4), Mode(3, 1)]),
  ])
  let v = from_moontile(layout, unit_bytes=2, width=2, offset=10).unwrap()
  let pos = layout.offset([1, 1, 2])
  assert_eq(pos, 18)
  assert_eq(v.at([1, 1, 2]).unwrap().start, 46N)
  assert_eq(v.violation(48).unwrap(), None)
}

///|
test "MoonGGML: two true aliases have different byte overlap results" {
  let base = @gg.Tensor::from_f32(ne=[8], data=Array::make(8, 0.0F))
  let a = base.slice_view(starts=[0], sizes=[4], steps=[2])
  let b = base.slice_view(starts=[1], sizes=[4], steps=[2])
  let c = base.slice_view(starts=[2], sizes=[3], steps=[2])
  assert_true(a.aliases(b) && a.aliases(c))
  let capacity = a.storage().unwrap().byte_len().to_int64()
  assert_eq(capacity, 32L)
  assert_eq(a.byte_len(), 16)
  let x = from_moonggml(a).unwrap()
  let y = from_moonggml(b).unwrap()
  let z = from_moonggml(c).unwrap()
  assert_eq(@sl.overlap(x, y), Disjoint)
  guard @sl.overlap(x, z) is Overlap(w) else { fail("shared element") }
  assert_eq(w.byte, 8N)
  let r = @sl.inspect_buffer(capacity, [
    { name: "x", access: Read, view: x, },
    { name: "y", access: Write, view: y, },
    { name: "z", access: Read, view: z, },
  ]).unwrap()
  assert_eq(r.decision, Clear)
}

///|
test "MoonGGML: Q4_0 has blocks, not eighteen-byte scalar elements" {
  let t = @gg.Tensor::new(dtype=@gg.Q4_0, ne=[64, 2])
  let v = from_moonggml(t).unwrap()
  assert_eq(v.describe(), "2,2:18,36:0:18")
  assert_eq(v.span().unwrap().end_exclusive, 72N)
  assert_eq(v.violation(t.byte_len().to_int64()).unwrap(), None)
  let tr = t.transpose_view()
  guard from_moonggml(tr) is Err(_) else { fail("ambiguous packed layout") }
}
