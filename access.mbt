///|
/// Use ReadWrite for a view that may both read and write. Any access
/// containing a write is checked against itself and all the other views.
#derive(Eq, Debug)
pub(all) enum Access {
  Read
  Write
  ReadWrite
}

///|
/// A named use of a common buffer in one unordered phase.
#derive(Debug)
pub(all) struct Binding {
  name : String
  access : Access
  view : View
}

///|
/// Names and coordinates always follow input order. An unresolved check
/// with the same name twice concerns distinct indices in that view.
#derive(Eq, Debug)
pub(all) enum Finding {
  OutOfBounds(String, Array[Int64], Span)
  InternalOverlap(String, Witness)
  SharedByte(String, String, Witness)
  Unresolved(String, String)
  PairLimit
}

///|
#derive(Eq, Debug)
pub(all) enum Decision {
  Clear
  Conflict
  Inconclusive
}

///|
/// A conflict takes precedence over an incomplete check. Inspect findings
/// for all proven issues, unresolved checks and a possible pair limit.
#derive(Eq, Debug)
pub struct Report {
  decision : Decision
  findings : Array[Finding]
  pairs_checked : Int32
}

///|
priv struct Window {
  index : Int32
  span : Span
}

///|
/// Check one allocation during one phase. Reads may overlap other reads.
/// Each geometry check gets its own block budget.
pub fn inspect_buffer(
  capacity : Int64,
  bindings : Array[Binding],
  budget~ : Int32 = 16384,
  max_pairs~ : Int32 = 4096,
) -> Result[Report, LayoutError] {
  if capacity < 0 {
    return Err({ message: "negative capacity", })
  }
  if max_pairs < 0 || budget < 0 {
    return Err({ message: "negative check limit", })
  }
  let names : Map[String, Bool] = Map([])
  let findings : Array[Finding] = []
  let windows : Array[Window] = []
  for i, b in bindings {
    if b.name[:].trim().is_empty() {
      return Err({ message: "empty binding name at index \{i}", })
    }
    if names.contains(b.name) {
      return Err({ message: "duplicate binding name: \{b.name}", })
    }
    names[b.name] = true
    guard b.view.span() is Some(span) else { continue }
    windows.push({ index: i, span, })
    if b.view.violation(capacity).unwrap() is Some(coord) {
      findings.push(OutOfBounds(b.name, coord, b.view.at(coord).unwrap()))
    }
    if b.access != Read {
      match b.view.internal(budget~) {
        Disjoint => ()
        Unknown => findings.push(Unresolved(b.name, b.name))
        Overlap(w) => findings.push(InternalOverlap(b.name, w))
      }
    }
  }
  windows.sort_by(fn(a, b) {
    let order = a.span.start.compare(b.span.start)
    if order == 0 {
      a.index.compare(b.index)
    } else {
      order
    }
  })
  // Keep readers separate. A long sequence of overlapping reads needs
  // no pairwise comparisons. Retire expired readers at the next write.
  let readers : Array[Window] = []
  let writers : Array[Window] = []
  let mut checked = 0
  for cur in windows {
    let read = bindings[cur.index].access == Read
    writers.retain(fn(w) { w.span.end_exclusive > cur.span.start })
    if !read {
      readers.retain(fn(w) { w.span.end_exclusive > cur.span.start })
    }
    let groups = if read { [writers] } else { [writers, readers] }
    for group in groups {
      for prev in group {
        if checked == max_pairs {
          findings.push(PairLimit)
          return Ok(summarize(findings, checked))
        }
        checked = checked + 1
        let (i, j) = if prev.index < cur.index {
          (prev.index, cur.index)
        } else {
          (cur.index, prev.index)
        }
        let a = bindings[i]
        let b = bindings[j]
        match overlap(a.view, b.view, budget~) {
          Disjoint => ()
          Unknown => findings.push(Unresolved(a.name, b.name))
          Overlap(w) => findings.push(SharedByte(a.name, b.name, w))
        }
      }
    }
    if read {
      readers.push(cur)
    } else {
      writers.push(cur)
    }
  }
  Ok(summarize(findings, checked))
}

///|
fn summarize(findings : Array[Finding], pairs_checked : Int32) -> Report {
  let mut decision : Decision = Clear
  for finding in findings {
    match finding {
      Unresolved(_, _) | PairLimit => decision = Inconclusive
      _ => {
        decision = Conflict
        break
      }
    }
  }
  { decision, findings, pairs_checked, }
}
