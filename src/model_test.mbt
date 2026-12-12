///|
fn document_fixture(path : String) -> @moon-xmind-codec.Document raise {
  let bytes = @fs.read_file_to_bytes(path)
  match @moon-xmind-codec.load_document(bytes) {
    Ok(document) => document
    Err(message) => fail("failed to parse \{path}: \{message}")
  }
}

///|
test "parse real app topic tree" {
  let document = document_fixture("fixtures/modern/real-app-fixture.xmind")
  assert_eq(document.sheets().length(), 1)
  assert_eq(document.topic_count(), 6)
  assert_eq(document.max_depth(), 2)
  let sheet = document.sheets()[0]
  assert_eq(sheet.title(), "画布 1")
  assert_eq(sheet.root().title(), "Real App Fixture")
  assert_eq(sheet.root().children().length(), 5)
}

///|
test "parse notes labels markers and href" {
  let document = document_fixture("fixtures/modern/metadata.xmind")
  assert_eq(document.topic_count(), 3)
  let payment = document.sheets()[0].root().children()[0].children()[0]
  assert_eq(payment.title(), "Payment")
  assert_eq(
    payment.notes(),
    Some("Supports card payments and refund workflows."),
  )
  assert_eq(payment.labels().length(), 2)
  assert_eq(payment.labels()[0], "MVP")
  assert_eq(payment.markers().length(), 2)
  assert_eq(payment.markers()[0], "priority-1")
  assert_eq(payment.href(), Some("https://example.com/payments"))
}

///|
test "parse multiple sheets" {
  let document = document_fixture("fixtures/modern/multiple-sheets.xmind")
  assert_eq(document.sheets().length(), 2)
  assert_eq(document.topic_count(), 4)
  assert_eq(document.sheets()[1].title(), "Backlog")
}

///|
test "unknown fields survive serialization" {
  let bytes = @fs.read_file_to_bytes("fixtures/modern/real-app-fixture.xmind")
  let info = @moon-xmind-codec.load_bytes(bytes)
  let document = document_fixture("fixtures/modern/real-app-fixture.xmind")
  let original = @moon-xmind-codec.canonical_digest(info.content()).unwrap()
  let serialized = @moon-xmind-codec.canonical_digest(document.to_json_string()).unwrap()
  assert_eq(original, serialized)
}

///|
fn load_error(bytes : Bytes) -> String {
  try {
    let _ = @moon-xmind-codec.load_bytes(bytes)
    "no-error"
  } catch {
    error => error.to_string()
  }
}

///|
test "reject parent-directory member" {
  let bytes = @fs.read_file_to_bytes("fixtures/invalid/traversal.xmind")
  let message = load_error(bytes)
  assert_true(message.contains("parent-directory segment"))
}

///|
test "reject duplicate member names declared in central directory" {
  let bytes = @fs.read_file_to_bytes("fixtures/invalid/duplicate-content.xmind")
  let message = load_error(bytes)
  assert_true(message.contains("duplicate member names are not allowed"))
  assert_true(message.contains("content.json"))
}

///|
test "parse legacy content.xml" {
  let document = document_fixture("fixtures/legacy/demo.xmind")
  assert_eq(document.format().name(), "content.xml")
  assert_eq(document.sheets().length(), 2)
  assert_eq(document.topic_count(), 15)
  assert_eq(document.max_depth(), 4)
  assert_eq(document.relationship_count(), 1)
  assert_eq(document.sheets()[0].title(), "first sheet")
  assert_eq(document.sheets()[0].root().title(), "root node")
  assert_eq(document.sheets()[0].root().detached().length(), 1)
}

///|
test "parse legacy labels notes markers href" {
  let document = document_fixture("fixtures/legacy/demo.xmind")
  let sheet = document.sheets()[1]
  let redirection = sheet.root().children()[0]
  assert_eq(redirection.title(), "redirection to the first sheet")
  let labelled = redirection.children()[0]
  assert_eq(labelled.title(), "sub topic")
  assert_eq(labelled.labels().length(), 1)
  assert_eq(labelled.labels()[0], "a label")
  let notes_topic = sheet.root().children()[2]
  assert_eq(notes_topic.notes(), Some("notes for this topic"))
  let url_topic = sheet.root().children()[1]
  assert_eq(url_topic.href(), Some("https://xmind.net"))
  assert_eq(sheet.relationships()[0].title(), "relationship test")
}

///|
test "parse modern relationships boundaries and summaries" {
  let document = document_fixture("fixtures/generated/modern-relations.xmind")
  let sheet = document.sheets()[0]
  assert_eq(sheet.relationships().length(), 1)
  assert_eq(sheet.relationships()[0].end1_id(), "a")
  assert_eq(sheet.relationships()[0].end2_id(), "b")
  let a = sheet.root().children()[0]
  assert_eq(a.boundaries().length(), 1)
  assert_eq(a.boundaries()[0].title(), "Group A")
  assert_eq(a.summaries().length(), 1)
  assert_eq(a.summaries()[0].topic_id(), "sum1")
  assert_eq(a.summary_children().length(), 1)
  assert_eq(a.summary_children()[0].title(), "Summary of A")
}
