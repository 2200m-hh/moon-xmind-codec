///|
fn parse_report(path : String) -> @json.Json raise {
  @json.parse(@moon-xmind-codec.report_json(@fs.read_file_to_bytes(path)))
}

///|
fn report_string(value : @json.Json, key : String) -> String raise {
  match value {
    @json.Object(map) =>
      match map.get(key) {
        Some(@json.String(text)) => text
        _ => fail("missing string field: " + key)
      }
    _ => fail("report is not an object")
  }
}

///|
fn report_bool(value : @json.Json, key : String) -> Bool raise {
  match value {
    @json.Object(map) =>
      match map.get(key) {
        Some(@json.True) => true
        Some(@json.False) => false
        _ => fail("missing boolean field: " + key)
      }
    _ => fail("report is not an object")
  }
}

///|
fn report_int(value : @json.Json, key : String) -> Double raise {
  match value {
    @json.Object(map) =>
      match map.get(key) {
        Some(@json.Number(n, ..)) => n
        _ => fail("missing number field: " + key)
      }
    _ => fail("report is not an object")
  }
}

///|
test "report_json summarizes modern package with digest and markdown" {
  let report = parse_report("fixtures/modern/minimal.xmind")
  assert_true(report_bool(report, "ok"))
  assert_eq(report_string(report, "format"), "content.json")
  assert_true(report_string(report, "check").contains("check: PASS"))
  assert_eq(report_string(report, "digest").length(), 64)
  assert_eq(report_int(report, "topics"), 3.0)
  assert_eq(report_int(report, "sheets"), 1.0)
  assert_true(report_string(report, "markdown").contains("#"))
  assert_eq(report_string(report, "version"), @moon-xmind-codec.version())
}

///|
test "report_json summarizes legacy XML into unified fields" {
  let report = parse_report("fixtures/legacy/demo.xmind")
  assert_true(report_bool(report, "ok"))
  assert_eq(report_string(report, "format"), "content.xml")
  assert_eq(report_int(report, "sheets"), 2.0)
  assert_eq(report_int(report, "topics"), 15.0)
  assert_eq(report_string(report, "digest").length(), 64)
}

///|
test "report_json markdown and losses round-trip through JSON escaping" {
  let bytes = @fs.read_file_to_bytes(
    "fixtures/generated/modern-relations.xmind",
  )
  let report = @json.parse(@moon-xmind-codec.report_json(bytes))
  let document = match @moon-xmind-codec.load_document(bytes) {
    Ok(doc) => doc
    Err(message) => fail("expected valid document: " + message)
  }
  let expected = @moon-xmind-codec.to_markdown(document)
  assert_eq(report_string(report, "markdown"), expected.markdown())
  let losses = match report {
    @json.Object(map) => map.get("losses").unwrap()
    _ => fail("not an object")
  }
  match losses {
    @json.Array(items) => {
      assert_eq(items.length(), expected.losses().length())
      for item in items {
        assert_true(item is @json.String(_))
      }
    }
    _ => fail("losses is not an array")
  }
}

///|
test "report_json reports traversal archive as failure without digest" {
  let report = parse_report("fixtures/invalid/traversal.xmind")
  assert_true(!report_bool(report, "ok"))
  assert_eq(
    report_string(report, "check"),
    "check: FAIL unsafe member ../evil.txt: parent-directory segment",
  )
  assert_eq(report_string(report, "digest"), "")
  assert_eq(report_string(report, "markdown"), "")
}

///|
test "report_json handles non-ZIP garbage without raising" {
  let report = @json.parse(@moon-xmind-codec.report_json(b"not a zip package"))
  assert_true(!report_bool(report, "ok"))
  assert_true(report_string(report, "check").contains("check: FAIL"))
  assert_eq(report_int(report, "members"), 0.0)
}

///|
test "report_json fingerprint invariant matches CLI values" {
  let stored = parse_report("fixtures/generated/minimal-stored.xmind")
  let reordered = parse_report("fixtures/generated/minimal-reordered.xmind")
  let changed = parse_report("fixtures/generated/minimal-changed.xmind")
  assert_eq(
    report_string(stored, "digest"),
    "e146142bf5c03df7a5e814ba48d4a693513367300ca30b1ae067ae54a4b64b22",
  )
  assert_eq(report_string(stored, "digest"), report_string(reordered, "digest"))
  assert_true(
    report_string(stored, "digest") != report_string(changed, "digest"),
  )
}
