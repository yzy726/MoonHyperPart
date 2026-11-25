///|
priv struct State {
  a : Array[Int32]
  counts : Array[Int32]
  lambda : Array[Int32]
  loads : Array[Int64]
  sizes : Array[Int32]
  k : Int32
  objective : @metrics.Objective
  mut value : Int64
}

///|
fn State::new(
  g : @model.Hypergraph,
  a : Array[Int32],
  m : @metrics.KMetrics,
  objective : @metrics.Objective,
) -> State {
  let k = m.capacities.length()
  let counts = Array::make(g.edge_count() * k, 0)
  let lambda = Array::make(g.edge_count(), 0)
  for e in 0..<g.edge_count() {
    for i in 0..<g.edge_size(e) {
      counts[e * k + a[g.pin_at(e, i)]] += 1
    }
    for p in 0..<k {
      if counts[e * k + p] > 0 {
        lambda[e] += 1
      }
    }
  }
  {
    a: a.copy(),
    counts,
    lambda,
    loads: m.part_weights.copy(),
    sizes: m.part_sizes.copy(),
    k,
    objective,
    value: m.value(objective),
  }
}

///|
fn score(lambda : Int32, objective : @metrics.Objective) -> Int32 {
  match objective {
    @metrics.CutNet => if lambda > 1 { 1 } else { 0 }
    @metrics.Connectivity => lambda - 1
  }
}

///|
fn State::gain(
  self : State,
  g : @model.Hypergraph,
  v : Int32,
  to : Int32,
) -> Int64 {
  let from = self.a[v]
  let mut gain = 0L
  for i in 0..<g.degree(v) {
    let e = g.incident_at(v, i)
    let after = self.lambda[e] -
      (if self.counts[e * self.k + from] == 1 { 1 } else { 0 }) +
      (if self.counts[e * self.k + to] == 0 { 1 } else { 0 })
    gain += (score(self.lambda[e], self.objective) -
      score(after, self.objective)).to_int64() *
      g.edge_weight(e)
  }
  gain
}

///|
fn State::apply(
  self : State,
  g : @model.Hypergraph,
  v : Int32,
  to : Int32,
) -> Unit {
  let from = self.a[v]
  self.value -= self.gain(g, v, to)
  for i in 0..<g.degree(v) {
    let e = g.incident_at(v, i)
    self.counts[e * self.k + from] -= 1
    if self.counts[e * self.k + from] == 0 {
      self.lambda[e] -= 1
    }
    if self.counts[e * self.k + to] == 0 {
      self.lambda[e] += 1
    }
    self.counts[e * self.k + to] += 1
  }
  self.a[v] = to
  self.loads[from] -= g.vertex_weight(v)
  self.loads[to] += g.vertex_weight(v)
  self.sizes[from] -= 1
  self.sizes[to] += 1
}

///|
// Two sequential gain updates count shared incident nets exactly once overall.
// This temporary state is restored before selection and is never published.
fn State::swap_gain(
  self : State,
  g : @model.Hypergraph,
  a : Int32,
  b : Int32,
) -> Int64 {
  let from = self.a[a]
  let to = self.a[b]
  let before = self.value
  self.apply(g, a, to)
  let after = self.value - self.gain(g, b, from)
  self.apply(g, a, from)
  before - after
}

///|
priv struct Choice {
  v : Int32
  to : Int32
  other : Int32
  gain : Int64
}

///|
priv struct Work {
  mut candidates : Int32
  mut swap_trials : Int32
}

