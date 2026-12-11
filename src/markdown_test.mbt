///|
fn roundtrip(path : String) -> @moon-xmind-codec.Document raise {
  let document = document_fixture(path)
  let report = @moon-xmind-codec.to_markdown(document)
  match @moon-xmind-codec.from_markdown(report.markdown()) {
    Ok(value) => value
    Err(message) => fail("markdown import failed: \{message}")
  }
}

///|
test "markdown roundtrip keeps real app topic tree" {
  let original = document_fixture("fixtures/modern/real-app-fixture.xmind")
  let imported = roundtrip("fixtures/modern/real-app-fixture.xmind")
  assert_eq(imported.format().name(), "markdown")
  assert_eq(imported.topic_count(), original.topic_count())
  assert_eq(imported.max_depth(), original.max_depth())
  assert_eq(imported.sheets()[0].root().title(), "Real App Fixture")
  assert_eq(imported.sheets()[0].title(), "画布 1")
  assert_eq(imported.sheets()[0].id(), original.sheets()[0].id())
  assert_eq(imported.sheets()[0].root().id(), original.sheets()[0].root().id())
}

///|
test "markdown roundtrip keeps labels notes markers href" {
  let imported = roundtrip("fixtures/modern/metadata.xmind")
  let payment = imported.sheets()[0].root().children()[0].children()[0]
  assert_eq(payment.title(), "Payment")
  assert_eq(
    payment.notes(),
    Some("Supports card payments and refund workflows."),
  )
  assert_eq(payment.labels().length(), 2)
  assert_eq(payment.markers().length(), 2)
  assert_eq(payment.href(), Some("https://example.com/payments"))
}

///|
test "markdown roundtrip keeps relationships boundaries summaries" {
  let imported = roundtrip("fixtures/generated/modern-relations.xmind")
  let sheet = imported.sheets()[0]
  assert_eq(sheet.relationships().length(), 1)
  assert_eq(sheet.relationships()[0].title(), "A to B")
  let a = sheet.root().children()[0]
  assert_eq(a.boundaries().length(), 1)
  assert_eq(a.boundaries()[0].range(), "(0,1)")
  assert_eq(a.summaries().length(), 1)
  assert_eq(a.summaries()[0].topic_id(), "sum1")
}

///|
test "markdown roundtrip keeps legacy notes and relationship" {
  let imported = roundtrip("fixtures/legacy/demo.xmind")
  assert_eq(imported.topic_count(), 15)
  assert_eq(imported.relationship_count(), 1)
  assert_eq(
    imported.sheets()[1].root().children()[2].notes(),
    Some("notes for this topic"),
  )
  assert_eq(imported.sheets()[0].root().detached().length(), 1)
}

///|
test "markdown report lists unknown field loss" {
  let document = document_fixture("fixtures/modern/real-app-fixture.xmind")
  let report = @moon-xmind-codec.to_markdown(document)
  assert_true(
    report
    .losses()
    .contains(
      "unknown JSON fields (theme, extensions, style, etc.) are not represented",
    ),
  )
}
