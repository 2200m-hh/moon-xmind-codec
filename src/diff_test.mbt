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
