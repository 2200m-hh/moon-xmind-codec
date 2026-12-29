///|
fn lint_parse(text : String) -> @moon-xmind-codec.LintReport raise {
  match @moon-xmind-codec.parse_document(text) {
    Ok(document) => @moon-xmind-codec.lint_document(document)
    Err(message) => fail("test document should parse: " + message)
  }
}

///|
fn lint_has_code(report : @moon-xmind-codec.LintReport, code : String) -> Bool {
  for issue in report.issues() {
    if issue.code() == code {
      return true
    }
  }
  false
}

///|
fn lint_field_bool(map : Map[String, @json.Json], key : String) -> Bool? {
  match map.get(key) {
    Some(@json.True) => Some(true)
    Some(@json.False) => Some(false)
    _ => None
  }
}

///|
fn lint_field_number(map : Map[String, @json.Json], key : String) -> Double? {
  match map.get(key) {
    Some(@json.Number(n, ..)) => Some(n)
    _ => None
  }
}

///|
fn lint_field_string(map : Map[String, @json.Json], key : String) -> String? {
  match map.get(key) {
    Some(@json.String(text)) => Some(text)
    _ => None
  }
}

///|
test "lint: existing modern and legacy fixtures have zero errors" {
  let fixtures = [
    "fixtures/modern/minimal.xmind", "fixtures/modern/metadata.xmind", "fixtures/modern/multiple-sheets.xmind",
    "fixtures/modern/real-app-fixture.xmind", "fixtures/generated/modern-relations.xmind",
    "fixtures/generated/minimal-changed.xmind", "fixtures/legacy/demo.xmind",
  ]
  for path in fixtures {
    let report = match
      @moon-xmind-codec.lint_bytes(@fs.read_file_to_bytes(path)) {
      Ok(report) => report
      Err(message) => fail("fixture should lint: " + message)
    }
    assert_eq(report.error_count(), 0)
    assert_true(report.is_clean())
    assert_eq(report.sheets() >= 1, true)
  }
}

///|
test "lint: modern-relations fixture is completely clean" {
  let bytes = @fs.read_file_to_bytes(
    "fixtures/generated/modern-relations.xmind",
  )
  let report = match @moon-xmind-codec.lint_bytes(bytes) {
    Ok(report) => report
    Err(message) => fail(message)
  }
  assert_eq(report.error_count(), 0)
  assert_eq(report.warning_count(), 0)
  assert_true(
    report.to_string().has_prefix("lint: PASS sheets=1 errors=0 warnings=0"),
  )
}

///|
test "lint: duplicate sheet, topic and relationship ids are errors" {
  let text =
    #|[{"id":"s1","title":"One","rootTopic":{"id":"root","title":"Root","children":{"attached":[{"id":"a","title":"A"},{"id":"a","title":"A again"}]}},"relationships":[{"id":"r1","end1Id":"a","end2Id":"root","title":"ok"},{"id":"r1","end1Id":"a","end2Id":"root","title":"dup"}]},{"id":"s1","title":"Two","rootTopic":{"id":"root","title":"Root2"}}]
  let report = lint_parse(text)
  assert_false(report.is_clean())
  assert_true(lint_has_code(report, "duplicate-sheet-id"))
  assert_true(lint_has_code(report, "duplicate-topic-id"))
  assert_true(lint_has_code(report, "duplicate-relationship-id"))
  assert_eq(report.error_count(), 3)
  assert_true(report.to_string().has_prefix("lint: FAIL"))
}

///|
test "lint: dangling and empty relationship endpoints are errors" {
  let text =
    #|[{"id":"s1","title":"Sheet","rootTopic":{"id":"root","title":"Root","children":{"attached":[{"id":"a","title":"A"}]}},"relationships":[{"id":"r1","end1Id":"a","end2Id":"missing","title":"bad end"},{"id":"r2","end1Id":"","end2Id":"root","title":"empty end"},{"id":"r3","end1Id":"a","end2Id":"root","title":"good"}]}]
  let report = lint_parse(text)
  assert_eq(report.error_count(), 2)
  for issue in report.issues() {
    assert_eq(issue.code(), "dangling-relationship")
    assert_eq(issue.path(), "relationships")
    assert_true(issue.is_error())
  }
  let rendered = report.to_string()
  assert_true(rendered.contains("r1"))
  assert_true(rendered.contains("missing"))
  assert_true(rendered.contains("r2"))
  assert_true(rendered.contains("end1Id is empty"))
}

///|
test "lint: summary target and range validation" {
  let text =
    #|[{"id":"s1","title":"Sheet","rootTopic":{"id":"root","title":"Root","children":{"attached":[{"id":"p","title":"Parent","summaries":[{"id":"sm-bad","range":"(0,0)","topicId":"ghost"},{"id":"sm-range","range":"(0,5)","topicId":"sum1"}],"children":{"attached":[{"id":"c1","title":"C1"}],"summary":[{"id":"sum1","title":"Summary"}]}}]}}}]
  let report = lint_parse(text)
  assert_eq(report.error_count(), 2)
  assert_true(lint_has_code(report, "dangling-summary-topic"))
  assert_true(lint_has_code(report, "invalid-summary-range"))
  let rendered = report.to_string()
  assert_true(rendered.contains("sm-bad"))
  assert_true(rendered.contains("ghost"))
  assert_true(rendered.contains("0..=0"))
}

