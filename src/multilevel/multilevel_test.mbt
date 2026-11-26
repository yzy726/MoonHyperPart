///|
fn clusters() -> @model.Hypergraph {
  @model.build(
    Array::make(12, 1L),
    [[0, 1, 2], [3, 4, 5], [6, 7, 8], [9, 10, 11], [2, 3, 6, 9]],
    [10L, 10L, 10L, 10L, 1L],
  ).unwrap()
}

///|
test "valid/multilevel matching conserves total weights and all vertices" {
  let c = @multilevel.contract(clusters(), [3L, 3L, 3L, 3L], pair_visits=10000).unwrap()
  assert_true(c.graph.vertex_count() < 12)
  assert_eq(c.graph.total_vertex_weight(), 12L)
  assert_eq(c.fine_to_coarse.length(), 12)
  let covered = Array::make(c.graph.vertex_count(), 0)
  for p in c.fine_to_coarse {
    covered[p] += 1
  }
  for count in covered {
    assert_true(count > 0)
  }
  for v in 0..<c.graph.vertex_count() {
    assert_true(c.graph.vertex_weight(v) <= 3L)
  }
}

///|
test "valid/multilevel original four-way cut improves strict local minimum" {
  let r = @multilevel.solve(clusters(), [3L, 3L, 3L, 3L], @metrics.CutNet).unwrap()
  assert_true(r.levels > 0)
  assert_true(r.metrics.cut_net < r.baseline_value)
  assert_eq(r.metrics.cut_net, 1L)
}

///|
test "valid/multilevel connectivity independently revalidated" {
  let r = @multilevel.solve(clusters(), [3L, 3L, 3L, 3L], @metrics.Connectivity).unwrap()
  let m = @metrics.verify_k(clusters(), r.assignment, [3L, 3L, 3L, 3L]).unwrap()
  assert_eq(r.metrics.connectivity, m.connectivity)
  assert_true(m.connectivity <= r.baseline_value)
}

///|
test "edge/multilevel coarse infeasibility falls back to original" {
  let g = @model.build([2L, 2L, 1L, 1L], [[2, 3]], [9L]).unwrap()
  let o = @multilevel.MultilevelOptions::default()
  let r = @multilevel.solve(g, [3L, 3L], @metrics.CutNet, multilevel={
    ..o,
    min_vertices: 2,
  }).unwrap()
  assert_true(@metrics.verify_k(g, r.assignment, [3L, 3L]) is Ok(_))
  assert_true(r.coarse_failures > 0)
}

///|
test "edge/multilevel no shared edges and zero pair budget" {
  let g = @model.build(Array::make(12, 1L), [], []).unwrap()
  let c = @multilevel.contract(g, [6L, 6L], pair_visits=0).unwrap()
  assert_eq(c.graph.vertex_count(), 12)
  assert_eq(c.pair_visits, 0)
}

///|
test "valid/multilevel deduplicates coarse pins and parallel nets" {
  let g = @model.build([1L, 1L, 1L, 1L], [[0, 1], [0, 1, 2], [1, 2]], [
    20L, 3L, 5L,
  ]).unwrap()
  let c = @multilevel.contract(g, [3L, 3L], pair_visits=100).unwrap()
  assert_eq(c.graph.total_edge_weight(), 28L)
  assert_true(c.graph.edge_count() < 3)
  let ca = Array::makei(c.graph.vertex_count(), fn(i) { i % 2 })
  let a = @multilevel.project(c, ca).unwrap()
  let m = @metrics.verify_k(g, a, [3L, 3L]).unwrap()
  let cm = @metrics.verify_k(c.graph, ca, [3L, 3L]).unwrap()
  assert_eq(m.cut_net, cm.cut_net)
  assert_eq(m.connectivity, cm.connectivity)
}

///|
test "invalid/multilevel malformed budgets and projection" {
  let o = @multilevel.MultilevelOptions::default()
  assert_true(
    @multilevel.solve(clusters(), [6L, 6L], @metrics.CutNet, multilevel={
      ..o,
      max_levels: 21,
    })
    is Err({ kind: "options", .. }),
  )
  assert_true(@multilevel.contract(clusters(), [6L], pair_visits=10) is Err(_))
  let c = @multilevel.contract(clusters(), [6L, 6L], pair_visits=10).unwrap()
  assert_true(@multilevel.project(c, []) is Err(_))
}

///|
test "valid/multilevel zero levels identical single-level incumbent" {
  let o = @multilevel.MultilevelOptions::default()
  let a = @multilevel.solve(clusters(), [6L, 6L], @metrics.CutNet, multilevel={
    ..o,
    max_levels: 0,
  }).unwrap()
  let b = @kway.solve(clusters(), [6L, 6L], @metrics.CutNet).unwrap()
  assert_eq(a.assignment, b.assignment)
  assert_eq(a.levels, 0)
}
