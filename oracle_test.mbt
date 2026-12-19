///|
/// Independent oracle for small ranks. Materialize every (byte, index) pair
/// directly from the input metadata, without using any diagnostic routine.
priv struct Sample {
  v : @stridelens.View
  bytes : Array[(Int64, Array[Int64])]
}

///|
fn sample(
  rows : Int64,
  cols : Int64,
  row : Int64,
  col : Int64,
  offset : Int64,
  width : Int64,
) -> Sample {
  let bytes = []
  for i = 0L; i < rows; i = i + 1 {
    for j = 0L; j < cols; j = j + 1 {
      for t = 0L; t < width; t = t + 1 {
        bytes.push((offset + i * row + j * col + t, [i, j]))
      }
    }
  }
  {
    v: @stridelens.view([rows, cols], [row, col], offset~, width~).unwrap(),
    bytes,
  }
}

///|
fn check_pair(a : Sample, b : Sample, inside : Bool) -> Unit raise {
  let actual = if inside {
    a.v.internal()
  } else {
    @stridelens.overlap(a.v, b.v)
  }
  let mut expected = false
  for x in a.bytes {
    for y in b.bytes {
      if x.0 == y.0 && (!inside || x.1 != y.1) {
        expected = true
      }
    }
  }
  match actual {
    Unknown => fail("small input exceeded budget")
    Disjoint => assert_false(expected)
    Overlap(w) => {
      assert_true(expected)
      if inside {
        assert_true(w.left != w.right)
      }
      // Verify both coordinates against independently materialized addresses.
      assert_true(a.bytes.contains((w.byte.to_int64(), w.left)))
      assert_true(b.bytes.contains((w.byte.to_int64(), w.right)))
    }
  }
}

///|
test "exhaustive byte oracle for 3x2 internal views and bounds" {
  for r = -6L; r <= 6; r = r + 1 {
    for c = -6L; c <= 6; c = c + 1 {
      for size = 1L; size <= 4; size = size + 1 {
        let s = sample(3, 2, r, c, 6, size)
        check_pair(s, s, true)
        let mut bad = false
        for pt in s.bytes {
          if pt.0 < 0 || pt.0 >= 15 {
            bad = true
          }
        }
        match s.v.violation(15).unwrap() {
          None => assert_false(bad)
          Some(coord) => {
            let mut found = false
            for pt in s.bytes {
              if pt.1 == coord && (pt.0 < 0 || pt.0 >= 15) {
                found = true
              }
            }
            assert_true(found && bad)
          }
        }
      }
    }
  }
}

///|
test "ordered view pairs agree with the explicit byte relation" {
  let cases = []
  for row = -4L; row <= 4; row = row + 2 {
    for col = -3L; col <= 3; col = col + 3 {
      for size = 1L; size <= 3; size = size + 1 {
        for offset in [-3L, 0L, 5L] {
          cases.push(sample(2, 2, row, col, offset, size))
        }
      }
    }
  }
  assert_eq(cases.length(), 135)
  for a in cases {
    for b in cases {
      check_pair(a, b, false)
    }
  }
}