///|
test "lint: boundary range must be well formed and inside child count" {
  let text =
    #|[{"id":"s1","title":"Sheet","rootTopic":{"id":"root","title":"Root","children":{"attached":[{"id":"p","title":"Parent","boundaries":[{"id":"ok","title":"OK","range":"(0,1)"},{"id":"bad-format","title":"Bad","range":"0-1"},{"id":"reversed","title":"Rev","range":"(1,0)"},{"id":"too-far","title":"Far","range":"(0,2)"}],"children":{"attached":[{"id":"c1","title":"C1"},{"id":"c2","title":"C2"}]}},{"id":"leaf","title":"Leaf","boundaries":[{"id":"no-kids","title":"No kids","range":"(0,0)"}]}]}}}]
  let report = lint_parse(text)
  assert_eq(report.error_count(), 4)
  assert_true(lint_has_code(report, "invalid-boundary-range"))
  let rendered = report.to_string()
  assert_true(rendered.contains("bad-format"))
  assert_true(rendered.contains("start > end"))
  assert_true(rendered.contains("no child topics"))
  assert_true(rendered.contains("0..=1"))
}

///|
test "lint: empty titles and duplicate labels are warnings only" {
  let text =
    #|[{"id":"s1","title":"Sheet","rootTopic":{"id":"root","title":"  ","labels":["x","x","y"],"children":{"attached":[{"id":"a","title":"A","labels":["l","l"]}]}}}]
  let report = lint_parse(text)
  assert_eq(report.error_count(), 0)
  assert_eq(report.warning_count(), 3)
  assert_true(report.is_clean())
  assert_true(lint_has_code(report, "empty-title"))
  assert_true(lint_has_code(report, "duplicate-label"))
  assert_true(
    report.to_string().has_prefix("lint: PASS sheets=1 errors=0 warnings=3"),
  )
}

///|
test "lint: lint_json exposes stable machine-readable fields" {
  let text =
    #|[{"id":"s1","title":"Sheet","rootTopic":{"id":"root","title":"Root"},"relationships":[{"id":"r1","end1Id":"root","end2Id":"ghost","title":"bad"}]}]
  let doc = match @moon-xmind-codec.parse_document(text) {
    Ok(document) => document
    Err(message) => fail(message)
  }
  let out = @moon-xmind-codec.to_xmind_bytes(doc) catch {
    error => fail("write failed: " + error.to_string())
  }
  let parsed = @json.parse(@moon-xmind-codec.lint_json(out)) catch {
    error => fail(error.to_string())
  }
  match parsed {
    @json.Object(map) => {
      assert_eq(lint_field_bool(map, "ok"), Some(false))
      assert_eq(lint_field_number(map, "errors"), Some(1.0))
      assert_eq(lint_field_number(map, "warnings"), Some(0.0))
      match map.get("issues") {
        Some(@json.Array(items)) => {
          assert_eq(items.length(), 1)
          match items[0] {
            @json.Object(issue) => {
              assert_eq(
                lint_field_string(issue, "code"),
                Some("dangling-relationship"),
              )
              assert_eq(lint_field_string(issue, "severity"), Some("error"))
              assert_eq(lint_field_string(issue, "topicId"), Some("r1"))
            }
            _ => fail("issue should be an object")
          }
        }
        _ => fail("issues should be an array")
      }
    }
    _ => fail("lint json should be an object")
  }
  let bad = @moon-xmind-codec.lint_json(b"not a zip")
  assert_true(bad.contains("\"ok\":false"))
  assert_true(bad.contains("\"error\":"))
  assert_false(bad.contains("lint.mbt"))
}

///|
test "lint: report_json embeds lint results" {
  let bytes = @fs.read_file_to_bytes(
    "fixtures/generated/modern-relations.xmind",
  )
  let parsed = @json.parse(@moon-xmind-codec.report_json(bytes)) catch {
    error => fail(error.to_string())
  }
  match parsed {
    @json.Object(map) =>
      match map.get("lint") {
        Some(@json.Object(lint)) => {
          assert_eq(lint_field_bool(lint, "ok"), Some(true))
          assert_eq(lint_field_number(lint, "errors"), Some(0.0))
          assert_eq(lint_field_number(lint, "warnings"), Some(0.0))
        }
        _ => fail("report should contain a lint object")
      }
    _ => fail("report should be an object")
  }
}

///|
test "lint: duplicate boundary and summary ids are errors" {
  let text =
    #|[{"id":"s","title":"S","rootTopic":{"id":"r","title":"R","children":{"attached":[{"id":"a","title":"A"}],"summary":[{"id":"sc","title":"Summary child"}]},"boundaries":[{"id":"b","title":"B1","range":"(0,0)"},{"id":"b","title":"B2","range":"(0,0)"}],"summaries":[{"id":"sm","range":"(0,0)","topicId":"sc"},{"id":"sm","range":"(0,0)","topicId":"sc"}]}}]
  let document = @moon-xmind-codec.parse_document(text).unwrap()
  let report = @moon-xmind-codec.lint_document(document)
  assert_eq(report.error_count(), 2)
  assert_eq(report.warning_count(), 0)
  assert_eq(report.issues().length(), 2)
  assert_true(lint_has_code(report, "duplicate-boundary-id"))
  assert_true(lint_has_code(report, "duplicate-summary-id"))
}
