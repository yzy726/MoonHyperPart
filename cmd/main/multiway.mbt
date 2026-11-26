///|
async fn execute_k(command : @cli.Command, text : StringView) -> Int32 {
  let mut input = @json.Json::null()
  let graph = if command.format == "matrix-market" {
    let matrix = match @lib.parse_matrix(text, limits=command.limits) {
      Ok(m) => m
      Err(e) => {
        println(@lib.error_json(e))
        return 2
      }
    }
    input = @lib.matrix_metadata(matrix)
    matrix.graph
  } else {
    match @lib.parse(text, limits=command.limits) {
      Ok(g) => g
      Err(e) => {
        println(@lib.error_json(e))
        return 2
      }
    }
  }
  if command.action == "inspect" {
    let summary : Map[String, @json.Json] = {
      "schema_version": @json.Json::number(2.0),
      "status": @json.Json::string("ok"),
      "vertices": @json.Json::number(graph.vertex_count().to_double()),
      "edges": @json.Json::number(graph.edge_count().to_double()),
      "pins": @json.Json::number(graph.pin_count().to_double()),
      "vertex_weight": @json.Json::string(
        graph.total_vertex_weight().to_string(),
      ),
      "edge_weight": @json.Json::string(graph.total_edge_weight().to_string()),
      "input": input,
    }
    println(@json.Json::object(summary).stringify())
    return 0
  }
  let capacities = match command.capacities {
    Some(c) => c
    None =>
      match
        @lib.uniform_capacities(
          graph.total_vertex_weight(),
          command.parts,
          command.imbalance_permille,
        ) {
        Ok(c) => c
        Err(e) => {
          println(@lib.error_json(e))
          return 2
        }
      }
  }
  if command.action == "verify" {
    let path = match command.partition_file {
      Some(p) => p
      None => return 6
    }
    let partition = match read_limited(path, command.limits.max_text_bytes) {
      Ok(t) => t
      Err(e) => {
        println(@lib.error_json(e))
        return 4
      }
    }
    let a = match
      @lib.parse_partition_k(
        partition,
        graph.vertex_count(),
        command.parts,
        limits=command.limits,
      ) {
      Ok(a) => a
      Err(e) => {
        println(@lib.error_json(e))
        return 4
      }
    }
    let m = match @lib.verify_k(graph, a, capacities) {
      Ok(m) => m
      Err(e) => {
        println(@lib.error_json(e))
        return 4
      }
    }
    let json = @lib.k_metrics_json(graph, m, command.objective, input~)
    if command.report is Some(path) {
      write_outputs([(path, json + "\n")])
    }
    println(json)
    return 0
  }
  let r = match
    @lib.partition_k(
      graph,
      capacities,
      objective=command.objective,
      options={
        seed: command.options.seed,
        starts: command.options.starts,
        search_nodes: command.options.search_nodes,
        refinement: command.options.refinement,
      },
      multilevel=command.multilevel,
    ) {
    Ok(r) => r
    Err(e) => {
      println(@lib.error_json({ code: e.kind, line: 0, message: e.message, }))
      return match e.kind {
        "options" | "overflow" => 2
        "impossible" | "search_exhausted" => 3
        "validation" => 4
        _ => 6
      }
    }
  }
  let content = match @lib.partition_text_k(graph, r.assignment, capacities) {
    Ok(t) => t
    Err(e) => {
      println(@lib.error_json(e))
      return 6
    }
  }
  let json = @lib.k_result_json(graph, r, input~)
  let outputs : Array[(String, String)] = []
  if command.report is Some(path) {
    outputs.push((path, json + "\n"))
  }
  let path = match command.output {
    Some(p) => p
    None => return 6
  }
  outputs.push((path, content))
  write_outputs(outputs)
  println(json)
  0
}
