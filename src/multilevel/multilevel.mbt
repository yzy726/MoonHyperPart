///|
/// Bounded heavy-edge matching. Pair visits are shared across all levels.
#derive(Debug)
pub(all) struct MultilevelOptions {
  max_levels : Int32
  min_vertices : Int32
  max_pair_visits : Int32
}

///|
pub extend MultilevelOptions with @debug.Debug::{to_repr}

///|
pub fn MultilevelOptions::default() -> MultilevelOptions {
  { max_levels: 12, min_vertices: 8, max_pair_visits: 1000000, }
}

///|
/// One immutable coarse graph and a complete fine -> coarse projection map.
#derive(Debug)
pub struct Contraction {
  graph : @model.Hypergraph
  fine_to_coarse : Array[Int32]
  pair_visits : Int32
}

///|
pub extend Contraction with @debug.Debug::{to_repr}

///|
/// Best verified result, retaining the single-level feasible incumbent.
/// Work counters include both incumbent and multilevel exploration.
#derive(Debug)
pub struct MultiResult {
  objective : @metrics.Objective
  options : @kway.KOptions
  multilevel : MultilevelOptions
  assignment : Array[Int32]
  metrics : @metrics.KMetrics
  initial_value : Int64
  baseline_value : Int64
  levels : Int32
  coarse_vertices : Int32
  coarse_failures : Int32
  pair_visits : Int32
  moves : Int32
  swaps : Int32
  passes : Int32
  candidates : Int32
  swap_trials : Int32
  search_nodes : Int32
  rolled_back : Int32
  budget_limited : Bool
}

///|
pub extend MultiResult with @debug.Debug::{to_repr}

///|
/// Merge disjoint shared-net pairs fitting every capacity. Preserve singleton
/// nets, deduplicate pins, and add weights of identical coarse nets exactly.
pub fn contract(
  g : @model.Hypergraph,
  capacities : Array[Int64],
  pair_visits~ : Int32,
) -> Result[Contraction, @initial.SolveError] {
  if capacities.length() < 2 ||
    capacities.length() > 8 ||
    pair_visits < 0 ||
    pair_visits > 10000000 {
    return Err({
      kind: "options",
      message: "invalid contraction capacities or pair-visit budget",
    })
  }
  let mut cap = @model.max_weight
  for c in capacities {
    if c <= 0L {
      return Err({ kind: "options", message: "capacities must be positive", })
    }
    if c < cap {
      cap = c
    }
  }
  let n = g.vertex_count()
  let partner = Array::make(n, -1)
  let ratings = Array::make(n, 0L)
  let mut visits = 0
  let mut merges = 0
  for v in 0..<n {
    if partner[v] >= 0 ||
      visits >= pair_visits ||
      n - merges <= capacities.length() {
      continue
    }
    let touched : Array[Int32] = []
    // Do not pair across weak bridges just because strong neighbours are matched.
    let mut strongest = 0L
    for i in 0..<g.degree(v) {
      let e = g.incident_at(v, i)
      if g.edge_size(e) > 1 && g.edge_weight(e) > strongest {
        strongest = g.edge_weight(e)
      }
    }
    for i in 0..<g.degree(v) {
      if visits >= pair_visits {
        break
      }
      let e = g.incident_at(v, i)
      for j in 0..<g.edge_size(e) {
        if visits >= pair_visits {
          break
        }
        visits += 1
        let u = g.pin_at(e, j)
        if u == v ||
          partner[u] >= 0 ||
          g.vertex_weight(v) > cap ||
          g.vertex_weight(u) > cap - g.vertex_weight(v) {
          continue
        }
        if ratings[u] == 0L {
          touched.push(u)
        }
        ratings[u] += g.edge_weight(e)
      }
    }
    let mut best = -1
    for u in touched {
      if best < 0 ||
        ratings[u] > ratings[best] ||
        (ratings[u] == ratings[best] && u < best) {
        best = u
      }
    }
    if best >= 0 && ratings[best] >= strongest {
      partner[v] = best
      partner[best] = v
      merges += 1
    }
    for u in touched {
      ratings[u] = 0L
    }
  }
  let mapping = Array::make(n, -1)
  let weights : Array[Int64] = []
  for v in 0..<n {
    if mapping[v] >= 0 {
      continue
    }
    let p = weights.length()
    mapping[v] = p
    let u = partner[v]
    if u >= 0 {
      mapping[u] = p
      weights.push(g.vertex_weight(v) + g.vertex_weight(u))
    } else {
      weights.push(g.vertex_weight(v))
    }
  }
  let edges : Array[Array[Int32]] = []
  let edge_weights : Array[Int64] = []
  let index : Map[String, Int32] = Map([])
  let stamp = Array::make(weights.length(), -1)
  for e in 0..<g.edge_count() {
    let pins : Array[Int32] = []
    for i in 0..<g.edge_size(e) {
      let p = mapping[g.pin_at(e, i)]
      if stamp[p] != e {
        stamp[p] = e
        pins.push(p)
      }
    }
    pins.sort()
    let key = pins.map(fn(p) { p.to_string() }).join(",")
    match index.get(key) {
      Some(previous) => edge_weights[previous] += g.edge_weight(e)
      None => {
        index.set(key, edges.length())
        edges.push(pins)
        edge_weights.push(g.edge_weight(e))
      }
    }
  }
  let defaults = @model.Limits::default()
  let graph = match
    @model.build(weights, edges, edge_weights, limits={
      ..defaults,
      max_vertices: n,
      max_edges: g.edge_count(),
      max_pins: g.pin_count(),
    }) {
    Ok(graph) => graph
    Err(e) => return Err({ kind: "internal", message: e.message, })
  }
  Ok({ graph, fine_to_coarse: mapping, pair_visits: visits, })
}

