///|
test "two cropped images with different row pitches, one root visit" {
  let a = @stridelens.parse_view("20000,32:65536,4:0:4").unwrap()
  let gap = @stridelens.parse_view("20000,32:65537,4:32768:4").unwrap()
  let hit = @stridelens.parse_view("20000,32:65540,4:32768:4").unwrap()
  assert_eq(@stridelens.overlap(a, gap, budget=0), Unknown)
  assert_eq(@stridelens.overlap(a, gap, budget=1), Disjoint)
  assert_eq(@stridelens.overlap(gap, a, budget=1), Disjoint)
  guard @stridelens.overlap(a, hit, budget=1) is Overlap(w) else {
    fail("expected a collision between adjacent rows")
  }
  assert_eq(w.left, [8162L, 0L])
  assert_eq(w.right, [8161L, 31L])
  assert_eq(w.byte, 534904832N)
  assert_eq(a.at(w.left), hit.at(w.right))
}

///|
test "bounded one-row wings touch at most the last byte" {
  let a = @stridelens.view([2, 2], [13, 4], width=4).unwrap()
  let b = @stridelens.view([1], [2], offset=20, width=60).unwrap()
  let c = @stridelens.view([], [], offset=21, width=60).unwrap()
  guard @stridelens.overlap(b, a, budget=1) is Overlap(w) else {
    fail("end cap")
  }
  assert_eq(w.right, [1L, 1L])
  assert_eq(w.byte, 20N)
  assert_eq(@stridelens.overlap(a, c, budget=1), Disjoint)
}

///|
test "unpack a transposed negative pitch and an unaligned last pixel" {
  let v = @stridelens.view([3, 4, 2, 7], [-2, -17, 1, 0], offset=55).unwrap()
  let pixel = @stridelens.view([], [], offset=37).unwrap()
  guard @stridelens.overlap(v, pixel, budget=1) is Overlap(w) else {
    fail("pixel")
  }
  assert_eq(w.left, [1L, 1L, 1L, 0L])
  assert_eq(w.byte, 37N)
  assert_eq(v.at(w.left), pixel.at(w.right))
}

///|
test "exact clipping with nearly 2^63 rows and pitches beyond signed range" {
  let n = 9223372036854775807L
  let a = @stridelens.view([n], [n]).unwrap()
  let b = @stridelens.view([n], [-9223372036854775808L], offset=n - 1).unwrap()
  assert_eq(@stridelens.overlap(a, b, budget=1), Disjoint)
  let c = @stridelens.view([n], [n - 1], offset=n - 2).unwrap()
  guard @stridelens.overlap(a, c, budget=1) is Overlap(w) else {
    fail("far collision")
  }
  assert_eq(w.left, [n - 2])
  assert_eq(w.right, [n - 2])
  assert_eq(a.at(w.left).unwrap().start, w.byte)
  assert_eq(c.at(w.right).unwrap().start, w.byte)
}

///|
test "padded and contiguous rows match independent per-byte enumeration" {
  for p in [4L, 5L, 7L, 8L, 11L, 17L, 23L] {
    for q in [3L, 5L, 6L, 9L, 11L, 13L, 19L, 24L] {
      for offset = -16L; offset <= 19L; offset = offset + 1 {
        let a = sample(4, 2, p, 2, 0, 2)
        let b = sample(3, 3, -q, -1, 2 * q + offset + 2, 1)
        check_pair(a, b, false)
        check_pair(b, a, false)
        assert_true(@stridelens.overlap(a.v, b.v, budget=1) != Unknown)
        assert_true(@stridelens.overlap(b.v, a.v, budget=1) != Unknown)
      }
    }
  }
}
