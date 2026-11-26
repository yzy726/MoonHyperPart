///|
test "valid/api stable multilevel entry point and versioned report" {
  let g = @MoonHyperPart.build(
    Array::make(8, 1L),
    [[0, 1], [2, 3], [4, 5], [6, 7], [1, 3, 5, 7]],
    [10L, 10L, 10L, 10L, 1L],
  ).unwrap()
  let r = @MoonHyperPart.partition_k(
    g,
    [2L, 2L, 2L, 2L],
    objective=@MoonHyperPart.Objective::Connectivity,
  ).unwrap()
  assert_true(
    @MoonHyperPart.verify_k(g, r.assignment, [2L, 2L, 2L, 2L]) is Ok(_),
  )
  let report = @MoonHyperPart.k_result_json(g, r)
  assert_true(report.contains("\"schema_version\":2"))
  assert_true(report.contains("\"objective\":\"connectivity\""))
  assert_true(report.contains("\"seed\":726"))
}

///|
test "valid/api k partition file roundtrip and external verification" {
  let g = @MoonHyperPart.build(Array::make(4, 1L), [[0, 1, 2, 3]], [5L]).unwrap()
  let a = @MoonHyperPart.parse_partition_k("0\n1\n2\n3\n", 4, 4).unwrap()
  assert_eq(
    @MoonHyperPart.partition_text_k(g, a, [1L, 1L, 1L, 1L]).unwrap(),
    "0\n1\n2\n3\n",
  )
  assert_eq(
    @MoonHyperPart.verify_k(g, a, [1L, 1L, 1L, 1L]).unwrap().connectivity,
    15L,
  )
}

///|
test "invalid/api k partition file range and completeness" {
  assert_true(
    @MoonHyperPart.parse_partition_k("0\n3\n", 2, 3)
    is Err({ code: "partition_id", line: 2, .. }),
  )
  assert_true(
    @MoonHyperPart.parse_partition_k("0\n", 2, 3)
    is Err({ code: "assignment_count", .. }),
  )
  assert_true(
    @MoonHyperPart.parse_partition_k("00\n1\n", 2, 2)
    is Err({ code: "partition_id", .. }),
  )
  assert_true(@MoonHyperPart.parse_partition_k("0\n1\n", 2, 9) is Err(_))
}

///|
test "valid/api matrix conversion is available to consumers" {
  let m = @MoonHyperPart.parse_matrix(
    "%%MatrixMarket matrix coordinate pattern general\n2 4 4\n1 1\n1 2\n2 3\n2 4\n",
  ).unwrap()
  let r = @MoonHyperPart.partition_k(m.graph, [2L, 2L]).unwrap()
  assert_true(@MoonHyperPart.verify_k(m.graph, r.assignment, [2L, 2L]) is Ok(_))
}

///|
test "valid/api two-way measurements compatible with 0.1" {
  let g = @MoonHyperPart.build([1L, 2L, 1L], [[0, 1], [1, 2]], [7L, 11L]).unwrap()
  let a = [0, 1, 0]
  let old = @MoonHyperPart.verify(g, a, [2L, 2L]).unwrap()
  let fresh = @MoonHyperPart.verify_k(g, a, [2L, 2L]).unwrap()
  assert_eq(fresh.cut_net, old.cut_net)
  assert_eq(fresh.connectivity, old.connectivity)
  assert_eq(fresh.part_weights, [old.part_weights.0, old.part_weights.1])
}

///|
test "invalid/api partition export validates capacity independently" {
  let g = @MoonHyperPart.build(Array::make(4, 1L), [], []).unwrap()
  assert_true(
    @MoonHyperPart.partition_text_k(g, [0, 0, 0, 1], [2L, 2L])
    is Err({ code: "capacity", .. }),
  )
}

///|
test "valid/api independent metrics preserve relabeling net order and scaling" {
  let g = @MoonHyperPart.build([1L, 2L, 1L, 2L], [[0, 1, 2], [1, 3]], [3L, 5L]).unwrap()
  let a = [0, 1, 2, 0]
  let m = @MoonHyperPart.verify_k(g, a, [3L, 3L, 3L]).unwrap()
  let perm = [2, 0, 3, 1]
  let weights = Array::make(4, 0L)
  let assignment = Array::make(4, 0)
  for v in 0..<4 {
    weights[perm[v]] = g.vertex_weight(v) * 7L
    assignment[perm[v]] = a[v]
  }
  let h = @MoonHyperPart.build(
    weights,
    [[perm[1], perm[3]], [perm[0], perm[1], perm[2]]],
    [35L, 21L],
  ).unwrap()
  let n = @MoonHyperPart.verify_k(h, assignment, [21L, 21L, 21L]).unwrap()
  assert_eq(n.cut_net, m.cut_net * 7L)
  assert_eq(n.connectivity, m.connectivity * 7L)
}
