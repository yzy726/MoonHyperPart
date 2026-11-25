///|
test "valid/kway incremental single gains equal independent scans for both objectives" {
  let g = @model.build(
    Array::make(9, 1L),
    [[0, 1, 2, 3, 4, 5, 6, 7, 8], [0, 1], [1, 2, 3], [3, 4, 5], [0], [5, 7, 8]],
    [3L, 5L, 7L, 11L, 13L, 17L],
  ).unwrap()
  let a = [0, 0, 0, 1, 1, 1, 2, 2, 2]
  for objective in [@metrics.CutNet, @metrics.Connectivity] {
    let m = @metrics.verify_k(g, a, [9L, 9L, 9L]).unwrap()
    let s = State::new(g, a, m, objective)
    for v in 0..<9 {
      for to in 0..<3 {
        if to == a[v] {
          continue
        }
        let expected = a.copy()
        expected[v] = to
        let after = @metrics.verify_k(g, expected, [9L, 9L, 9L]).unwrap()
        assert_eq(s.gain(g, v, to), m.value(objective) - after.value(objective))
        s.apply(g, v, to)
        assert_eq(s.value, after.value(objective))
        s.apply(g, v, a[v])
        assert_eq(s.a, a)
        assert_eq(s.value, m.value(objective))
      }
    }
  }
}

///|
test "valid/kway atomic swap gains include shared and singleton nets exactly once" {
  let g = @model.build(
    Array::make(6, 1L),
    [[0, 1, 2, 3, 4, 5], [0, 2], [1, 3, 5], [0], [2, 4]],
    [2L, 3L, 5L, 7L, 11L],
  ).unwrap()
  let a = [0, 0, 1, 1, 2, 2]
  for objective in [@metrics.CutNet, @metrics.Connectivity] {
    let m = @metrics.verify_k(g, a, [2L, 2L, 2L]).unwrap()
    let s = State::new(g, a, m, objective)
    for x in 0..<6 {
      for y in (x + 1)..<6 {
        if a[x] == a[y] {
          continue
        }
        let b = a.copy()
        b[x] = a[y]
        b[y] = a[x]
        let n = @metrics.verify_k(g, b, [2L, 2L, 2L]).unwrap()
        assert_eq(s.swap_gain(g, x, y), m.value(objective) - n.value(objective))
        assert_eq(s.a, a)
        assert_eq(s.loads, [2L, 2L, 2L])
        assert_eq(s.value, m.value(objective))
      }
    }
  }
}
