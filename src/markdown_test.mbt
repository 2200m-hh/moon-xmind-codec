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
  // Summary children now round-trip via `@role: summary` instead of being dropped.
  assert_eq(a.summary_children().length(), 1)
  assert_eq(a.summary_children()[0].id(), "sum1")
  assert_eq(a.summary_children()[0].title(), "Summary of A")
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
  let relations = document_fixture("fixtures/generated/modern-relations.xmind")
  let relations_report = @moon-xmind-codec.to_markdown(relations)
  assert_false(
    relations_report
    .losses()
    .contains("summary child topics are not represented in Markdown"),
  )
}

///|
test "markdown roundtrip keeps summary children nested detached and multiline notes" {
  let summary_child = @moon-xmind-codec.new_topic(
    "概要子主题",
    id="sum-child",
  ).with_notes("第一行\n第二行 \\ 反斜杠\t制表符")
  let nested_detached = @moon-xmind-codec.new_topic(
    "嵌套游离",
    id="free-nested",
  )
  let root_detached = @moon-xmind-codec.new_topic(
    "顶层游离",
    id="free-root",
  )
  let a = @moon-xmind-codec.new_topic("A", id="a")
    .add_summary_child(summary_child)
    .add_summary("(0,0)", "sum-child", id="sum-1")
    .add_detached(nested_detached)
  let root = @moon-xmind-codec.new_topic("Root", id="root")
    .add_child(a)
    .add_detached(root_detached)
  let doc = @moon-xmind-codec.new_document([
    @moon-xmind-codec.new_sheet("Sheet", root, id="sheet-1"),
  ])
  let report = @moon-xmind-codec.to_markdown(doc)
  assert_eq(report.losses().length(), 0)
  let md = report.markdown()
  assert_true(md.contains("@role: summary"))
  assert_true(md.contains("@role: detached"))
  let imported = match @moon-xmind-codec.from_markdown(md) {
    Ok(value) => value
    Err(message) => {
      fail("markdown import failed: \{message}")
      return
    }
  }
  assert_eq(@moon-xmind-codec.diff_documents(doc, imported).count(), 0)
  let sheet = imported.sheets()[0]
  assert_eq(sheet.root().detached().length(), 1)
  assert_eq(sheet.root().detached()[0].id(), "free-root")
  let imported_a = sheet.root().children()[0]
  assert_eq(imported_a.detached().length(), 1)
  assert_eq(imported_a.detached()[0].id(), "free-nested")
  assert_eq(imported_a.summary_children().length(), 1)
  assert_eq(imported_a.summary_children()[0].id(), "sum-child")
  assert_eq(
    imported_a.summary_children()[0].notes(),
    Some("第一行\n第二行 \\ 反斜杠\t制表符"),
  )
  assert_eq(@moon-xmind-codec.to_markdown(imported).markdown(), md)
}

///|
test "markdown rejects unknown @role values" {
  match
    @moon-xmind-codec.from_markdown(
      "# Sheet\n- Root\n  @id: r\n  - Child\n    @id: c\n    @role: bogus\n",
    ) {
    Ok(_) => fail("expected invalid @role to be rejected")
    Err(message) => assert_true(message.contains("invalid @role"))
  }
}

///|
test "markdown report calls out rich text notes loss precisely" {
  let text =
    #|[{"id":"s","title":"S","rootTopic":{"id":"r","title":"R","notes":{"plain":{"content":"hello"},"realHTML":{"content":"<b>hello</b>"}}}}]
  let document = @moon-xmind-codec.parse_document(text).unwrap()
  let report = @moon-xmind-codec.to_markdown(document)
  assert_true(report.markdown().contains("@note: hello"))
  assert_eq(report.losses().length(), 1)
  assert_eq(
    report.losses()[0],
    "rich text notes (realHTML/html/ops) are not represented; only plain text is exported",
  )
}

