///|
/// Structural conversion metadata. Maps contain original one-based row/column
/// IDs; empty rows are omitted, isolated columns retained, values ignored.
#derive(Debug)
pub struct MatrixInput {
  graph : @model.Hypergraph
  rows : Int32
  columns : Int32
  entries : Int32
  source_rows : Array[Int32]
  source_columns : Array[Int32]
  duplicate_entries : Int32
  empty_rows : Int32
  field : String
  ignored_values : Bool
}

///|
pub extend MatrixInput with @debug.Debug::{to_repr}

///|
fn fields(line : StringView) -> Array[StringView] {
  let out : Array[StringView] = []
  for part in line.split(" ") {
    for token in part.split("\t") {
      if !token.is_empty() {
        out.push(token)
      }
    }
  }
  out
}

///|
fn count(token : StringView, line : Int32) -> Result[Int32, @model.InputError] {
  let mut n = 0
  if token.is_empty() {
    return Err({
      code: "matrix_integer",
      line,
      message: "expected unsigned decimal count",
    })
  }
  for c in token.iter() {
    if c < '0' || c > '9' {
      return Err({
        code: "matrix_integer",
        line,
        message: "expected unsigned decimal count",
      })
    }
    let digit = c.to_int() - 48
    if n > (2147483647 - digit) / 10 {
      return Err({
        code: "limit",
        line,
        message: "count exceeds addressable input size",
      })
    }
    n = n * 10 + digit
  }
  Ok(n)
}

///|
// Validate decimal syntax without converting the ignored value or limiting its
// precision. NaN, infinity, complex values and incomplete exponents are rejected.
fn numeric(token : StringView, real : Bool) -> Bool {
  let chars = token.iter().to_array()
  let n = chars.length()
  let mut i = 0
  if i < n && (chars[i] == '+' || chars[i] == '-') {
    i += 1
  }
  let mut digits = 0
  while i < n && chars[i] >= '0' && chars[i] <= '9' {
    digits += 1
    i += 1
  }
  if real && i < n && chars[i] == '.' {
    i += 1
    while i < n && chars[i] >= '0' && chars[i] <= '9' {
      digits += 1
      i += 1
    }
  }
  if digits == 0 {
    return false
  }
  if real && i < n && (chars[i] == 'e' || chars[i] == 'E') {
    i += 1
    if i < n && (chars[i] == '+' || chars[i] == '-') {
      i += 1
    }
    let start = i
    while i < n && chars[i] >= '0' && chars[i] <= '9' {
      i += 1
    }
    if i == start {
      return false
    }
  }
  i == n
}

