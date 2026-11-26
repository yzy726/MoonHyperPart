///|
fn clustered() -> @model.Hypergraph {
  @model.build(
    Array::make(12, 1L),
    [[0, 1, 2], [3, 4, 5], [6, 7, 8], [9, 10, 11], [2, 3, 6, 9]],
    [10L, 10L, 10L, 10L, 1L],
  ).unwrap()
}

///|
test "valid/kway four-way both objectives preserve feasible baseline" {
  for objective in [@metrics.CutNet, @metrics.Connectivity] {
    let r = @kway.solve(clustered(), [3L, 3L, 3L, 3L], objective).unwrap()
    let m = @metrics.verify_k(clustered(), r.assignment, [3L, 3L, 3L, 3L]).unwrap()
    assert_true(m.value(objective) <= r.initial_value)
    assert_eq(m.part_weights, [3L, 3L, 3L, 3L])
  }
}

///|
test "valid/kway repeatable seed and no input mutation" {
  let g = clustered()
  let caps = [3L, 3L, 3L, 3L]
  let a = @kway.solve(g, caps, @metrics.Connectivity).unwrap()
  let b = @kway.solve(g, caps, @metrics.Connectivity).unwrap()
  assert_eq(a.assignment, b.assignment)
  assert_eq(caps, [3L, 3L, 3L, 3L])
}

///|
test "edge/kway eight nonempty isolated partitions" {
  let g = @model.build(Array::make(8, 1L), [], []).unwrap()
  let r = @kway.solve(g, Array::make(8, 1L), @metrics.CutNet).unwrap()
  assert_eq(r.metrics.part_sizes, Array::make(8, 1))
}

///|
test "valid/kway five through eight weighted parts with unique heavy capacity" {
  for k in 5..<9 {
    let weights = [4L]
    for _ in 1..<k {
      weights.push(2L)
      weights.push(1L)
    }
    let caps = Array::make(k, 3L)
    caps[k - 1] = 4L
    let pins = Array::makei(weights.length(), fn(i) { i })
    let g = @model.build(weights, [pins], [3L]).unwrap()
    for objective in [@metrics.CutNet, @metrics.Connectivity] {
      let r = @kway.solve(g, caps, objective).unwrap()
      assert_eq(r.assignment[0], k - 1)
      assert_eq(r.metrics.part_weights, caps)
      assert_eq(r.metrics.cut_net, 3L)
      assert_eq(r.metrics.connectivity, (k - 1).to_int64() * 3L)
    }
  }
}

///|
test "valid/kway weighted asymmetric packing" {
  let g = @model.build([8L, 7L, 6L, 5L, 4L], [], []).unwrap()
  let r = @kway.solve(g, [8L, 11L, 11L], @metrics.CutNet).unwrap()
  assert_eq(r.metrics.part_weights, [8L, 11L, 11L])
}

///|
test "invalid/kway necessary impossibility" {
  let g = @model.build([5L, 1L, 1L], [], []).unwrap()
  assert_true(
    @kway.solve(g, [3L, 3L, 3L], @metrics.CutNet)
    is Err({ kind: "impossible", .. }),
  )
  assert_true(
    @kway.solve(g, [5L, 1L, 1L, 1L], @metrics.CutNet)
    is Err({ kind: "impossible", .. }),
  )
  assert_true(
    @kway.solve(g, [2L, 2L], @metrics.CutNet) is Err({ kind: "impossible", .. }),
  )
}

///|
test "invalid/kway options and zero capacities" {
  let g = clustered()
  assert_true(
    @kway.solve(g, [0L, 12L], @metrics.CutNet) is Err({ kind: "options", .. }),
  )
  assert_true(
    @kway.solve(g, [12L], @metrics.CutNet) is Err({ kind: "options", .. }),
  )
  let defaults = @kway.KOptions::default()
  assert_true(
    @kway.solve(g, [6L, 6L], @metrics.CutNet, options={ ..defaults, starts: 0, })
    is Err({ kind: "options", .. }),
  )
}

///|
test "edge/kway bounded repair failure distinct from impossible" {
  let g = @model.build([8L, 7L, 6L, 5L, 4L], [], []).unwrap()
  let opts = @kway.KOptions::default()
  assert_true(
    @kway.solve(g, [15L, 15L], @metrics.CutNet, options={
      ..opts,
      starts: 1,
      search_nodes: 0,
    })
    is Err({ kind: "search_exhausted", .. }),
  )
}

///|
test "edge/kway zero refinement returns complete feasible baseline" {
  let opts = @kway.KOptions::default()
  let r = @kway.solve(clustered(), [3L, 3L, 3L, 3L], @metrics.Connectivity, options={
    ..opts,
    refinement: { ..opts.refinement, max_passes: 0, },
  }).unwrap()
  assert_eq(r.metrics.connectivity, r.initial_value)
  assert_eq(r.moves, 0)
}

///|
test "valid/kway strict capacity swaps and rollback" {
  let g = @model.build([1L, 1L, 1L, 1L, 1L, 1L], [[0, 1], [2, 3], [4, 5]], [
    10L, 10L, 10L,
  ]).unwrap()
  let input = [0, 1, 2, 0, 1, 2]
  let r = @kway.improve(g, input, [2L, 2L, 2L], @metrics.CutNet).unwrap()
  assert_eq(r.metrics.cut_net, 0L)
  assert_true(r.swaps > 0)
  assert_eq(input, [0, 1, 2, 0, 1, 2])
}

///|
test "invalid/kway improve rejects invalid initial assignment" {
  assert_true(
    @kway.improve(
      clustered(),
      Array::make(12, 0),
      [3L, 3L, 3L, 3L],
      @metrics.CutNet,
    )
    is Err({ kind: "validation", .. }),
  )
}

///|
test "edge/kway objective range failure is explicit for both reported metrics" {
  let g = @model.build([1L, 1L, 1L], [[0, 1, 2]], [9223372036854775807L]).unwrap()
  for objective in [@metrics.CutNet, @metrics.Connectivity] {
    assert_true(
      @kway.solve(g, [1L, 1L, 1L], objective) is Err({ kind: "overflow", .. }),
    )
  }
}

///|
test "valid/kway seeded small graph feasibility and nonworsening" {
  for seed in 1..<12 {
    let edges = Array::makei(10, fn(e) {
      [e % 9, (e + seed) % 9, (e + seed + 2) % 9]
    })
    let unique = edges.map(fn(pins) {
      let a : Array[Int32] = []
      for v in pins {
        if !a.contains(v) {
          a.push(v)
        }
      }
      a
    })
    let g = @model.build(Array::make(9, 1L), unique, Array::make(10, 1L)).unwrap()
    for objective in [@metrics.CutNet, @metrics.Connectivity] {
      let opts = @kway.KOptions::default()
      let r = @kway.solve(g, [3L, 3L, 3L], objective, options={
        ..opts,
        seed: seed.reinterpret_as_uint(),
      }).unwrap()
      assert_true(r.metrics.value(objective) <= r.initial_value)
      assert_true(@metrics.verify_k(g, r.assignment, [3L, 3L, 3L]) is Ok(_))
    }
  }
}
