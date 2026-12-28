///|
test "diff identical document" {
  let document = document_fixture("fixtures/modern/minimal.xmind")
  let report = @moon-xmind-codec.diff_documents(document, document)
  assert_eq(report.count(), 0)
  assert_eq(report.to_string(), "diff: identical")
}

///|
test "diff reports title change" {
  let left = document_fixture("fixtures/modern/minimal.xmind")
  let right = document_fixture("fixtures/generated/minimal-changed.xmind")
  let report = @moon-xmind-codec.diff_documents(left, right)
  assert_eq(report.count(), 1)
  assert_true(report.to_string().contains("title: Roadmap -> Roadmap Changed"))
}

///|
test "diff reports added removed notes and relationship" {
  let left = document_fixture("fixtures/modern/minimal.xmind")
  let right = document_fixture("fixtures/generated/minimal-diff.xmind")
  let report = @moon-xmind-codec.diff_documents(left, right)
  let text = report.to_string()
  assert_eq(report.count(), 5)
  assert_true(text.contains("- topic Roadmap / Roadmap / Q2 / Payment"))
  assert_true(text.contains("+ topic Roadmap / Roadmap / Q2 / Refund"))
  assert_true(text.contains("+ topic Roadmap / Roadmap / Q3"))
  assert_true(text.contains("notes: (none) -> [Q2 notes for the diff demo.]"))
  assert_true(text.contains("+ relationship rel-q2-q3"))
}

///|
test "diff legacy document against itself" {
  let document = document_fixture("fixtures/legacy/demo.xmind")
  let report = @moon-xmind-codec.diff_documents(document, document)
  assert_eq(report.count(), 0)
}

///|
/// Repeated topic ids are aligned by document order, so two topics sharing
/// one id do not collapse into a single match.
test "diff aligns duplicate ids by occurrence" {
  let left = document_fixture("fixtures/generated/duplicate-id-left.xmind")
  let same = @moon-xmind-codec.diff_documents(left, left)
  assert_eq(same.count(), 0)
  let right = document_fixture("fixtures/generated/duplicate-id-right.xmind")
  let report = @moon-xmind-codec.diff_documents(left, right)
  assert_eq(report.count(), 1)
  assert_true(report.to_string().contains("~ topic S / R / B title: B -> C"))
}

///|
test "diff aligns duplicate sheet ids by occurrence" {
  let left = document_fixture("fixtures/generated/duplicate-sheet-left.xmind")
  let right = document_fixture("fixtures/generated/duplicate-sheet-right.xmind")
  let report = @moon-xmind-codec.diff_documents(left, right)
  assert_eq(report.count(), 1)
  assert_true(
    report.to_string().contains("~ topic Second / R2 title: R2 -> R2 changed"),
  )
}

///|
test "diff aligns duplicate relationship ids by occurrence" {
  let left = document_fixture("fixtures/generated/duplicate-rel-left.xmind")
  let right = document_fixture("fixtures/generated/duplicate-rel-right.xmind")
  let report = @moon-xmind-codec.diff_documents(left, right)
  assert_eq(report.count(), 1)
  assert_true(
    report
    .to_string()
    .contains("~ relationship rel title: second -> second changed"),
  )
}

///|
fn diff_doc_from_json(text : String) -> @moon-xmind-codec.Document {
  @moon-xmind-codec.parse_document(text).unwrap()
}

///|
test "diff detects topic, sheet and relationship order changes" {
  let child_a = diff_doc_from_json(
    (
      #|[{"id":"s","title":"S","rootTopic":{"id":"r","title":"R","children":{"attached":[{"id":"a","title":"A"},{"id":"b","title":"B"}]}}}]
    ),
  )
  let child_b = diff_doc_from_json(
    (
      #|[{"id":"s","title":"S","rootTopic":{"id":"r","title":"R","children":{"attached":[{"id":"b","title":"B"},{"id":"a","title":"A"}]}}}]
    ),
  )
  let child_report = @moon-xmind-codec.diff_documents(child_a, child_b)
  assert_eq(child_report.count(), 1)
  assert_true(
    child_report.to_string().contains("child order: [A, B] -> [B, A]"),
  )

  let sheets_a = diff_doc_from_json(
    (
      #|[{"id":"s1","title":"One","rootTopic":{"id":"r1","title":"R1"}},{"id":"s2","title":"Two","rootTopic":{"id":"r2","title":"R2"}}]
    ),
  )
  let sheets_b = diff_doc_from_json(
    (
      #|[{"id":"s2","title":"Two","rootTopic":{"id":"r2","title":"R2"}},{"id":"s1","title":"One","rootTopic":{"id":"r1","title":"R1"}}]
    ),
  )
  let sheet_report = @moon-xmind-codec.diff_documents(sheets_a, sheets_b)
  assert_eq(sheet_report.count(), 1)
  assert_true(
    sheet_report.to_string().contains("sheet order: [One, Two] -> [Two, One]"),
  )

  let rels_a = diff_doc_from_json(
    (
      #|[{"id":"s","title":"S","rootTopic":{"id":"r","title":"R","children":{"attached":[{"id":"a","title":"A"},{"id":"b","title":"B"}]}},"relationships":[{"id":"r1","end1Id":"a","end2Id":"b","title":"one"},{"id":"r2","end1Id":"b","end2Id":"a","title":"two"}]}]
    ),
  )
  let rels_b = diff_doc_from_json(
    (
      #|[{"id":"s","title":"S","rootTopic":{"id":"r","title":"R","children":{"attached":[{"id":"a","title":"A"},{"id":"b","title":"B"}]}},"relationships":[{"id":"r2","end1Id":"b","end2Id":"a","title":"two"},{"id":"r1","end1Id":"a","end2Id":"b","title":"one"}]}]
    ),
  )
  let rel_report = @moon-xmind-codec.diff_documents(rels_a, rels_b)
  assert_eq(rel_report.count(), 1)
  assert_true(
    rel_report.to_string().contains("relationship order: [r1, r2] -> [r2, r1]"),
  )
}

