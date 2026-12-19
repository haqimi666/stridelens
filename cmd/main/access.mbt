///|
fn read_capacity(cap : String) -> Int64 {
  for ch in cap {
    if ch < '0' || ch > '9' {
      reject("expected a non-negative decimal byte capacity")
    }
  }
  @string.parse_int64(cap, radix=10) catch {
    _ => reject("capacity must fit in a non-negative Int64")
  }
}

///|
fn read_binding(s : String) -> @sl.Binding {
  guard s[:].split_once(":") is Some((mode, rest)) &&
    rest.split_once(":") is Some((label, spec)) else {
    reject("expected mode:name:shape:strides:offset:width")
  }
  let access : @sl.Access = match mode {
    "r" => Read
    "w" => Write
    "rw" => ReadWrite
    _ => reject("access mode must be r, w or rw")
  }
  let name = label.to_owned()
  match @sl.parse_view(spec) {
    Err(e) => reject("\{name}: \{e.message}")
    Ok(view) => { name, access, view, }
  }
}

///|
fn finding(f : @sl.Finding) -> Json {
  match f {
    OutOfBounds(name, idx, span) =>
      {
        "kind": "out_of_bounds",
        "name": Json::string(name),
        "index": coordinates(idx),
        "interval": interval(span),
      }
    InternalOverlap(name, w) =>
      {
        "kind": "internal_overlap",
        "name": Json::string(name),
        "witness": verdict(Overlap(w)),
      }
    SharedByte(a, b, w) =>
      {
        "kind": "shared_byte",
        "left": Json::string(a),
        "right": Json::string(b),
        "witness": verdict(Overlap(w)),
      }
    Unresolved(a, b) =>
      { "kind": "unknown", "left": Json::string(a), "right": Json::string(b) }
    PairLimit => { "kind": "pair_limit" }
  }
}

///|
fn buffer_report(report : @sl.Report) -> Json {
  let decision = match report.decision {
    Clear => "clear"
    Conflict => "conflict"
    Inconclusive => "inconclusive"
  }
  {
    "decision": Json::string(decision),
    "pairs_checked": Json::string(report.pairs_checked.to_string()),
    "findings": Json::array(report.findings.map(finding)),
  }
}
