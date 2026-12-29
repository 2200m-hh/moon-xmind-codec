///|
fn fix_parse(
  text : String,
) -> (@moon-xmind-codec.Document, @moon-xmind-codec.FixReport) raise {
  let document = match @moon-xmind-codec.parse_document(text) {
    Ok(document) => document
    Err(message) => fail("test document should parse: " + message)
  }
  @moon-xmind-codec.fix_document(document)
}

///|
fn fix_has_action(report : @moon-xmind-codec.FixReport, code : String) -> Bool {
  for action in report.actions() {
    if action.code() == code {
      return true
    }
  }
  false
}

///|
test "fix: repairs fixture lint issues and is byte-idempotent" {
  let path = "fixtures/generated/modern-lint-issues.xmind"
  let bytes = @fs.read_file_to_bytes(path)
  let (fixed_bytes, report) = match @moon-xmind-codec.fix_xmind_bytes(bytes) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  assert_eq(report.before_errors(), 3)
  assert_eq(report.before_warnings(), 2)
  assert_eq(report.after_errors(), 0)
  assert_eq(report.after_warnings(), 1)
  assert_eq(report.applied_count(), 4)
  assert_true(report.is_clean())
  assert_true(fix_has_action(report, "duplicate-label"))
  assert_true(fix_has_action(report, "invalid-boundary-range"))
  assert_true(fix_has_action(report, "duplicate-topic-id"))
  assert_true(fix_has_action(report, "dangling-relationship"))
  assert_true(
    report
    .to_string()
    .has_prefix("fix: PASS applied=4 errors=3->0 warnings=2->1"),
  )
  let after = match @moon-xmind-codec.lint_bytes(fixed_bytes) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  assert_eq(after.error_count(), 0)
  assert_eq(after.warning_count(), 1)
  let text = match @moon-xmind-codec.load_document(fixed_bytes) {
    Ok(document) => @moon-xmind-codec.to_xmind_json(document)
    Err(message) => fail(message)
  }
  assert_true(text.contains("\"plan~2\""))
  assert_true(!text.contains("b-range"))
  assert_true(!text.contains("rel-bad"))
  assert_true(text.contains("\"labels\":[\"demo\"]"))
  // Fixing an already-clean package is a no-op with byte-identical output.
  let (again_bytes, again_report) = match
    @moon-xmind-codec.fix_xmind_bytes(fixed_bytes) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  assert_eq(again_report.applied_count(), 0)
  assert_false(again_report.changed())
  assert_eq(fixed_bytes, again_bytes)
}

///|
test "fix: duplicate ids, invalid summaries, dangling relationships and raw fields" {
  let text =
    #|[{"id":"s1","title":"One","theme":"vendor-theme","rootTopic":{"id":"root","title":"Root","structureClass":"org.xmind.ui.logic.right","children":{"attached":[{"id":"a","title":"A"},{"id":"a","title":"Dup"}],"summary":[{"id":"sum-topic","title":"Summary topic"}]},"summaries":[{"id":"sm-ok","range":"(0,0)","topicId":"sum-topic"},{"id":"sm-range","range":"(0,9)","topicId":"sum-topic"},{"id":"sm-ghost","range":"(0,1)","topicId":"ghost"}]},"relationships":[{"id":"r1","end1Id":"a","end2Id":"root","title":"ok"},{"id":"r1","end1Id":"a","end2Id":"root","title":"dup"},{"id":"r2","end1Id":"a","end2Id":"","title":"empty"}]},{"id":"s1","title":"Two","rootTopic":{"id":"root","title":"Root2"}}]
  let (fixed, report) = fix_parse(text)
  assert_eq(report.before_errors(), 6)
  assert_eq(report.after_errors(), 0)
  assert_true(report.is_clean())
  assert_true(fix_has_action(report, "duplicate-sheet-id"))
  assert_true(fix_has_action(report, "duplicate-topic-id"))
  assert_true(fix_has_action(report, "duplicate-relationship-id"))
  assert_true(fix_has_action(report, "invalid-summary-range"))
  assert_true(fix_has_action(report, "dangling-summary-topic"))
  assert_true(fix_has_action(report, "dangling-relationship"))
  assert_eq(fixed.sheets().length(), 2)
  assert_eq(fixed.sheets()[0].id(), "s1")
  assert_eq(fixed.sheets()[1].id(), "s1~2")
  let root = fixed.sheets()[0].root()
  assert_eq(root.children()[1].id(), "a~2")
  assert_eq(root.summaries().length(), 1)
  assert_eq(root.summaries()[0].id(), "sm-ok")
  assert_eq(root.summary_children().length(), 1)
  assert_eq(fixed.sheets()[0].relationships().length(), 2)
  assert_eq(fixed.sheets()[0].relationships()[0].id(), "r1")
  assert_eq(fixed.sheets()[0].relationships()[1].id(), "r1~2")
  let json_text = @moon-xmind-codec.to_xmind_json(fixed)
  assert_true(json_text.contains("\"theme\":\"vendor-theme\""))
  assert_true(
    json_text.contains("\"structureClass\":\"org.xmind.ui.logic.right\""),
  )
  assert_true(json_text.contains("\"sm-ok\""))
  assert_true(!json_text.contains("sm-range"))
  assert_true(!json_text.contains("sm-ghost"))
  assert_true(!json_text.contains("\"r2\""))
}

