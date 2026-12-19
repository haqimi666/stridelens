///|
test "two billion alternating lanes are separable in one block pair" {
  let a = @stridelens.view([2000000000], [8], width=3).unwrap()
  let b = @stridelens.view([2000000000], [-8], offset=15999999995L, width=5).unwrap()
  assert_eq(@stridelens.overlap(a, b, budget=1), Disjoint)
  assert_eq(@stridelens.overlap(b, a, budget=1), Disjoint)
}

///|
test "residue test must not prune a one-byte spill into the next lane" {
  let a = @stridelens.view([5], [8], width=2).unwrap()
  let b = @stridelens.view([5], [8], offset=3, width=6).unwrap()
  guard @stridelens.overlap(a, b) is Overlap(_) else { fail("spill forward") }
  guard @stridelens.overlap(b, a) is Overlap(_) else { fail("spill reverse") }
}

///|
test "minimum signed stride does not overflow on absolute value" {
  let v = @stridelens.view([2], [-9223372036854775808L], offset=0).unwrap()
  let t = @stridelens.view([2], [4], offset=-7).unwrap()
  assert_eq(@stridelens.overlap(v, t, budget=1), Disjoint)
}