///|
fn select(
  g : @model.Hypergraph,
  s : State,
  caps : Array[Int64],
  locked : Array[Bool],
  budget : @refine.RefinementBudget,
  work : Work,
  remaining_moves : Int32,
) -> Choice? {
  let mut best : Choice? = None
  for v in 0..<g.vertex_count() {
    if work.candidates >= budget.max_candidates {
      break
    }
    for to in 0..<s.k {
      if work.candidates >= budget.max_candidates {
        break
      }
      work.candidates += 1
      if locked[v] ||
        to == s.a[v] ||
        s.sizes[s.a[v]] <= 1 ||
        g.vertex_weight(v) > caps[to] - s.loads[to] {
        continue
      }
      let gain = s.gain(g, v, to)
      if (match best {
          None => true
          Some(b) => gain > b.gain
        }) {
        best = Some({ v, to, other: -1, gain, })
      }
    }
  }
  if remaining_moves < 2 {
    return best
  }
  for a in 0..<g.vertex_count() {
    if work.swap_trials >= budget.max_swap_trials {
      break
    }
    for b in (a + 1)..<g.vertex_count() {
      if work.swap_trials >= budget.max_swap_trials {
        break
      }
      work.swap_trials += 1
      if locked[a] || locked[b] || s.a[a] == s.a[b] {
        continue
      }
      let pa = s.a[a]
      let pb = s.a[b]
      if g.vertex_weight(b) > caps[pa] - (s.loads[pa] - g.vertex_weight(a)) ||
        g.vertex_weight(a) > caps[pb] - (s.loads[pb] - g.vertex_weight(b)) {
        continue
      }
      let gain = s.swap_gain(g, a, b)
      if (match best {
          None => true
          Some(c) => gain > c.gain
        }) {
        best = Some({ v: a, to: pb, other: b, gain, })
      }
    }
  }
  best
}

///|
/// Objective-specific FM with feasible single moves/atomic swaps and best-prefix rollback.
pub fn improve(
  g : @model.Hypergraph,
  assignment : Array[Int32],
  caps : Array[Int64],
  objective : @metrics.Objective,
  budget~ : @refine.RefinementBudget = @refine.RefinementBudget::default(),
) -> Result[KResult, @initial.SolveError] {
  let opts = KOptions::default()
  match validate(g, caps, objective, { ..opts, refinement: budget, }) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let initial = match @metrics.verify_k(g, assignment, caps) {
    Ok(m) => m
    Err(e) => return Err({ kind: "validation", message: e.message, })
  }
  let s = State::new(g, assignment, initial, objective)
  let work : Work = { candidates: 0, swap_trials: 0, }
  let mut moves = 0
  let mut swaps = 0
  let mut passes = 0
  let mut rolled_back = 0
  let mut measured = initial
  while passes < budget.max_passes && moves < budget.max_moves {
    if work.candidates >= budget.max_candidates &&
      work.swap_trials >= budget.max_swap_trials {
      break
    }
    passes += 1
    let locked = Array::make(g.vertex_count(), false)
    let history : Array[(Int32, Int32, Int32, Int32)] = []
    let start_value = s.value
    let mut best_value = start_value
    let mut prefix = 0
    while moves < budget.max_moves {
      let c = match
        select(g, s, caps, locked, budget, work, budget.max_moves - moves) {
        Some(c) => c
        None => break
      }
      let from = s.a[c.v]
      s.apply(g, c.v, c.to)
      moves += 1
      locked[c.v] = true
      if c.other >= 0 {
        s.apply(g, c.other, from)
        moves += 1
        swaps += 1
        locked[c.other] = true
      }
      history.push((c.v, from, c.to, c.other))
      if s.value < best_value {
        best_value = s.value
        prefix = history.length()
      }
    }
    let mut i = history.length()
    while i > prefix {
      i -= 1
      let (v, from, to, other) = history[i]
      if other >= 0 {
        s.apply(g, other, to)
        rolled_back += 1
      }
      s.apply(g, v, from)
      rolled_back += 1
    }
    measured = match @metrics.verify_k(g, s.a, caps) {
      Ok(m) => m
      Err(e) => return Err({ kind: "internal", message: e.message, })
    }
    if measured.value(objective) != s.value ||
      s.value != best_value ||
      s.value > start_value {
      return Err({
        kind: "internal",
        message: "multiway FM disagrees with independent verification",
      })
    }
    if s.value == start_value {
      break
    }
  }
  let limited = budget.max_passes > 0 &&
    (
      moves >= budget.max_moves ||
      work.candidates >= budget.max_candidates ||
      (budget.max_swap_trials > 0 && work.swap_trials >= budget.max_swap_trials) ||
      passes == budget.max_passes
    )
  Ok({
    assignment: s.a,
    metrics: measured,
    initial_value: initial.value(objective),
    starts_tried: 0,
    search_nodes: 0,
    moves,
    swaps,
    passes,
    candidates: work.candidates,
    swap_trials: work.swap_trials,
    rolled_back,
    budget_limited: limited,
  })
}