///|
test "fix: clean fixture is unchanged logically and preserves resources" {
  let bytes = @fs.read_file_to_bytes("fixtures/modern/real-app-fixture.xmind")
  let (fixed_bytes, report) = match @moon-xmind-codec.fix_xmind_bytes(bytes) {
    Ok(value) => value
    Err(message) => fail(message)
  }
  assert_eq(report.applied_count(), 0)
  assert_false(report.changed())
  assert_true(report.is_clean())
  // Re-read succeeds and thumbnail resource survives the repack.
  let fixed_doc = match @moon-xmind-codec.load_document(fixed_bytes) {
    Ok(document) => document
    Err(message) => fail(message)
  }
  let original_doc = match @moon-xmind-codec.load_document(bytes) {
    Ok(document) => document
    Err(message) => fail(message)
  }
  assert_eq(
    @moon-xmind-codec.to_xmind_json(fixed_doc),
    @moon-xmind-codec.to_xmind_json(original_doc),
  )
  // A package with no errors and no actions still round-trips through ZIP.
  let info = @moon-xmind-codec.load_bytes(fixed_bytes) catch {
    error => fail("fixed package should load: " + error.to_string())
  }
  assert_eq(info.member_count(), 4)
}

///|
test "fix: report json exposes summary counts and actions" {
  let (_, report) = fix_parse(
    (
      #|[{"id":"s","title":"S","rootTopic":{"id":"r","title":"R","children":{"attached":[{"id":"x","title":"X"}]},"boundaries":[{"id":"b","title":"B","range":"(0,4)"}]}}]
    ),
  )
  let json_text = report.to_json().stringify()
  assert_true(json_text.contains("\"ok\":true"))
  assert_true(json_text.contains("\"applied\":1"))
  assert_true(json_text.contains("\"beforeErrors\":1"))
  assert_true(json_text.contains("\"afterErrors\":0"))
  assert_true(json_text.contains("\"invalid-boundary-range\""))
}

///|
test "fix: ids avoid existing suffix ids and repair duplicate boundary/summary ids" {
  let text =
    #|[{"id":"s1","title":"One","rootTopic":{"id":"root","title":"Root","notes":{"ops":{"ops":[{"insert":"hi"}]}},"children":{"attached":[{"id":"p","title":"P1"},{"id":"p","title":"P2"},{"id":"p~2","title":"P3"}],"summary":[{"id":"sc","title":"SC"}]},"boundaries":[{"id":"b","title":"B1","range":"(0,2)"},{"id":"b","title":"B2","range":"(0,2)"},{"id":"b~2","title":"B3","range":"(0,2)"}],"summaries":[{"id":"sm","range":"(0,0)","topicId":"sc"},{"id":"sm","range":"(0,0)","topicId":"sc"},{"id":"sm~2","range":"(0,0)","topicId":"sc"}]},"relationships":[{"id":"r","end1Id":"p","end2Id":"root","title":"1"},{"id":"r","end1Id":"p","end2Id":"root","title":"2"},{"id":"r~2","end1Id":"p","end2Id":"root","title":"3"}]},{"id":"s1","title":"Two","rootTopic":{"id":"root2","title":"R2"}},{"id":"s1~2","title":"Three","rootTopic":{"id":"root3","title":"R3"}}]
  let (fixed, report) = fix_parse(text)
  assert_eq(report.before_errors(), 5)
  assert_eq(report.after_errors(), 0)
  assert_eq(report.applied_count(), 5)
  for
    code in [
      "duplicate-sheet-id", "duplicate-topic-id", "duplicate-relationship-id", "duplicate-boundary-id",
      "duplicate-summary-id",
    ] {
    assert_true(fix_has_action(report, code))
  }
  assert_eq(fixed.sheets()[0].id(), "s1")
  assert_eq(fixed.sheets()[1].id(), "s1~3")
  assert_eq(fixed.sheets()[2].id(), "s1~2")
  let root = fixed.sheets()[0].root()
  assert_eq(root.children()[0].id(), "p")
  assert_eq(root.children()[1].id(), "p~3")
  assert_eq(root.children()[2].id(), "p~2")
  assert_eq(root.boundaries()[0].id(), "b")
  assert_eq(root.boundaries()[1].id(), "b~3")
  assert_eq(root.boundaries()[2].id(), "b~2")
  assert_eq(root.summaries()[0].id(), "sm")
  assert_eq(root.summaries()[1].id(), "sm~3")
  assert_eq(root.summaries()[2].id(), "sm~2")
  let rels = fixed.sheets()[0].relationships()
  assert_eq(rels[0].id(), "r")
  assert_eq(rels[1].id(), "r~3")
  assert_eq(rels[2].id(), "r~2")
  let json_text = @moon-xmind-codec.to_xmind_json(fixed)
  assert_true(json_text.contains("\"ops\":{\"ops\":[{\"insert\":\"hi\"}]}"))
}
