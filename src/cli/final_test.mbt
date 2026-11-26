///|
test "valid/cli four-way connectivity and multilevel budgets" {
  let c = @cli.parse_args([
    "partition", "x.hgr", "--output", "x.part", "--parts", "4", "--objective", "connectivity",
    "--capacities", "3,3,3,3", "--levels", "5", "--pair-visits", "1000",
  ]).unwrap()
  assert_eq(c.parts, 4)
  assert_eq(c.objective, @lib.Objective::Connectivity)
  assert_eq(c.multilevel.max_levels, 5)
  assert_eq(c.multilevel.max_pair_visits, 1000)
  assert_true(c.extended)
}

///|
test "valid/cli matrix inspect and external verify" {
  let c = @cli.parse_args(["inspect", "x.mtx", "--format", "matrix-market"]).unwrap()
  assert_eq(c.format, "matrix-market")
  let v = @cli.parse_args([
    "verify", "x.mtx", "x.part", "--format", "matrix-market", "--parts", "3",
  ]).unwrap()
  assert_eq(v.parts, 3)
}

///|
test "invalid/cli mismatched capacity counts and objective" {
  assert_true(
    @cli.parse_args([
      "partition", "x", "--output", "p", "--parts", "4", "--capacities", "2,2",
    ])
    is Err(_),
  )
  assert_true(
    @cli.parse_args(["verify", "x", "p", "--objective", "km1"]) is Err(_),
  )
  assert_true(@cli.parse_args(["inspect", "x", "--format", "auto"]) is Err(_))
}

///|
test "invalid/cli final options bounds and command scopes" {
  for
    pair in [
      ["--parts", "9"],
      ["--levels", "21"],
      ["--pair-visits", "10000001"],
      ["--min-vertices", "1"],
    ] {
    assert_true(
      @cli.parse_args(["partition", "x", "--output", "p", pair[0], pair[1]])
      is Err(_),
    )
  }
  assert_true(@cli.parse_args(["inspect", "x", "--parts", "4"]) is Err(_))
  assert_true(@cli.parse_args(["verify", "x", "p", "--levels", "1"]) is Err(_))
}
