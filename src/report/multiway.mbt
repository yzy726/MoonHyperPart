///|
/// One canonical decimal ID per vertex, explicitly parameterized by k=2..8.
pub fn parse_partition_k(
  text : StringView,
  vertex_count : Int32,
  k : Int32,
  limits~ : @model.Limits = @model.Limits::default(),
) -> Result[Array[Int32], @model.InputError] {
  if k < 2 || k > 8 {
    return Err({
      code: "capacity_count",
      line: 0,
      message: "k must be in 2..8",
    })
  }
  if vertex_count < 1 ||
    vertex_count > limits.max_vertices ||
    text.length() > limits.max_text_bytes ||
    @utf8.encode(text).length() > limits.max_text_bytes {
    return Err({
      code: "limit",
      line: 0,
      message: "partition input exceeds resource limits",
    })
  }
  let lines = text.split("\n").to_array()
  let count = if lines.length() > 0 && lines[lines.length() - 1].is_empty() {
    lines.length() - 1
  } else {
    lines.length()
  }
  if count != vertex_count {
    return Err({
      code: "assignment_count",
      line: 0,
      message: "partition file must have one line per vertex",
    })
  }
  let a : Array[Int32] = []
  for i in 0..<count {
    let p = match lines[i].trim() {
      "0" => 0
      "1" => 1
      "2" => 2
      "3" => 3
      "4" => 4
      "5" => 5
      "6" => 6
      "7" => 7
      _ => -1
    }
    if p < 0 || p >= k {
      return Err({
        code: "partition_id",
        line: i + 1,
        message: "partition ID outside 0..k-1",
      })
    }
    a.push(p)
  }
  Ok(a)
}

///|
/// Export only independently verified complete, capacity-feasible partitions.
pub fn partition_text_k(
  g : @model.Hypergraph,
  a : Array[Int32],
  capacities : Array[Int64],
) -> Result[String, @model.InputError] {
  match @multi_metrics.verify_k(g, a, capacities) {
    Err(e) => Err(e)
    Ok(_) => Ok(a.map(fn(p) { p.to_string() }).join("\n") + "\n")
  }
}

///|
/// Schema 2 measurements; weights and objectives remain exact decimal strings.
pub fn k_metrics_json(
  g : @model.Hypergraph,
  m : @multi_metrics.KMetrics,
  objective : @multi_metrics.Objective,
  run~ : Json = Json::null(),
  input~ : Json = Json::null(),
) -> String {
  let value : Map[String, Json] = {
    "schema_version": Json::number(2.0),
    "status": Json::string("ok"),
    "vertices": Json::number(g.vertex_count().to_double()),
    "edges": Json::number(g.edge_count().to_double()),
    "pins": Json::number(g.pin_count().to_double()),
    "k": Json::number(m.capacities.length().to_double()),
    "objective": Json::string(objective.name()),
    "objective_value": Json::string(m.value(objective).to_string()),
    "cut_net": Json::string(m.cut_net.to_string()),
    "connectivity": Json::string(m.connectivity.to_string()),
    "part_weights": Json::array(
      m.part_weights.map(fn(w) { Json::string(w.to_string()) }),
    ),
    "part_sizes": Json::array(
      m.part_sizes.map(fn(s) { Json::number(s.to_double()) }),
    ),
    "capacities": Json::array(
      m.capacities.map(fn(c) { Json::string(c.to_string()) }),
    ),
    "max_to_average": Json::number(m.max_to_average),
    "run": run,
    "input": input,
  }
  Json::object(value).stringify()
}
