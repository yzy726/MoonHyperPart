///|
priv struct Rng {
  mut state : UInt32
}

///|
fn Rng::next(self : Rng) -> UInt32 {
  let mut x = self.state
  x = x ^ (x << 13)
  x = x ^ (x >> 17)
  x = x ^ (x << 5)
  self.state = x
  x
}

///|
fn greedy(
  g : @model.Hypergraph,
  order : Array[Int32],
  caps : Array[Int64],
) -> Array[Int32]? {
  let k = caps.length()
  let a = Array::make(order.length(), -1)
  let loads = Array::make(k, 0L)
  let sizes = Array::make(k, 0)
  let mut empty = k
  for i in 0..<order.length() {
    let v = order[i]
    let w = g.vertex_weight(v)
    let force_empty = order.length() - i == empty
    let mut best = -1
    for p in 0..<k {
      if (force_empty && sizes[p] != 0) || w > caps[p] - loads[p] {
        continue
      }
      if best < 0 || loads[p] < loads[best] {
        best = p
      }
    }
    if best < 0 {
      return None
    }
    if sizes[best] == 0 {
      empty -= 1
    }
    a[v] = best
    loads[best] += w
    sizes[best] += 1
  }
  Some(a)
}

///|
// Iterative search: bounded candidate visits, O(n+k) storage, no recursive stack.
fn repair(
  g : @model.Hypergraph,
  order : Array[Int32],
  caps : Array[Int64],
  budget : Int32,
) -> (Array[Int32]?, Int32) {
  let n = order.length()
  let k = caps.length()
  let a = Array::make(n, -1)
  let choices = Array::make(n, 0)
  let loads = Array::make(k, 0L)
  let sizes = Array::make(k, 0)
  let mut depth = 0
  let mut used = 0
  let mut empty = k
  while depth >= 0 {
    if depth == n {
      if empty == 0 {
        return (Some(a), used)
      }
      depth -= 1
      let v = order[depth]
      let p = a[v]
      loads[p] -= g.vertex_weight(v)
      sizes[p] -= 1
      if sizes[p] == 0 {
        empty += 1
      }
      a[v] = -1
      continue
    }
    if choices[depth] == k {
      choices[depth] = 0
      depth -= 1
      if depth >= 0 {
        let v = order[depth]
        let p = a[v]
        loads[p] -= g.vertex_weight(v)
        sizes[p] -= 1
        if sizes[p] == 0 {
          empty += 1
        }
        a[v] = -1
      }
      continue
    }
    if used >= budget {
      return (None, used)
    }
    used += 1
    let p = choices[depth]
    choices[depth] += 1
    let v = order[depth]
    if g.vertex_weight(v) > caps[p] - loads[p] ||
      (n - depth == empty && sizes[p] != 0) {
      continue
    }
    a[v] = p
    loads[p] += g.vertex_weight(v)
    if sizes[p] == 0 {
      empty -= 1
    }
    sizes[p] += 1
    depth += 1
    if depth < n {
      choices[depth] = 0
    }
  }
  (None, used)
}

///|
/// Construct a feasible assignment with seeded multi-start packing and bounded repair.
pub fn construct(
  g : @model.Hypergraph,
  caps : Array[Int64],
  objective : @metrics.Objective,
  options~ : KOptions = KOptions::default(),
) -> Result[KResult, @initial.SolveError] {
  match validate(g, caps, objective, options) {
    Err(e) => return Err(e)
    Ok(_) => ()
  }
  let mut remaining = g.total_vertex_weight()
  let mut largest = 0L
  for cap in caps {
    if cap > largest {
      largest = cap
    }
    remaining = if cap >= remaining { 0L } else { remaining - cap }
  }
  if g.vertex_count() < caps.length() || remaining > 0L {
    return Err({
      kind: "impossible",
      message: "insufficient vertices or total capacity",
    })
  }
  for v in 0..<g.vertex_count() {
    if g.vertex_weight(v) > largest {
      return Err({
        kind: "impossible",
        message: "a vertex exceeds every capacity",
      })
    }
  }
  let order = Array::makei(g.vertex_count(), fn(i) { i })
  order.sort_by(fn(a, b) {
    if g.vertex_weight(a) > g.vertex_weight(b) {
      -1
    } else if g.vertex_weight(a) < g.vertex_weight(b) {
      1
    } else {
      a.compare(b)
    }
  })
  let rng : Rng = {
    state: if options.seed == 0U {
      2463534242U
    } else {
      options.seed
    },
  }
  let mut best : KResult? = None
  for start in 0..<options.starts {
    let current = order.copy()
    if start > 0 {
      let mut i = current.length() - 1
      while i > 0 {
        let j = (rng.next() % (i + 1).reinterpret_as_uint()).reinterpret_as_int()
        let v = current[i]
        current[i] = current[j]
        current[j] = v
        i -= 1
      }
    }
    if greedy(g, current, caps) is Some(a) {
      let m = match @metrics.verify_k(g, a, caps) {
        Ok(m) => m
        Err(_) => continue
      }
      let better = match best {
        None => true
        Some(b) => m.value(objective) < b.initial_value
      }
      if better {
        best = Some({
          assignment: a,
          metrics: m,
          initial_value: m.value(objective),
          starts_tried: options.starts,
          search_nodes: 0,
          moves: 0,
          swaps: 0,
          passes: 0,
          candidates: 0,
          swap_trials: 0,
          rolled_back: 0,
          budget_limited: false,
        })
      }
    }
  }
  if best is Some(result) {
    return Ok(result)
  }
  let (assignment, used) = repair(g, order, caps, options.search_nodes)
  if assignment is Some(a) {
    let m = match @metrics.verify_k(g, a, caps) {
      Ok(m) => m
      Err(e) => return Err({ kind: "internal", message: e.message, })
    }
    return Ok({
      assignment: a,
      metrics: m,
      initial_value: m.value(objective),
      starts_tried: options.starts,
      search_nodes: used,
      moves: 0,
      swaps: 0,
      passes: 0,
      candidates: 0,
      swap_trials: 0,
      rolled_back: 0,
      budget_limited: false,
    })
  }
  Err({
    kind: "search_exhausted",
    message: "no feasible assignment found within construction budget",
  })
}

///|
/// Construct then refine a complete k-way assignment, with independent verification.
pub fn solve(
  g : @model.Hypergraph,
  caps : Array[Int64],
  objective : @metrics.Objective,
  options~ : KOptions = KOptions::default(),
) -> Result[KResult, @initial.SolveError] {
  let initial = match construct(g, caps, objective, options~) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  let r = match
    improve(g, initial.assignment, caps, objective, budget=options.refinement) {
    Ok(r) => r
    Err(e) => return Err(e)
  }
  Ok({
    ..r,
    starts_tried: initial.starts_tried,
    search_nodes: initial.search_nodes,
  })
}