///|
test "diff reports boundary title and summary target changes" {
  let left = diff_doc_from_json(
    (
      #|[{"id":"s","title":"S","rootTopic":{"id":"r","title":"R","children":{"attached":[{"id":"a","title":"A"},{"id":"b","title":"B"}],"summary":[{"id":"sum1","title":"S1"},{"id":"sum2","title":"S2"}]},"boundaries":[{"id":"b1","title":"Group","range":"(0,1)"}],"summaries":[{"id":"sm1","range":"(0,0)","topicId":"sum1"}]}}]
    ),
  )
  let right = diff_doc_from_json(
    (
      #|[{"id":"s","title":"S","rootTopic":{"id":"r","title":"R","children":{"attached":[{"id":"a","title":"A"},{"id":"b","title":"B"}],"summary":[{"id":"sum1","title":"S1"},{"id":"sum2","title":"S2"}]},"boundaries":[{"id":"b1","title":"Group 2","range":"(0,1)"}],"summaries":[{"id":"sm1","range":"(0,0)","topicId":"sum2"}]}}]
    ),
  )
  let report = @moon-xmind-codec.diff_documents(left, right)
  let text = report.to_string()
  assert_eq(report.count(), 2)
  assert_true(text.contains("boundary b1 title: Group -> Group 2"))
  assert_true(text.contains("summary sm1 topicId: sum1 -> sum2"))
}

///|
test "diff detects unknown raw fields, rich notes and marker attributes" {
  let left = diff_doc_from_json(
    (
      #|[{"id":"s","title":"S","theme":{"name":"A"},"rootTopic":{"id":"r","title":"R","style":{"id":"st1"},"notes":{"plain":{"content":"hello"},"realHTML":{"content":"<b>hi</b>"}},"markers":[{"markerId":"priority-1","color":"red"}]}}]
    ),
  )
  let right = diff_doc_from_json(
    (
      #|[{"id":"s","title":"S","theme":{"name":"B"},"rootTopic":{"id":"r","title":"R","style":{"id":"st2"},"notes":{"plain":{"content":"hello"},"realHTML":{"content":"<i>hi</i>"}},"markers":[{"markerId":"priority-1","color":"blue"}]}}]
    ),
  )
  let report = @moon-xmind-codec.diff_documents(left, right)
  let text = report.to_string()
  assert_eq(report.count(), 4)
  assert_true(text.contains("raw.theme.name: \"A\" -> \"B\""))
  assert_true(text.contains("raw.style.id: \"st1\" -> \"st2\""))
  assert_true(text.contains("notes.realHTML.content"))
  assert_true(text.contains("markerAttrs"))
  assert_eq(report.entries().length(), 4)
  let mut found_notes = false
  for entry in report.entries() {
    if entry.field() == "notes.realHTML.content" {
      found_notes = true
      assert_eq(entry.entity(), "topic")
      assert_eq(entry.kind(), "change")
      assert_eq(entry.topic_id(), "r")
      assert_eq(entry.before(), "\"<b>hi</b>\"")
      assert_eq(entry.after(), "\"<i>hi</i>\"")
    }
  }
  assert_true(found_notes)
  let json = report.to_json_string()
  assert_true(json.contains("\"identical\":false"))
  assert_true(json.contains("\"field\":\"notes.realHTML.content\""))
  let same = @moon-xmind-codec.diff_documents(left, left)
  assert_true(same.to_json_string().contains("\"identical\":true"))
  assert_true(same.to_json_string().contains("\"changes\":[]"))
}
