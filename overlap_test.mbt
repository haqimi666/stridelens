///|
test "mixed widths overlap on one byte, endpoints do not" {
  let a = @stridelens.view([4], [8], width=4).unwrap()
  let b = @stridelens.view([], [], offset=19, width=2).unwrap()
  guard @stridelens.overlap(a, b) is Overlap(w) else {
    fail("missing partial alias")
  }
  assert_eq(w.left, [2])
  assert_eq(w.right, [])
  assert_eq(w.byte, 19N)
  assert_eq(
    @stridelens.overlap(a, @stridelens.view([], [], offset=20).unwrap()),
    Disjoint,
  )
}

///|
test "interleaved strided ranges can be disjoint" {
  let a = @stridelens.view([8], [4], width=2).unwrap()
  let b = @stridelens.view([8], [4], width=2, offset=2).unwrap()
  assert_eq(@stridelens.overlap(a, b), Disjoint)
  assert_eq(@stridelens.overlap(a, b, budget=0), Unknown)
}

///|
test "negative strides and broadcast keep original logical coordinates" {
  let a = @stridelens.view([8], [-2], offset=14).unwrap()
  let b = @stridelens.view([2000000000], [0], offset=12).unwrap()
  guard @stridelens.overlap(a, b) is Overlap(w) else { fail("missing alias") }
  assert_eq(w.left, [1])
  assert_eq(w.right, [0])
  assert_eq(w.byte, 12N)
  assert_eq(
    @stridelens.overlap(b, @stridelens.view([0], [0]).unwrap()),
    Disjoint,
  )
}
