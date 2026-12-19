///|
test "certify a large transposed dense view without enumeration" {
  let a = @stridelens.view(
    [1000000000L, 1, 2000000000L],
    [-4, 0, 4000000000L],
    width=4,
  ).unwrap()
  assert_eq(a.packing(), Dense)
  assert_eq(a.internal(budget=1), Disjoint)
  assert_eq(@stridelens.view([0], [0]).unwrap().packing(), Empty)
  assert_eq(@stridelens.view([], []).unwrap().packing(), Dense)
  assert_eq(
    @stridelens.view([8, 8], [64, 4], width=4).unwrap().packing(),
    Padded,
  )
}

///|
test "a failed certificate is inconclusive, even if the hulls overlap" {
  let v = @stridelens.view([3, 2], [4, 6], width=2).unwrap()
  assert_eq(v.packing(), Irregular)
  assert_eq(v.internal(), Disjoint)
  assert_eq(v.internal(budget=1), Unknown)
}
