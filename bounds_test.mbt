///|
test "negative stride and exact end at capacity" {
  let a = @stridelens.view([3, 2], [-8, 4], offset=16, width=4).unwrap()
  assert_eq(a.span(), Some({ start: 0N, end_exclusive: 24N, }))
  assert_eq(a.violation(24).unwrap(), None)
  assert_eq(a.violation(23).unwrap(), Some([0, 1]))
  assert_eq(a.at([2, 1]).unwrap(), { start: 4N, end_exclusive: 8N, })
  guard a.at([3, 1]) is Err(_) else { fail("axis bound") }
  guard a.at([0]) is Err(_) else { fail("rank bound") }
}

///|
test "underflow cannot be hidden by a large capacity" {
  let a = @stridelens.view([3], [-3], offset=5, width=2).unwrap()
  assert_eq(a.violation(99).unwrap(), Some([2]))
  assert_eq(a.at([2]).unwrap().start, -1N)
  guard a.violation(-1) is Err(_) else { fail("negative capacity") }
}

///|
test "huge address, empty and scalar" {
  let a = @stridelens.view([3], [9223372036854775807L], width=8).unwrap()
  assert_eq(a.span().unwrap().end_exclusive, 18446744073709551622N)
  assert_eq(
    @stridelens.view([0], [-1], offset=10).unwrap().violation(0).unwrap(),
    None,
  )
  assert_eq(
    @stridelens.view([], [], width=4).unwrap().violation(3).unwrap(),
    Some([]),
  )
}
