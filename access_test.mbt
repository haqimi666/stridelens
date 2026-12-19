///|
fn use_view(
  name : String,
  access : @stridelens.Access,
  spec : String,
) -> @stridelens.Binding {
  { name, access, view: @stridelens.parse_view(spec).unwrap(), }
}

///|
test "interleaved stereo channels permit separate output and repeated input" {
  let left = use_view("left", Read, "4:4:0:2")
  let monitor = use_view("monitor", Read, "4:-4:12:2")
  let right = use_view("right", ReadWrite, "4:4:2:2")
  let r = @stridelens.inspect_buffer(16, [left, monitor, right]).unwrap()
  assert_eq(r.decision, Clear)
  assert_eq(r.findings, [])
  assert_eq(r.pairs_checked, 2)
  let shifted = use_view("shifted", Write, "4:4:1:2")
  let u = @stridelens.inspect_buffer(16, [shifted, left, monitor]).unwrap()
  assert_eq(u.decision, Conflict)
  assert_eq(u.findings.length(), 2)
  for f in u.findings {
    guard f is SharedByte("shifted", name, w) else {
      fail("unexpected finding")
    }
    assert_eq(w.byte, 1N)
    assert_eq(w.left, [0L])
    assert_eq(w.right, if name == "monitor" { [3L] } else { [0L] })
  }
}

///|
test "read-only broadcasts, output aliases, empty views and bounds" {
  let a = use_view("broadcast", Read, "4:0:0:4")
  let empty = use_view("empty", Write, "0:3:-1:1")
  let bad = use_view("bad", Read, "3:-3:5:2")
  let r = @stridelens.inspect_buffer(8, [a, empty, bad]).unwrap()
  assert_eq(r.pairs_checked, 0)
  guard r.findings is [OutOfBounds("bad", idx, span)] else {
    fail("missing bad read")
  }
  assert_eq(idx, [2L])
  assert_eq(span.start, -1N)
  let s = @stridelens.inspect_buffer(8, [{ ..a, access: Write, }, empty]).unwrap()
  guard s.findings is [InternalOverlap("broadcast", w)] else {
    fail("broadcast write")
  }
  assert_true(w.left != w.right)
  assert_eq(w.byte, 0N)
  assert_eq(@stridelens.inspect_buffer(0, []).unwrap().decision, Clear)
}

///|
test "unknown and pair limits never certify safety, conflict takes precedence" {
  let x = use_view("in", Read, "3:8:0:4")
  let y = use_view("out", Write, "3:8:4:4")
  let z = use_view("other", Write, "::3:2")
  let none = @stridelens.inspect_buffer(24, [x, y], budget=0).unwrap()
  assert_eq(none.decision, Inconclusive)
  assert_eq(none.findings, [Unresolved("out", "out"), Unresolved("in", "out")])
  let zero = @stridelens.inspect_buffer(24, [x, y], max_pairs=0).unwrap()
  assert_eq(zero.decision, Inconclusive)
  assert_eq(zero.findings, [PairLimit])
  assert_eq(
    @stridelens.inspect_buffer(24, [x, y], max_pairs=1).unwrap().decision,
    Clear,
  )
  let one = @stridelens.inspect_buffer(24, [x, y, z], max_pairs=1).unwrap()
  assert_eq(one.decision, Conflict)
  assert_eq(one.pairs_checked, 1)
  guard one.findings is [SharedByte("in", "other", _), PairLimit] else {
    fail("partial report")
  }
}

///|
test "reject ambiguous names and invalid limits" {
  let a = use_view("a", Read, "::0:1")
  guard @stridelens.inspect_buffer(8, [a, a]) is Err(_) else {
    fail("duplicate name")
  }
  guard @stridelens.inspect_buffer(8, [{ ..a, name: "   ", }]) is Err(_) else {
    fail("blank name")
  }
  guard @stridelens.inspect_buffer(-1, []) is Err(_) else {
    fail("negative capacity")
  }
  guard @stridelens.inspect_buffer(8, [a], budget=-1) is Err(_) else {
    fail("budget")
  }
  guard @stridelens.inspect_buffer(8, [a], max_pairs=-1) is Err(_) else {
    fail("pair limit")
  }
}

///|
test "skip expired readers, adjacent slabs and large read-only groups" {
  let views : Array[@stridelens.Binding] = []
  let read = @stridelens.view([], [], width=4).unwrap()
  for i in 0..<5000 {
    views.push({ name: i.to_string(), access: Read, view: read, })
  }
  views.push(use_view("adjacent", Write, "::4:4"))
  let report = @stridelens.inspect_buffer(8, views, max_pairs=0).unwrap()
  assert_eq(report.pairs_checked, 0)
  assert_eq(report.decision, Clear)
}
