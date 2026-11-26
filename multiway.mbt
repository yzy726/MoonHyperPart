///|
pub using @multi_metrics {
  type Objective,
  type KMetrics,
  uniform_capacities,
  verify_k,
}

///|
pub using @kway {type KOptions}

///|
pub using @multilevel {type MultilevelOptions, type MultiResult}

///|
pub using @matrix_market {type MatrixInput, parse_matrix}

///|
pub using @report {parse_partition_k, partition_text_k, k_metrics_json}

///|
/// Partition k=2..8 with explicit integer capacities and independently checked
/// multilevel improvement. The original two-way partition API remains available.
pub fn partition_k(
  graph : @model.Hypergraph,
  capacities : Array[Int64],
  objective~ : @multi_metrics.Objective = @multi_metrics.CutNet,
  options~ : @kway.KOptions = @kway.KOptions::default(),
  multilevel~ : @multilevel.MultilevelOptions = @multilevel.MultilevelOptions::default(),
) -> Result[@multilevel.MultiResult, @initial.SolveError] {
  @multilevel.solve(graph, capacities, objective, options~, multilevel~)
}

///|
/// Source row/column maps and explicit structural conversion policy.
pub fn matrix_metadata(matrix : @matrix_market.MatrixInput) -> @json.Json {
  let value : Map[String, @json.Json] = {
    "format": @json.Json::string("matrix-market"),
    "rows": @json.Json::number(matrix.rows.to_double()),
    "columns": @json.Json::number(matrix.columns.to_double()),
    "stored_entries": @json.Json::number(matrix.entries.to_double()),
    "field": @json.Json::string(matrix.field),
    "ignored_values": @json.Json::boolean(matrix.ignored_values),
    "explicit_zeros": "included-as-stored-coordinates",
    "duplicate_entries": @json.Json::number(
      matrix.duplicate_entries.to_double(),
    ),
    "empty_rows": @json.Json::number(matrix.empty_rows.to_double()),
    "source_rows": @json.Json::array(
      matrix.source_rows.map(fn(i) { @json.Json::number(i.to_double()) }),
    ),
    "source_columns": @json.Json::array(
      matrix.source_columns.map(fn(i) { @json.Json::number(i.to_double()) }),
    ),
  }
  @json.Json::object(value)
}

///|
/// Schema 2 report with selected objective, seed, budgets and actual work.
pub fn k_result_json(
  graph : @model.Hypergraph,
  result : @multilevel.MultiResult,
  input~ : @json.Json = @json.Json::null(),
) -> String {
  let o = result.options
  let b = o.refinement
  let l = result.multilevel
  let budget : Map[String, @json.Json] = {
    "starts": @json.Json::number(o.starts.to_double()),
    "search_nodes_per_construction": @json.Json::number(
      o.search_nodes.to_double(),
    ),
    "passes_per_level": @json.Json::number(b.max_passes.to_double()),
    "moves_per_level": @json.Json::number(b.max_moves.to_double()),
    "swap_trials_per_level": @json.Json::number(b.max_swap_trials.to_double()),
    "candidates_per_level": @json.Json::number(b.max_candidates.to_double()),
    "levels": @json.Json::number(l.max_levels.to_double()),
    "min_vertices": @json.Json::number(l.min_vertices.to_double()),
    "pair_visits": @json.Json::number(l.max_pair_visits.to_double()),
  }
  let run : Map[String, @json.Json] = {
    "seed": @json.Json::number(o.seed.to_double()),
    "initial_value": @json.Json::string(result.initial_value.to_string()),
    "single_level_value": @json.Json::string(result.baseline_value.to_string()),
    "levels": @json.Json::number(result.levels.to_double()),
    "coarse_vertices": @json.Json::number(result.coarse_vertices.to_double()),
    "coarse_failures": @json.Json::number(result.coarse_failures.to_double()),
    "pair_visits": @json.Json::number(result.pair_visits.to_double()),
    "moves": @json.Json::number(result.moves.to_double()),
    "swaps": @json.Json::number(result.swaps.to_double()),
    "passes": @json.Json::number(result.passes.to_double()),
    "candidates": @json.Json::number(result.candidates.to_double()),
    "swap_trials": @json.Json::number(result.swap_trials.to_double()),
    "search_nodes": @json.Json::number(result.search_nodes.to_double()),
    "rolled_back": @json.Json::number(result.rolled_back.to_double()),
    "budget_limited": @json.Json::boolean(result.budget_limited),
    "budget": @json.Json::object(budget),
  }
  @report.k_metrics_json(
    graph,
    result.metrics,
    result.objective,
    run=@json.Json::object(run),
    input~,
  )
}
