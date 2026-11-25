///|
/// Weighted hyperedge objectives. CutNet counts each split net once;
/// Connectivity counts it once for each additional incident partition.
#derive(Debug, Eq)
pub(all) enum Objective {
  CutNet
  Connectivity
}

///|
pub extend Objective with @debug.Debug::{to_repr}

///|
pub extend Objective with Eq::{equal, not_equal}

///|
pub fn Objective::name(self : Objective) -> String {
  match self {
    CutNet => "cut-net"
    Connectivity => "connectivity"
  }
}

///|
/// Independently measured complete, feasible k-way assignment.
#derive(Debug)
pub struct KMetrics {
  part_weights : Array[Int64]
  part_sizes : Array[Int32]
  capacities : Array[Int64]
  cut_net : Int64
  connectivity : Int64
  max_to_average : Double
}

///|
pub extend KMetrics with @debug.Debug::{to_repr}

///|
pub fn KMetrics::value(self : KMetrics, objective : Objective) -> Int64 {
  match objective {
    CutNet => self.cut_net
    Connectivity => self.connectivity
  }
}

///|
/// Exact ceil(total * (1000 + tolerance) / (1000 * k)), without overflow.
pub fn uniform_capacities(
  total : Int64,
  k : Int32,
  imbalance_permille : Int32,
) -> Result[Array[Int64], @model.InputError] {
  if total <= 0L ||
    k < 2 ||
    k > 8 ||
    imbalance_permille < 0 ||
    imbalance_permille > 1000 {
    return Err({
      code: "capacity",
      line: 0,
      message: "positive total, k in 2..8 and tolerance in 0..1000 required",
    })
  }
  let denominator = 1000L * k.to_int64()
  let factor = (1000 + imbalance_permille).to_int64()
  let remainder = total % denominator * factor
  let rounded = total / denominator * factor +
    remainder / denominator +
    (if remainder % denominator == 0L { 0L } else { 1L })
  Ok(Array::make(k, rounded))
}

///|
/// Scan only original pins and vertex weights; accepts no solver caches.
/// All exact metrics, including connectivity, must fit signed Int64.
pub fn verify_k(
  graph : @model.Hypergraph,
  assignment : Array[Int32],
  capacities : Array[Int64],
) -> Result[KMetrics, @model.InputError] {
  let k = capacities.length()
  if k < 2 || k > 8 {
    return Err({
      code: "capacity_count",
      line: 0,
      message: "between two and eight capacities are required",
    })
  }
  for cap in capacities {
    if cap <= 0L {
      return Err({
        code: "capacity",
        line: 0,
        message: "capacities must be positive",
      })
    }
  }
  if assignment.length() != graph.vertex_count() {
    return Err({
      code: "assignment_count",
      line: 0,
      message: "assignment must cover every vertex exactly once",
    })
  }
  let loads = Array::make(k, 0L)
  let sizes = Array::make(k, 0)
  for v in 0..<graph.vertex_count() {
    let p = assignment[v]
    if p < 0 || p >= k {
      return Err({
        code: "partition_id",
        line: v + 1,
        message: "partition ID outside 0..k-1",
      })
    }
    loads[p] += graph.vertex_weight(v)
    sizes[p] += 1
  }
  for p in 0..<k {
    if sizes[p] == 0 {
      return Err({
        code: "empty_partition",
        line: 0,
        message: "every partition must contain a vertex",
      })
    }
    if loads[p] > capacities[p] {
      return Err({
        code: "capacity",
        line: 0,
        message: "partition weight exceeds its capacity",
      })
    }
  }
  let mut cut = 0L
  let mut km1 = 0L
  for e in 0..<graph.edge_count() {
    let mut mask = 0
    for i in 0..<graph.edge_size(e) {
      mask = mask | (1 << assignment[graph.pin_at(e, i)])
    }
    let mut lambda = 0
    for p in 0..<k {
      if (mask & (1 << p)) != 0 {
        lambda += 1
      }
    }
    let w = graph.edge_weight(e)
    if lambda > 1 {
      cut += w
    }
    let factor = (lambda - 1).to_int64()
    if factor > 0L {
      if w > (@model.max_weight - km1) / factor {
        return Err({
          code: "objective_overflow",
          line: 0,
          message: "connectivity exceeds Int64",
        })
      }
      km1 += w * factor
    }
  }
  let mut heaviest = 0L
  for load in loads {
    if load > heaviest {
      heaviest = load
    }
  }
  Ok({
    part_weights: loads,
    part_sizes: sizes,
    capacities: capacities.copy(),
    cut_net: cut,
    connectivity: km1,
    max_to_average: k.to_double() *
    heaviest.to_double() /
    graph.total_vertex_weight().to_double(),
  })
}
