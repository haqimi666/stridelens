///|
test "replay scalars, empty and reversed layouts without precision loss" {
  for
    text in [
      "::19:2", "0,1:0,4:0:4", "3:-3:5:2", "1:-9223372036854775808:9223372036854775807:2",
    ] {
    let v = @stridelens.parse_view(text).unwrap()
    assert_eq(v.describe(), text)
    assert_eq(@stridelens.parse_view(v.describe()).unwrap().span(), v.span())
  }
  assert_eq(
    @stridelens.parse_view("02,3:0,4:00:4").unwrap().describe(),
    "2,3:0,4:0:4",
  )
}

///|
test "reject truncation, empty fields, out-of-range integers and malformed lists" {
  for
    text in [
      "", "1:2:3", "1:2:3:4:5", "1:2:3:", "1,:2:3:4", "1:2,:3:4", "1:2::4", "1::3:4",
      "1:2:3:0", "1:2:3:-", "1:2: 3:4", "-1:2:3:4", "1:2:0x4:4", "1:2:3:1_0", "1:9223372036854775808:0:4",
      "::-9223372036854775809:1",
    ] {
    guard @stridelens.parse_view(text) is Err(_) else {
      fail("unexpectedly accepted \{text}")
    }
  }
}
