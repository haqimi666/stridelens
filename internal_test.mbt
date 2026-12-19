///|
test "broadcast repeats a byte and a narrow reversed step overlaps partially" {
  let a = @stridelens.view([2, 3], [0, 4], width=4).unwrap()
  guard a.internal() is Overlap(w) else { fail("broadcast") }
  assert_true(w.left != w.right)
  assert_eq(w.byte, 0N)
  let b = @stridelens.view([2], [-3], width=4, offset=3).unwrap()
  guard b.internal() is Overlap(z) else { fail("partial") }
  assert_eq(z.byte, 3N)
}

///|
test "mixed axes collide only after combining three strides" {
  let a = @stridelens.view([2, 2, 2], [6, 10, 16]).unwrap()
  guard a.internal() is Overlap(w) else { fail("mixed axes") }
  assert_true(w.left != w.right)
  assert_eq(w.byte, 16N)
  assert_eq(a.at(w.left), a.at(w.right))
  assert_eq(a.internal(budget=1), Unknown)
}

///|
test "transposed, padded and empty views are safe" {
  assert_eq(
    @stridelens.view([3, 2], [2, 10], width=2).unwrap().internal(),
    Disjoint,
  )
  assert_eq(@stridelens.view([2, 0], [0, 0]).unwrap().internal(), Disjoint)
  assert_eq(@stridelens.view([], []).unwrap().internal(), Disjoint)
}
