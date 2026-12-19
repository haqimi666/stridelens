///|
/// Four 8-byte records, each with an I32 reading and a one-byte flag.
/// A proposed two-byte field crosses both at offset 3 and fits at 5.
test "check a proposed MoonTile field against real MoonGGML and MoonVec inputs" {
  let bytes : FixedArray[Byte] = FixedArray::make(32, b'\x00')
  let host = @gg.Tensor::of_image(dtype=@gg.I32, ne=[8], image=bytes)
  let readings = host.slice_view(starts=[0], sizes=[4], steps=[2])
  let backing = @vec.Buffer::from_mut_byte_slice(
    @slice.MutByteSlice::of(bytes),
    dtype=@vec.U8,
  )
  let flags = @vec.NDArray::new(
    buffer=backing,
    shape=[4],
    strides=[8],
    offset=4,
  )
  // Check the backing store itself, not just equal descriptor strings.
  flags.set_at([0], @vec.Unsigned(42UL))
  assert_eq(readings.image()[4], b'\x2a')
  bytes[12] = b'\x07'
  assert_eq(flags.at([1]).to_int64(), 7L)
  let x : @sl.Binding = {
    name: "reading",
    access: Read,
    view: from_moonggml(readings).unwrap(),
  }
  let y : @sl.Binding = {
    name: "flag",
    access: Read,
    view: from_moonvec(flags).unwrap(),
  }
  let field = @tile.mode(size=4, stride=8)
  fn plan(offset : Int64) -> @sl.Report {
    let v = from_moontile(field, unit_bytes=1, width=2, offset~).unwrap()
    @sl.inspect_buffer(bytes.length().to_int64(), [
      x,
      y,
      { name: "new_field", access: Write, view: v, },
    ]).unwrap()
  }
  let bad = plan(3)
  assert_eq(bad.decision, Conflict)
  guard bad.findings
    is [
      SharedByte("reading", "new_field", a),
      SharedByte("flag", "new_field", b),
    ] else {
    fail("expected two distinct field collisions")
  }
  assert_eq(a.byte, 3N)
  assert_eq(b.byte, 4N)
  let good = plan(5)
  assert_eq(good.decision, Clear)
  assert_eq(good.findings, [])
}
