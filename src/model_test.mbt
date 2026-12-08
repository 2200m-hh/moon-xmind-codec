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
