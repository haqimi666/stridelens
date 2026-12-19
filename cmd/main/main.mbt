///|
#cfg(target="js")
fn arg_start() -> Int32 {
  2
}

///|
#cfg(not(target="js"))
fn arg_start() -> Int32 {
  1
}

///|
fn main {
  let args = @env.args()
  let start = arg_start()
  let count = args.length() - start
  if count == 1 && args[start] == "--help" {
    println("Usage: CAPACITY SHAPE:STRIDES:OFFSET:WIDTH [SECOND_VIEW]")
    println("Example: 32 4:8:0:4 ::19:2")
    return
  }
  if count < 2 || count > 3 {
    reject("expected byte capacity and one or two views, use --help")
  }
  let cap = args[start]
  for ch in cap {
    if ch < '0' || ch > '9' {
      reject("expected a non-negative decimal byte capacity")
    }
  }
  let capacity = @string.parse_int64(cap, radix=10) catch {
    _ => reject("capacity must fit in a non-negative Int64")
  }
  let left = read_view(args[start + 1])
  let report : Json = if count == 2 {
    {
      "capacity": Json::string(capacity.to_string()),
      "left": diagnostic(left, capacity),
    }
  } else {
    let right = read_view(args[start + 2])
    {
      "capacity": Json::string(capacity.to_string()),
      "left": diagnostic(left, capacity),
      "right": diagnostic(right, capacity),
      "between": verdict(@sl.overlap(left, right)),
    }
  }
  println(report.stringify())
}

///|
fn[T] reject(message : String) -> T {
  let error : Json = { "error": Json::string(message) }
  println(error.stringify())
  @env.exit(2)
}

///|
fn read_view(text : String) -> @sl.View {
  match @sl.parse_view(text) {
    Ok(v) => v
    Err(e) => reject(e.message)
  }
}

///|
fn coordinates(xs : Array[Int64]) -> Json {
  Json::array(xs.map(n => Json::string(n.to_string())))
}

///|
fn verdict(result : @sl.Verdict) -> Json {
  match result {
    Unknown => { "status": "unknown" }
    Disjoint => { "status": "disjoint" }
    Overlap(w) =>
      {
        "status": "overlap",
        "left": coordinates(w.left),
        "right": coordinates(w.right),
        "byte": Json::string(w.byte.to_string()),
      }
  }
}

///|
fn interval(s : @sl.Span) -> Json {
  [Json::string(s.start.to_string()), Json::string(s.end_exclusive.to_string())]
}

///|
fn diagnostic(v : @sl.View, capacity : Int64) -> Json {
  let outside : Json = match v.violation(capacity).unwrap() {
    None => Json::null()
    Some(index) =>
      {
        "index": coordinates(index),
        "interval": interval(v.at(index).unwrap()),
      }
  }
  let span : Json = match v.span() {
    Some(s) => interval(s)
    None => Json::null()
  }
  let packing = match v.packing() {
    Dense => "dense"
    Empty => "empty"
    Irregular => "irregular"
    Padded => "padded"
  }
  {
    "view": Json::string(v.describe()),
    "elements": Json::string(v.elements().to_string()),
    "span": span,
    "packing": Json::string(packing),
    "out_of_bounds": outside,
    "internal": verdict(v.internal()),
  }
}
