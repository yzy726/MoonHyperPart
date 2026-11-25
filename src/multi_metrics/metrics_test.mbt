///|
fn sample() -> @model.Hypergraph {
  @model.build([1L, 1L, 1L, 1L], [[0, 1, 2, 3], [0, 1], [2]], [5L, 3L, 9L]).unwrap()
}

///|
test "valid/multi_metrics distinct four-way objectives" {
  let m = @multi_metrics.verify_k(sample(), [0, 1, 2, 3], [1L, 1L, 1L, 1L]).unwrap()
  assert_eq(m.cut_net, 8L)
  assert_eq(m.connectivity, 18L)
  assert_eq(m.part_weights, [1L, 1L, 1L, 1L])
  assert_eq(m.value(@multi_metrics.CutNet), 8L)
  assert_eq(m.value(@multi_metrics.Connectivity), 18L)
}

///|
test "valid/multi_metrics exact k-way rounding" {
  assert_eq(@multi_metrics.uniform_capacities(10L, 3, 0).unwrap(), [4L, 4L, 4L])
  assert_eq(@multi_metrics.uniform_capacities(1000L, 8, 30).unwrap()[0], 129L)
  assert_eq(
    @multi_metrics.uniform_capacities(9223372036854775807L, 2, 1000).unwrap()[0],
    9223372036854775807L,
  )
}

///|
test "invalid/multi_metrics k and capacity tolerance" {
  for k in [0, 1, 9] {
    assert_true(@multi_metrics.uniform_capacities(10L, k, 0) is Err(_))
  }
  assert_true(@multi_metrics.uniform_capacities(0L, 2, 0) is Err(_))
  assert_true(@multi_metrics.uniform_capacities(5L, 2, -1) is Err(_))
  assert_true(@multi_metrics.uniform_capacities(5L, 2, 1001) is Err(_))
}

///|
test "invalid/multi_metrics capacity count and sign" {
  assert_true(
    @multi_metrics.verify_k(sample(), [0, 1, 0, 1], [4L])
    is Err({ code: "capacity_count", .. }),
  )
  assert_true(
    @multi_metrics.verify_k(sample(), [0, 1, 2, 3], [1L, 0L, 1L, 1L])
    is Err({ code: "capacity", .. }),
  )
}

///|
test "invalid/multi_metrics assignment length and IDs" {
  assert_true(
    @multi_metrics.verify_k(sample(), [0, 1], [2L, 2L])
    is Err({ code: "assignment_count", .. }),
  )
  assert_true(
    @multi_metrics.verify_k(sample(), [0, 1, 2, -1], [2L, 2L, 2L])
    is Err({ code: "partition_id", .. }),
  )
  assert_true(
    @multi_metrics.verify_k(sample(), [0, 1, 2, 3], [2L, 2L, 2L])
    is Err({ code: "partition_id", .. }),
  )
}

///|
test "invalid/multi_metrics empty and overweight parts" {
  assert_true(
    @multi_metrics.verify_k(sample(), [0, 0, 1, 1], [2L, 2L, 2L])
    is Err({ code: "empty_partition", .. }),
  )
  assert_true(
    @multi_metrics.verify_k(sample(), [0, 0, 0, 1], [2L, 2L])
    is Err({ code: "capacity", .. }),
  )
}

///|
test "edge/multi_metrics actual connectivity overflow" {
  let g = @model.build([1L, 1L, 1L], [[0, 1, 2]], [9223372036854775807L]).unwrap()
  assert_true(
    @multi_metrics.verify_k(g, [0, 1, 2], [1L, 1L, 1L])
    is Err({ code: "objective_overflow", .. }),
  )
  let m = @multi_metrics.verify_k(g, [0, 0, 1], [2L, 2L]).unwrap()
  assert_eq(m.connectivity, 9223372036854775807L)
}

///|
test "edge/multi_metrics eight isolated parts" {
  let g = @model.build(Array::make(8, 1L), [], []).unwrap()
  let m = @multi_metrics.verify_k(
    g,
    Array::makei(8, fn(i) { i }),
    Array::make(8, 1L),
  ).unwrap()
  assert_eq(m.connectivity, 0L)
  assert_eq(m.max_to_average, 1.0)
}

///|
test "valid/multi_metrics exhaustive three-way independent oracle" {
  let g = sample()
  let mut valid = 0
  for code in 0..<81 {
    let a = [code % 3, code / 3 % 3, code / 9 % 3, code / 27 % 3]
    match @multi_metrics.verify_k(g, a, [2L, 2L, 2L]) {
      Err(_) => ()
      Ok(m) => {
        valid += 1
        let mut cut = 0L
        let mut km1 = 0L
        for e in 0..<g.edge_count() {
          let seen : Array[Int32] = []
          for i in 0..<g.edge_size(e) {
            let p = a[g.pin_at(e, i)]
            if !seen.contains(p) {
              seen.push(p)
            }
          }
          if seen.length() > 1 {
            cut += g.edge_weight(e)
          }
          km1 += (seen.length() - 1).to_int64() * g.edge_weight(e)
        }
        assert_eq(m.cut_net, cut)
        assert_eq(m.connectivity, km1)
      }
    }
  }
  assert_eq(valid, 36)
}
