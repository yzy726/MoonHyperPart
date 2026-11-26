///|
fn main raise {
  let g = @hyperpart.parse(
    "5 12 1\n10 1 2 3\n10 4 5 6\n10 7 8 9\n10 10 11 12\n1 3 4 7 10\n",
  ).unwrap()
  let r = @hyperpart.partition_k(
    g,
    [3L, 3L, 3L, 3L],
    objective=@hyperpart.Objective::Connectivity,
  ).unwrap()
  assert_eq(r.metrics.cut_net, 1L)
  assert_eq(r.metrics.connectivity, 3L)
  println(@hyperpart.k_result_json(g, r))
}