///|
test "markdown roundtrip escapes metadata delimiters backslashes and newlines" {
  let summary_child = @moon-xmind-codec.new_topic(
    "Summary child",
    id="sum|child",
  ).with_notes("line1\nline2 \\ raw")
  let child = @moon-xmind-codec.new_topic("A |, \\ title", id="a|1")
    .with_labels(["alpha, beta", "pipe|label", "slash\\label", "line\nbreak"])
    .with_markers(["m, one", "m|two", "m\\three"])
    .with_href("https://example.com/a | b\nnext\\tail")
    .add_boundary(
      "(0,1)",
      "Boundary | title, with comma \\ and \nnewline",
      id="b|1",
    )
    .add_summary("(0,0)", "sum|child", id="s|1")
    .add_summary_child(summary_child)
  let root = @moon-xmind-codec.new_topic("Root", id="root").add_child(child)
  let sheet = @moon-xmind-codec.new_sheet(
    "Sheet |, \\ title",
    root,
    id="sheet-1",
  ).add_relationship(
    "a|1",
    "root",
    "Rel | title, comma \\ slash\nline",
    id="r|1",
  )
  let doc = @moon-xmind-codec.new_document([sheet])
  let report = @moon-xmind-codec.to_markdown(doc)
  assert_eq(report.losses().length(), 0)
  let md = report.markdown()
  assert_true(
    md.contains(
      "@boundary: b\\|1 | Boundary \\| title, with comma \\\\ and \\nnewline | (0,1)",
    ),
  )
  assert_true(md.contains("@href: https://example.com/a \\| b\\nnext\\\\tail"))
  assert_true(
    md.contains(
      "@labels: alpha\\, beta, pipe|label, slash\\\\label, line\\nbreak",
    ),
  )
  assert_true(md.contains("@markers: m\\, one, m|two, m\\\\three"))
  let imported = match @moon-xmind-codec.from_markdown(md) {
    Ok(value) => value
    Err(message) => {
      fail("markdown import failed: \{message}")
      return
    }
  }
  assert_eq(@moon-xmind-codec.diff_documents(doc, imported).count(), 0)
  let imported_sheet = imported.sheets()[0]
  assert_eq(imported_sheet.title(), "Sheet |, \\ title")
  let rel = imported_sheet.relationships()[0]
  assert_eq(rel.title(), "Rel | title, comma \\ slash\nline")
  assert_eq(rel.id(), "r|1")
  let imported_child = imported_sheet.root().children()[0]
  assert_eq(imported_child.title(), "A |, \\ title")
  assert_eq(
    imported_child.href(),
    Some("https://example.com/a | b\nnext\\tail"),
  )
  assert_eq(imported_child.labels().length(), 4)
  assert_eq(imported_child.labels()[0], "alpha, beta")
  assert_eq(imported_child.labels()[2], "slash\\label")
  assert_eq(imported_child.labels()[3], "line\nbreak")
  assert_eq(imported_child.markers()[0], "m, one")
  assert_eq(imported_child.markers()[2], "m\\three")
  let boundary = imported_child.boundaries()[0]
  assert_eq(boundary.id(), "b|1")
  assert_eq(boundary.title(), "Boundary | title, with comma \\ and \nnewline")
  let summary = imported_child.summaries()[0]
  assert_eq(summary.id(), "s|1")
  assert_eq(summary.topic_id(), "sum|child")
  assert_eq(@moon-xmind-codec.to_markdown(imported).markdown(), md)
}

///|
test "markdown multi-line and backslash titles round-trip losslessly" {
  let child = @moon-xmind-codec.new_topic(
    "第一行\n第二行 \\n 是字面量，反斜杠 \\ 和 | 竖线",
    id="c1",
  )
  let detached = @moon-xmind-codec.new_topic(
    "浮动\r\n主题\n第二行 # 井号",
    id="d1",
  )
  let root = @moon-xmind-codec.new_topic(
      "根主题\n第一行结尾 \\",
      id="root",
    )
    .add_child(child)
    .add_detached(detached)
  let doc = @moon-xmind-codec.new_document([
    @moon-xmind-codec.new_sheet(
      "画布\n标题 \\ 路径 | C:\\work",
      root,
      id="sheet-1",
    ),
  ])
  let report = @moon-xmind-codec.to_markdown(doc)
  assert_eq(report.losses().length(), 0)
  let md = report.markdown()
  // Exactly 3 outline bullet lines (root, child, root-detached): embedded newlines never spill.
  let bullet_lines = md
    .split("\n")
    .filter(fn(line) { line.trim_start(chars=" ").has_prefix("- ") })
    .count()
  assert_eq(bullet_lines, 3)
  let imported = @moon-xmind-codec.from_markdown(md).unwrap()
  assert_eq(imported.sheets()[0].title(), "画布\n标题 \\ 路径 | C:\\work")
  assert_eq(
    imported.sheets()[0].root().title(),
    "根主题\n第一行结尾 \\",
  )
  assert_eq(imported.sheets()[0].root().children()[0].title(), child.title())
  assert_eq(imported.sheets()[0].root().detached()[0].title(), detached.title())
  assert_eq(@moon-xmind-codec.diff_documents(doc, imported).count(), 0)
  assert_eq(@moon-xmind-codec.to_markdown(imported).markdown(), md)
  let bytes = @moon-xmind-codec.markdown_to_xmind_bytes(md).unwrap()
  let reloaded = @moon-xmind-codec.load_document(bytes).unwrap()
  assert_eq(reloaded.sheets()[0].root().children()[0].title(), child.title())
}

///|
test "markdown plain titles remain byte-identical without escapes" {
  let doc = @moon-xmind-codec.new_document([
    @moon-xmind-codec.new_sheet(
      "Roadmap 2027",
      @moon-xmind-codec.new_topic("Step 1 | design (v2)", id="p1"),
      id="s1",
    ),
  ])
  assert_eq(
    @moon-xmind-codec.to_markdown(doc).markdown(),
    "# Roadmap 2027\n@id: s1\n- Step 1 | design (v2)\n  @id: p1\n",
  )
}
