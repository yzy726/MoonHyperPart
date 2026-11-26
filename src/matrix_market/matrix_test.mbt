///|
test "valid/matrix_market pattern columns and row mapping" {
  let m = @matrix_market.parse_matrix(
    "%%MatrixMarket matrix coordinate pattern general\n% source\n4 5 4\n1 3\n1 1\n3 2\n3 4\n",
  ).unwrap()
  assert_eq(m.graph.vertex_count(), 5)
  assert_eq(m.graph.edge_count(), 2)
  assert_eq(m.source_rows, [1, 3])
  assert_eq(m.source_columns, [1, 2, 3, 4, 5])
  assert_eq(m.empty_rows, 2)
  assert_eq(m.graph.pin_at(0, 0), 0)
  assert_eq(m.graph.pin_at(0, 1), 2)
  assert_eq(m.graph.degree(4), 0)
}

///|
test "valid/matrix_market real values ignored including explicit zeros" {
  let m = @matrix_market.parse_matrix(
    "%%MatrixMarket matrix coordinate real general\n2 3 3\n1 1 -1.2e+3\n1 2 0\n2 3 +.5E-2",
  ).unwrap()
  assert_true(m.ignored_values)
  assert_eq(m.graph.pin_count(), 3)
  assert_eq(m.graph.edge_weight(0), 1L)
}

///|
test "valid/matrix_market integer duplicates deduplicated" {
  let m = @matrix_market.parse_matrix(
    "%%MatrixMarket matrix coordinate integer general\r\n2 2 3\r\n1 2 -123456789123456789123456789\r\n1 2 0\r\n2 1 +42\r\n",
  ).unwrap()
  assert_eq(m.duplicate_entries, 1)
  assert_eq(m.entries, 3)
  assert_eq(m.graph.pin_count(), 2)
}

///|
test "edge/matrix_market empty structure preserves all columns" {
  let m = @matrix_market.parse_matrix(
    "%%MatrixMarket matrix coordinate pattern general\n2 3 0\n",
  ).unwrap()
  assert_eq(m.graph.edge_count(), 0)
  assert_eq(m.graph.vertex_count(), 3)
  assert_eq(m.empty_rows, 2)
}

///|
test "invalid/matrix_market unsupported format field and symmetry" {
  for
    header in [
      "matrix array real general", "matrix coordinate complex general", "matrix coordinate real symmetric",
      "matrix coordinate pattern skew-symmetric", "vector coordinate real general",
    ] {
    assert_true(
      @matrix_market.parse_matrix("%%MatrixMarket " + header + "\n2 2 0\n")
      is Err({ code: "matrix_header", line: 1, .. }),
    )
  }
}

///|
test "invalid/matrix_market missing and malformed header" {
  assert_true(@matrix_market.parse_matrix("") is Err(_))
  assert_true(
    @matrix_market.parse_matrix("2 2 0\n") is Err({ code: "matrix_header", .. }),
  )
}

///|
test "invalid/matrix_market invalid dimensions" {
  for dims in ["0 2 0", "2 0 0", "-1 2 0", "2 2 -1", "2 2", "2147483648 2 0"] {
    assert_true(
      @matrix_market.parse_matrix(
        "%%MatrixMarket matrix coordinate pattern general\n" + dims + "\n",
      )
      is Err(_),
    )
  }
}

///|
test "invalid/matrix_market coordinate range and syntax" {
  for pin in ["0 1", "3 1", "1 0", "1 3", "-1 1", "a 1", "1 1 0"] {
    assert_true(
      @matrix_market.parse_matrix(
        "%%MatrixMarket matrix coordinate pattern general\n2 2 1\n" + pin + "\n",
      )
      is Err({ line: 3, .. }),
    )
  }
}

///|
test "invalid/matrix_market exact entry count" {
  assert_true(
    @matrix_market.parse_matrix(
      "%%MatrixMarket matrix coordinate pattern general\n2 2 2\n1 1\n",
    )
    is Err({ code: "matrix_entries", .. }),
  )
  assert_true(
    @matrix_market.parse_matrix(
      "%%MatrixMarket matrix coordinate pattern general\n2 2 0\n1 1\n",
    )
    is Err({ code: "matrix_entries", line: 3, .. }),
  )
}

///|
test "invalid/matrix_market numeric fields checked before ignoring" {
  for value in ["NaN", "Inf", "1.2.3", "1e", "--1", "+", ".", "1e+"] {
    assert_true(
      @matrix_market.parse_matrix(
        "%%MatrixMarket matrix coordinate real general\n1 2 1\n1 1 " +
        value +
        "\n",
      )
      is Err({ code: "matrix_value", .. }),
    )
  }
  assert_true(
    @matrix_market.parse_matrix(
      "%%MatrixMarket matrix coordinate integer general\n1 2 1\n1 1 1.5\n",
    )
    is Err({ code: "matrix_value", .. }),
  )
}

///|
test "invalid/matrix_market dimensions and pins limited before allocation" {
  let limits = @model.Limits::default()
  for
    small in [
      { ..limits, max_vertices: 1, },
      { ..limits, max_edges: 1, },
      { ..limits, max_pins: 1, },
      { ..limits, max_text_bytes: 10, },
    ] {
    assert_true(
      @matrix_market.parse_matrix(
        "%%MatrixMarket matrix coordinate pattern general\n2 2 2\n1 1\n2 2\n",
        limits=small,
      )
      is Err({ code: "limit", .. }),
    )
  }
}

///|
test "valid/matrix_market deterministic coordinate and duplicate ordering" {
  let prefix = "%%MatrixMarket matrix coordinate pattern general\n2 3 4\n"
  let a = @matrix_market.parse_matrix(prefix + "1 1\n1 2\n1 1\n2 3\n").unwrap()
  let b = @matrix_market.parse_matrix(prefix + "2 3\n1 1\n1 1\n1 2\n").unwrap()
  assert_eq(a.source_rows, b.source_rows)
  assert_eq(a.graph.pin_at(0, 0), b.graph.pin_at(0, 0))
  assert_eq(a.graph.pin_at(0, 1), b.graph.pin_at(0, 1))
}
