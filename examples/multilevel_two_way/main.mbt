///|
fn main raise {
  let g = @hyperpart.parse(
    "5 12 1\n10 1 2 3\n10 4 5 6\n10 7 8 9\n10 10 11 12\n1 3 4 7 10\n",
  ).unwrap()
  let single = @hyperpart.partition_k(g, [6L, 6L], multilevel={
    ..@hyperpart.MultilevelOptions::default(),
    max_levels: 0,
  }).unwrap()
  let multi = @hyperpart.partition_k(g, [6L, 6L]).unwrap()
  assert_true(multi.metrics.cut_net <= single.metrics.cut_net)
  assert_true(@hyperpart.verify_k(g, multi.assignment, [6L, 6L]) is Ok(_))
  println(@hyperpart.k_result_json(g, single))
  println(@hyperpart.k_result_json(g, multi))
}