///|
/// Parse Matrix Market coordinate pattern/integer/real GENERAL input. Stored
/// coordinates define structure even for explicit zero values. Symmetry-compressed
/// input is rejected rather than silently dropping its implied upper triangle.
pub fn parse_matrix(
  text : StringView,
  limits~ : @model.Limits = @model.Limits::default(),
) -> Result[MatrixInput, @model.InputError] {
  if limits.max_vertices < 1 ||
    limits.max_edges < 0 ||
    limits.max_pins < 0 ||
    limits.max_text_bytes < 0 {
    return Err({ code: "limit", line: 0, message: "invalid resource limits", })
  }
  if text.length() > limits.max_text_bytes ||
    @utf8.encode(text).length() > limits.max_text_bytes {
    return Err({
      code: "limit",
      line: 0,
      message: "input text byte limit exceeded",
    })
  }
  let lines = text.split("\n").to_array()
  let h = fields(lines[0].trim())
  if h.length() != 5 ||
    h[0] != "%%MatrixMarket" ||
    h[1] != "matrix" ||
    h[2] != "coordinate" ||
    (h[3] != "pattern" && h[3] != "real" && h[3] != "integer") ||
    h[4] != "general" {
    return Err({
      code: "matrix_header",
      line: 1,
      message: "expected coordinate pattern/integer/real general Matrix Market header",
    })
  }
  let field = h[3].to_owned()
  let mut pos = 1
  while pos < lines.length() &&
        (lines[pos].trim().is_empty() || lines[pos].trim().has_prefix("%")) {
    pos += 1
  }
  if pos == lines.length() {
    return Err({
      code: "matrix_dimensions",
      line: 0,
      message: "missing matrix dimensions",
    })
  }
  let dims = fields(lines[pos].trim())
  if dims.length() != 3 {
    return Err({
      code: "matrix_dimensions",
      line: pos + 1,
      message: "expected rows, columns and entry count",
    })
  }
  let rows = match count(dims[0], pos + 1) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let columns = match count(dims[1], pos + 1) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  let entries = match count(dims[2], pos + 1) {
    Ok(n) => n
    Err(e) => return Err(e)
  }
  if rows == 0 || columns == 0 {
    return Err({
      code: "matrix_dimensions",
      line: pos + 1,
      message: "matrix dimensions must be positive",
    })
  }
  if rows > limits.max_edges ||
    columns > limits.max_vertices ||
    entries > limits.max_pins ||
    rows == 2147483647 ||
    columns == 2147483647 {
    return Err({
      code: "limit",
      line: pos + 1,
      message: "matrix dimensions or stored entries exceed resource limits",
    })
  }
  let row_pins : Array[Array[Int32]] = Array::makei(rows, fn(_) { [] })
  let mut read = 0
  pos += 1
  while pos < lines.length() {
    let line = lines[pos].trim()
    if line.is_empty() || line.has_prefix("%") {
      pos += 1
      continue
    }
    if read == entries {
      return Err({
        code: "matrix_entries",
        line: pos + 1,
        message: "extra coordinate record",
      })
    }
    let f = fields(line)
    let required = if field == "pattern" { 2 } else { 3 }
    if f.length() != required {
      return Err({
        code: "matrix_coordinate",
        line: pos + 1,
        message: "incorrect coordinate field count",
      })
    }
    let row = match count(f[0], pos + 1) {
      Ok(n) => n
      Err(e) => return Err(e)
    }
    let col = match count(f[1], pos + 1) {
      Ok(n) => n
      Err(e) => return Err(e)
    }
    if row < 1 || row > rows || col < 1 || col > columns {
      return Err({
        code: "matrix_coordinate",
        line: pos + 1,
        message: "coordinate outside matrix dimensions",
      })
    }
    if required == 3 && !numeric(f[2], field == "real") {
      return Err({
        code: "matrix_value",
        line: pos + 1,
        message: "invalid ignored numeric field",
      })
    }
    row_pins[row - 1].push(col - 1)
    read += 1
    pos += 1
  }
  if read != entries {
    return Err({
      code: "matrix_entries",
      line: 0,
      message: "missing coordinate records",
    })
  }
  let edges : Array[Array[Int32]] = []
  let source_rows : Array[Int32] = []
  let mut duplicates = 0
  for r in 0..<rows {
    let pins = row_pins[r]
    if pins.is_empty() {
      continue
    }
    pins.sort()
    let unique : Array[Int32] = []
    let mut previous = -1
    for p in pins {
      if p != previous {
        unique.push(p)
        previous = p
      } else {
        duplicates += 1
      }
    }
    edges.push(unique)
    source_rows.push(r + 1)
  }
  let graph = match
    @model.build(
      Array::make(columns, 1L),
      edges,
      Array::make(edges.length(), 1L),
      limits~,
    ) {
    Ok(g) => g
    Err(e) => return Err(e)
  }
  Ok({
    graph,
    rows,
    columns,
    entries,
    source_rows,
    source_columns: Array::makei(columns, fn(i) { i + 1 }),
    duplicate_entries: duplicates,
    empty_rows: rows - edges.length(),
    field,
    ignored_values: field != "pattern",
  })
}
