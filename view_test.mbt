///|
test "reject a negative dimension even after an empty axis" {
  guard @stridelens.view([0, -1], [4, 8]) is Err(_) else {
    fail("negative dimension")
  }
  guard @stridelens.view([3], []) is Err(_) else { fail("rank mismatch") }
  guard @stridelens.view([], [], width=0) is Err(_) else { fail("zero width") }
}

///|
test "snapshots, scalars, empty views and exact counts" {
  let shape : Array[Int64] = [4294967296L, 4294967296L]
  let v = @stridelens.view(shape, [2, 4]).unwrap()
  shape[0] = 0
  assert_eq(v.elements(), 18446744073709551616N)
  assert_eq(@stridelens.view([], []).unwrap().elements(), 1N)
  assert_eq(@stridelens.view(shape, [1, 2]).unwrap().elements(), 0N)
}