///|
/// Copy a complete coarse assignment through the saved fine vertex map.
pub fn project(
  level : Contraction,
  assignment : Array[Int32],
) -> Result[Array[Int32], @initial.SolveError] {
  if assignment.length() != level.graph.vertex_count() {
    return Err({
      kind: "validation",
      message: "coarse assignment must cover every coarse vertex",
    })
  }
  for p in assignment {
    if p < 0 || p >= 8 {
      return Err({
        kind: "validation",
        message: "coarse partition ID outside 0..7",
      })
    }
  }
  let a : Array[Int32] = []
  for v in level.fine_to_coarse {
    if v < 0 || v >= assignment.length() {
      return Err({ kind: "validation", message: "invalid projection map", })
    }
    a.push(assignment[v])
  }
  Ok(a)
}

///|
/// Build a hierarchy, solve the coarsest graph, project/refine each level and
/// compare on the original graph with the single-level incumbent. Coarse packing
/// failure is only a failed heuristic attempt, never an impossibility proof.
pub fn solve(
  g : @model.Hypergraph,
  caps : Array[Int64],
  objective : @metrics.Objective,
  options~ : @kway.KOptions = @kway.KOptions::default(),
  multilevel~ : MultilevelOptions = MultilevelOptions::default(),
) -> Result[MultiResult, @initial.SolveError] {
  if multilevel.max_levels < 0 ||
    multilevel.max_levels > 20 ||
    multilevel.min_vertices < 2 ||
    multilevel.max_pair_visits < 0 ||
    multilevel.max_pair_visits > 10000000 {
    return Err({ kind: "options", message: "invalid multilevel limits", })
  }
  // An independently feasible original-graph incumbent protects against
  // contractions that remove possible fine-graph packings.
  let baseline = match @kway.solve(g, caps, objective, options~) {
    Ok(b) => b
    Err(e) => return Err(e)
  }
  let mut best = baseline
  let graphs = [g]
  let levels : Array[Contraction] = []
  let mut visits = 0
  let mut current = g
  while levels.length() < multilevel.max_levels &&
        current.vertex_count() > multilevel.min_vertices &&
        current.vertex_count() > caps.length() {
    if visits >= multilevel.max_pair_visits {
      break
    }
    let c = match
      contract(current, caps, pair_visits=multilevel.max_pair_visits - visits) {
      Ok(c) => c
      Err(e) => return Err(e)
    }
    visits += c.pair_visits
    if c.graph.vertex_count() == current.vertex_count() {
      break
    }
    current = c.graph
    levels.push(c)
    graphs.push(current)
  }
  let mut failures = 0
  let mut moves = baseline.moves
  let mut swaps = baseline.swaps
  let mut passes = baseline.passes
  let mut candidates = baseline.candidates
  let mut trials = baseline.swap_trials
  let mut search = baseline.search_nodes
  let mut rollback = baseline.rolled_back
  let mut limited = baseline.budget_limited
  if levels.length() > 0 {
    match @kway.solve(current, caps, objective, options~) {
      Err(e) => {
        if e.kind != "impossible" && e.kind != "search_exhausted" {
          return Err(e)
        }
        failures += 1
      }
      Ok(coarse) => {
        moves += coarse.moves
        swaps += coarse.swaps
        passes += coarse.passes
        candidates += coarse.candidates
        trials += coarse.swap_trials
        search += coarse.search_nodes
        rollback += coarse.rolled_back
        limited = limited || coarse.budget_limited
        let mut a = coarse.assignment
        let mut previous = coarse.metrics.value(objective)
        let mut i = levels.length()
        while i > 0 {
          i -= 1
          a = match project(levels[i], a) {
            Ok(a) => a
            Err(e) => return Err(e)
          }
          let check = match @metrics.verify_k(graphs[i], a, caps) {
            Ok(m) => m
            Err(e) => return Err({ kind: "internal", message: e.message, })
          }
          if check.value(objective) != previous {
            return Err({
              kind: "internal",
              message: "projection changed objective",
            })
          }
          let r = match
            @kway.improve(
              graphs[i],
              a,
              caps,
              objective,
              budget=options.refinement,
            ) {
            Ok(r) => r
            Err(e) => return Err(e)
          }
          a = r.assignment
          previous = r.metrics.value(objective)
          moves += r.moves
          swaps += r.swaps
          passes += r.passes
          candidates += r.candidates
          trials += r.swap_trials
          rollback += r.rolled_back
          limited = limited || r.budget_limited
          if i == 0 &&
            r.metrics.value(objective) < best.metrics.value(objective) {
            best = r
          }
        }
      }
    }
  }
  let measured = match @metrics.verify_k(g, best.assignment, caps) {
    Ok(m) => m
    Err(e) => return Err({ kind: "internal", message: e.message, })
  }
  Ok({
    objective,
    options,
    multilevel,
    assignment: best.assignment,
    metrics: measured,
    initial_value: baseline.initial_value,
    baseline_value: baseline.metrics.value(objective),
    levels: levels.length(),
    coarse_vertices: current.vertex_count(),
    coarse_failures: failures,
    pair_visits: visits,
    moves,
    swaps,
    passes,
    candidates,
    swap_trials: trials,
    search_nodes: search,
    rolled_back: rollback,
    budget_limited: limited ||
    (multilevel.max_pair_visits > 0 && visits >= multilevel.max_pair_visits),
  })
}
