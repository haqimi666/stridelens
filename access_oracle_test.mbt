///|
/// Enumerate byte/index pairs to obtain the expected findings.
fn expected_issues(
  samples : Array[Sample],
  modes : Array[@stridelens.Access],
) -> Array[String] {
  let keys = []
  for i, a in samples {
    if a.bytes.any(fn(pt) { pt.0 < 0 || pt.0 >= 12 }) {
      keys.push("bounds/\{i}")
    }
    for j in i..<samples.length() {
      if modes[i] == Read && modes[j] == Read {
        continue
      }
      let b = samples[j]
      let hit = a.bytes.any(fn(x) {
        b.bytes.any(fn(y) { x.0 == y.0 && (i != j || x.1 != y.1) })
      })
      if hit {
        keys.push("\{i}/\{j}")
      }
    }
  }
  keys.sort()
  keys
}

///|
fn validate_accesses(
  samples : Array[Sample],
  modes : Array[@stridelens.Access],
) -> Unit raise {
  let bindings : Array[@stridelens.Binding] = samples.mapi(fn(i, a) {
    { name: i.to_string(), access: modes[i], view: a.v, }
  })
  let result = @stridelens.inspect_buffer(12, bindings).unwrap()
  let actual = []
  for f in result.findings {
    match f {
      OutOfBounds(name, _, _) => actual.push("bounds/\{name}")
      InternalOverlap(name, _) => actual.push("\{name}/\{name}")
      SharedByte(a, b, _) => actual.push("\{a}/\{b}")
      _ => fail("an unbounded small case should be decidable")
    }
  }
  actual.sort()
  let expected = expected_issues(samples, modes)
  assert_eq(actual, expected)
  assert_eq(result.decision, if expected.is_empty() { Clear } else { Conflict })
}

///|
test "all role assignments for three views match direct byte comparison" {
  let pool = [
    sample(0, 2, 1, 1, 0, 1),
    sample(2, 2, 6, 2, 0, 2),
    sample(2, 2, -6, 2, 7, 2),
    sample(1, 2, 0, 0, 4, 2),
    sample(2, 1, 4, 0, -1, 1),
    sample(1, 2, 0, 3, 9, 2),
  ]
  let roles : Array[@stridelens.Access] = [Read, Write, ReadWrite]
  for a in pool {
    for b in pool {
      for c in pool {
        for x in roles {
          for y in roles {
            for z in roles {
              validate_accesses([a, b, c], [x, y, z])
            }
          }
        }
      }
    }
  }
}
