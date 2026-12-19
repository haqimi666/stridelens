///|
/// Parse a reproducible layout descriptor. Only signed decimal fields are
/// accepted. A pair of empty lists denotes a rank-zero scalar.
pub fn parse_view(s : StringView) -> Result[View, LayoutError] {
  let fields = s.split(":").to_array()
  if fields.length() != 4 {
    return Err({ message: "expected shape:strides:offset:width", })
  }
  let lists : Array[Array[Int64]] = [[], []]
  for k in 0..<2 {
    if fields[k].is_empty() {
      continue
    }
    for token in fields[k].split(",") {
      guard decimal(token) is Some(n) else {
        let name = if k == 0 { "extent" } else { "stride" }
        return Err({ message: "invalid \{name} on axis \{lists[k].length()}", })
      }
      lists[k].push(n)
    }
  }
  guard decimal(fields[2]) is Some(offset) else {
    return Err({ message: "invalid offset", })
  }
  guard decimal(fields[3]) is Some(width) else {
    return Err({ message: "invalid width", })
  }
  view(lists[0], lists[1], offset~, width~)
}

///|
fn decimal(s : StringView) -> Int64? {
  let mut first = true
  for c in s {
    if !(c >= '0' && c <= '9') && !(first && c == '-') {
      return None
    }
    first = false
  }
  let n = @string.parse_int64(s, radix=10) catch { _ => return None }
  Some(n)
}

///|
/// Serialize the exact descriptor, normalizing redundant leading zeros.
pub fn View::describe(self : View) -> String {
  let shape = self.dims.map(x => x.to_string()).join(",")
  let strides = self.steps.map(x => x.to_string()).join(",")
  "\{shape}:\{strides}:\{self.origin}:\{self.width}"
}
