///|
/// Work bounds for one level. All choices are deterministic for a fixed seed.
#derive(Debug)
pub(all) struct KOptions {
  seed : UInt32
  starts : Int32
  search_nodes : Int32
  refinement : @refine.RefinementBudget
}

///|
pub extend KOptions with @debug.Debug::{to_repr}

///|
pub fn KOptions::default() -> KOptions {
  {
    seed: 726U,
    starts: 8,
    search_nodes: 100000,
    refinement: @refine.RefinementBudget::default(),
  }
}

///|
/// Complete single-level result. Counts include exploratory, rolled-back moves.
#derive(Debug)
pub struct KResult {
  assignment : Array[Int32]
  metrics : @metrics.KMetrics
  initial_value : Int64
  starts_tried : Int32
  search_nodes : Int32
  moves : Int32
  swaps : Int32
  passes : Int32
  candidates : Int32
  swap_trials : Int32
  rolled_back : Int32
  budget_limited : Bool
}

///|
pub extend KResult with @debug.Debug::{to_repr}

///|
fn validate(
  g : @model.Hypergraph,
  caps : Array[Int64],
  _objective : @metrics.Objective,
  options : KOptions,
) -> Result[Unit, @initial.SolveError] {
  if g.edge_count() >
    2147483647 / (if caps.length() > 0 { caps.length() } else { 1 }) {
    return Err({
      kind: "options",
      message: "edge/part count exceeds addressable work storage",
    })
  }
  let b = options.refinement
  if caps.length() < 2 ||
    caps.length() > 8 ||
    options.starts < 1 ||
    options.starts > 64 ||
    options.search_nodes < 0 ||
    options.search_nodes > 10000000 ||
    b.max_passes < 0 ||
    b.max_passes > 100 ||
    b.max_moves < 0 ||
    b.max_moves > 1000000 ||
    b.max_candidates < 0 ||
    b.max_candidates > 10000000 ||
    b.max_swap_trials < 0 ||
    b.max_swap_trials > 1000000 {
    return Err({
      kind: "options",
      message: "invalid k-way options or work bounds",
    })
  }
  for c in caps {
    if c <= 0L {
      return Err({ kind: "options", message: "capacities must be positive", })
    }
  }
  // Both metrics are reported for either selected objective. Bound all possible
  // intermediate connectivity values before solving, including cut-net runs.
  {
    let mut bound = 0L
    for e in 0..<g.edge_count() {
      let factor = (if g.edge_size(e) < caps.length() {
          g.edge_size(e)
        } else {
          caps.length()
        }) -
        1
      if factor > 0 {
        if g.edge_weight(e) > (@model.max_weight - bound) / factor.to_int64() {
          return Err({
            kind: "overflow",
            message: "potential connectivity exceeds Int64; reduce edge weights",
          })
        }
        bound += g.edge_weight(e) * factor.to_int64()
      }
    }
  }
  Ok(())
}
