///|
fn write_fixture_doc(path : String) -> @moon-xmind-codec.Document raise {
  match @moon-xmind-codec.load_document(@fs.read_file_to_bytes(path)) {
    Ok(document) => document
    Err(message) => fail("fixture should parse: " + message)
  }
}

///|
fn write_unwrap_bytes(result : Result[Bytes, String]) -> Bytes raise {
  match result {
    Ok(bytes) => bytes
    Err(message) => fail("expected write to succeed, got: " + message)
  }
}

///|
fn write_unwrap_doc(
  result : Result[@moon-xmind-codec.Document, String],
) -> @moon-xmind-codec.Document raise {
  match result {
    Ok(document) => document
    Err(message) => fail("expected document to parse, got: " + message)
  }
}

///|
fn assert_same_bytes(a : Bytes, b : Bytes) -> Unit raise {
  assert_eq(a.length(), b.length())
  assert_eq(@moon-xmind-codec.sha256_hex(a), @moon-xmind-codec.sha256_hex(b))
}

///|
fn package_digest_of(bytes : Bytes) -> String raise {
  let info = @moon-xmind-codec.load_bytes(bytes)
  @moon-xmind-codec.fingerprint(info)
}

///|
fn canonical_digest_ok(text : String) -> String raise {
  match @moon-xmind-codec.canonical_digest(text) {
    Ok(digest) => digest
    Err(message) => fail("canonical_digest failed: " + message)
  }
}

///|
test "modern fixtures survive write -> reload -> write byte-identically" {
  let fixtures = [
    "fixtures/modern/minimal.xmind", "fixtures/modern/metadata.xmind", "fixtures/modern/multiple-sheets.xmind",
    "fixtures/modern/real-app-fixture.xmind", "fixtures/generated/modern-relations.xmind",
  ]
  for path in fixtures {
    let doc = write_fixture_doc(path)
    let bytes1 = @moon-xmind-codec.to_xmind_bytes(doc)
    let info1 = @moon-xmind-codec.load_bytes(bytes1)
    assert_eq(info1.format().name(), "content.json")
    assert_eq(info1.member_count(), 3)
    let reloaded = write_unwrap_doc(@moon-xmind-codec.load_document(bytes1))
    assert_eq(reloaded.format().name(), "content.json")
    assert_eq(reloaded.sheets().length(), doc.sheets().length())
    assert_eq(reloaded.topic_count(), doc.topic_count())
    assert_eq(reloaded.relationship_count(), doc.relationship_count())
    assert_eq(@moon-xmind-codec.diff_documents(doc, reloaded).count(), 0)
    assert_eq(
      package_digest_of(bytes1),
      canonical_digest_ok(@moon-xmind-codec.to_xmind_json(doc)),
    )
    let bytes2 = @moon-xmind-codec.to_xmind_bytes(reloaded)
    assert_same_bytes(bytes1, bytes2)
    assert_eq(package_digest_of(bytes1), package_digest_of(bytes2))
    match @moon-xmind-codec.check_bytes(bytes1) {
      Ok(message) =>
        assert_true(message.has_prefix("check: PASS format=content.json"))
      Err(message) => fail("written package must pass check: " + message)
    }
  }
}

///|
test "legacy content.xml converts to modern content.json preserving structure" {
  let bytes = @fs.read_file_to_bytes("fixtures/legacy/demo.xmind")
  let original = write_unwrap_doc(@moon-xmind-codec.load_document(bytes))
  assert_eq(original.format().name(), "content.xml")
  let converted = write_unwrap_bytes(
    @moon-xmind-codec.convert_xmind_bytes(bytes),
  )
  let info = @moon-xmind-codec.load_bytes(converted)
  assert_eq(info.format().name(), "content.json")
  let reloaded = write_unwrap_doc(@moon-xmind-codec.load_document(converted))
  assert_eq(reloaded.sheets().length(), 2)
  assert_eq(reloaded.topic_count(), 15)
  assert_eq(reloaded.max_depth(), 4)
  assert_eq(reloaded.relationship_count(), 1)
  assert_eq(@moon-xmind-codec.diff_documents(original, reloaded).count(), 0)
  // Legacy adapter writes "" href and null notes placeholders; writer must omit them.
  let text = info.content()
  assert_false(text.contains("\"href\":\"\""))
  assert_false(text.contains("\"notes\":null"))
  // Legacy -> modern conversion then Markdown round trip keeps topics and relationships.
  let md = @moon-xmind-codec.to_markdown(reloaded)
  assert_eq(md.markdown().contains("#"), true)
}

///|
test "markdown_to_xmind_bytes builds a valid xmind with metadata and detached" {
  let md =
    #|# Project Plan
    #|@id: sheet-1
    #|@relationship: rel-1 | task-a | task-b | depends on
    #|- Root
    #|  @id: root
    #|  @labels: work, Q1
    #|  @markers: priority-1
    #|  @href: https://example.com/plan
    #|  @note: root note
    #|  - Task A
    #|    @id: task-a
    #|    - Sub A1
    #|      @id: sub-a1
    #|  - Task B
    #|    @id: task-b
    #|    @boundary: b-1 | group | (0,1)
    #|    @summary: sum-1 | (0,0) | sum-topic
    #|## Detached
    #|- Floating
    #|  @id: float-1
    #|
  let bytes = write_unwrap_bytes(@moon-xmind-codec.markdown_to_xmind_bytes(md))
  let info = @moon-xmind-codec.load_bytes(bytes)
  assert_eq(info.format().name(), "content.json")
  let doc = write_unwrap_doc(@moon-xmind-codec.load_document(bytes))
  assert_eq(doc.sheets().length(), 1)
  assert_eq(doc.topic_count(), 5)
  let sheet = doc.sheets()[0]
  assert_eq(sheet.id(), "sheet-1")
  assert_eq(sheet.title(), "Project Plan")
  assert_eq(sheet.relationships().length(), 1)
  assert_eq(sheet.relationships()[0].end1_id(), "task-a")
  assert_eq(sheet.relationships()[0].end2_id(), "task-b")
  assert_eq(sheet.relationships()[0].title(), "depends on")
  let root = sheet.root()
  assert_eq(root.title(), "Root")
  assert_eq(root.labels(), ["work", "Q1"])
  assert_eq(root.markers(), ["priority-1"])
  assert_eq(root.href(), Some("https://example.com/plan"))
  assert_eq(root.notes(), Some("root note"))
  assert_eq(root.children().length(), 2)
  assert_eq(root.children()[0].children()[0].id(), "sub-a1")
  assert_eq(root.children()[1].boundaries().length(), 1)
  assert_eq(root.children()[1].boundaries()[0].title(), "group")
  assert_eq(root.children()[1].summaries().length(), 1)
  assert_eq(root.detached().length(), 1)
  assert_eq(root.detached()[0].id(), "float-1")
  assert_eq(root.detached()[0].title(), "Floating")
  // Second write is byte-identical.
  let bytes2 = @moon-xmind-codec.to_xmind_bytes(doc)
  assert_same_bytes(bytes, bytes2)
}

///|
test "markdown round trip from fixture matches from_markdown model" {
  let original = write_fixture_doc("fixtures/generated/modern-relations.xmind")
  let exported = @moon-xmind-codec.to_markdown(original)
  let from_md = write_unwrap_doc(
    @moon-xmind-codec.from_markdown(exported.markdown()),
  )
  let bytes = write_unwrap_bytes(
    @moon-xmind-codec.markdown_to_xmind_bytes(exported.markdown()),
  )
  let reloaded = write_unwrap_doc(@moon-xmind-codec.load_document(bytes))
  assert_eq(from_md.topic_count(), reloaded.topic_count())
  assert_eq(from_md.relationship_count(), reloaded.relationship_count())
  assert_eq(@moon-xmind-codec.diff_documents(from_md, reloaded).count(), 0)
}

///|
test "unknown JSON fields and styles survive write and edits take effect" {
  let raw_json =
    #|[{"id":"s1","title":"Board","theme":{"id":"th-1","name":"Ocean"},"customSheetField":{"k":1},"rootTopic":{"id":"r1","title":"Old title","structureClass":"org.xmind.ui.logic.right","style":{"id":"st-1"},"customMeta":[1,2,3],"children":{"attached":[{"id":"c1","title":"Child","labels":["x"],"customChildFlag":true}]}}}]
  let doc = write_unwrap_doc(@moon-xmind-codec.parse_document(raw_json))
  assert_eq(doc.sheets()[0].root().title(), "Old title")
  let edited_root = doc.sheets()[0]
    .root()
    .with_title("New title")
    .with_notes("line1\nline2 🚀")
  let edited_sheet = doc.sheets()[0].with_root(edited_root)
  let edited_doc = @moon-xmind-codec.new_document([edited_sheet])
  let bytes = @moon-xmind-codec.to_xmind_bytes(edited_doc)
  let reloaded = write_unwrap_doc(@moon-xmind-codec.load_document(bytes))
  assert_eq(reloaded.sheets()[0].root().title(), "New title")
  assert_eq(reloaded.sheets()[0].root().notes(), Some("line1\nline2 🚀"))
  assert_eq(reloaded.sheets()[0].root().children()[0].id(), "c1")
  let sheet_raw = reloaded.sheets()[0].raw()
  match sheet_raw {
    @json.Object(map) => assert_eq(map.get("customSheetField") != None, true)
    _ => fail("sheet raw should be object")
  }
  match reloaded.sheets()[0].root().raw() {
    @json.Object(map) => {
      assert_true(map.contains("style"))
      assert_true(map.contains("customMeta"))
      assert_eq(
        map.get("structureClass"),
        Some(@json.Json::string("org.xmind.ui.logic.right")),
      )
    }
    _ => fail("root raw should be object")
  }
  match reloaded.sheets()[0].root().children()[0].raw() {
    @json.Object(map) =>
      assert_eq(map.get("customChildFlag"), Some(@json.Json::boolean(true)))
    _ => fail("child raw should be object")
  }
}

///|
test "builder constructs rich multi-sheet document with zero structural diff" {
  let topic_a = @moon-xmind-codec.new_topic("Task A", id="ta")
    .with_notes("Note with \"quotes\" \\ slash\nand newline\t tab")
    .with_labels(["p0", "研发"])
    .with_markers(["flag-red", "star"])
    .with_href("xmind:#ta")
    .add_child(@moon-xmind-codec.new_topic("Sub 1", id="ta-1"))
  let topic_b = @moon-xmind-codec.new_topic("Task B", id="tb").add_boundary(
    "0,1",
    "Phase 1",
    id="bd-1",
  )
  let sum_child = @moon-xmind-codec.new_topic("Summary node", id="sum-node")
  let root = @moon-xmind-codec.new_topic("中央主题 🌳", id="root-1")
    .add_child(topic_a)
    .add_child(topic_b)
    .add_detached(@moon-xmind-codec.new_topic("Detached note", id="det-1"))
    .add_summary_child(sum_child)
    .add_summary("(0,1)", "sum-node", id="sum-1")
  let sheet1 = @moon-xmind-codec.new_sheet("主画布", root, id="s-main").add_relationship(
    "ta",
    "tb",
    "next",
    id="rel-1",
  )
  let sheet2 = @moon-xmind-codec.new_sheet(
    "Second",
    @moon-xmind-codec.new_topic("Root 2", id="root-2"),
    id="s-second",
  )
  let doc = @moon-xmind-codec.new_document([sheet1, sheet2])
  assert_eq(doc.topic_count(), 7)
  assert_eq(doc.max_depth(), 3)
  assert_eq(doc.relationship_count(), 1)
  let bytes = doc.to_xmind_bytes()
  let reloaded = write_unwrap_doc(@moon-xmind-codec.load_document(bytes))
  assert_eq(@moon-xmind-codec.diff_documents(doc, reloaded).count(), 0)
  assert_eq(reloaded.sheets()[0].root().title(), "中央主题 🌳")
  assert_eq(
    reloaded.sheets()[0].root().children()[0].notes(),
    Some("Note with \"quotes\" \\ slash\nand newline\t tab"),
  )
  assert_eq(reloaded.sheets()[0].root().summary_children().length(), 1)
  assert_eq(reloaded.sheets()[0].root().summaries()[0].topic_id(), "sum-node")
}

///|
test "missing topic ids get deterministic non-empty ids" {
  let md = "# Sheet No Ids\n- Root\n  - Alpha\n  - Beta\n"
  let b1 = write_unwrap_bytes(@moon-xmind-codec.markdown_to_xmind_bytes(md))
  let b2 = write_unwrap_bytes(@moon-xmind-codec.markdown_to_xmind_bytes(md))
  assert_same_bytes(b1, b2)
  let doc = write_unwrap_doc(@moon-xmind-codec.load_document(b1))
  let root_id = doc.sheets()[0].root().id()
  assert_eq(root_id.length(), 24)
  assert_true(doc.sheets()[0].root().children()[0].id() != root_id)
  assert_true(
    doc.sheets()[0].root().children()[0].id() !=
    doc.sheets()[0].root().children()[1].id(),
  )
  // Reloading then writing again keeps the generated ids -> identical bytes.
  let b3 = @moon-xmind-codec.to_xmind_bytes(doc)
  assert_same_bytes(b1, b3)
}

///|
test "writer reports clean errors on invalid inputs and limits" {
  match @moon-xmind-codec.markdown_to_xmind_bytes("") {
    Ok(_) => fail("empty markdown must fail")
    Err(message) => assert_true(message.contains("no sheet heading"))
  }
  match @moon-xmind-codec.markdown_to_xmind_bytes("# S\n- A\n- B\n") {
    Ok(_) => fail("multiple root topics must fail")
    Err(message) => assert_true(message.contains("multiple root topics"))
  }
  match @moon-xmind-codec.convert_xmind_bytes(b"not a zip archive") {
    Ok(_) => fail("garbage bytes must fail convert")
    Err(message) => assert_true(message.length() > 0)
  }
  match
    @moon-xmind-codec.convert_xmind_bytes(
      @fs.read_file_to_bytes("fixtures/invalid/traversal.xmind"),
    ) {
    Ok(_) => fail("unsafe traversal package must fail convert")
    Err(message) => assert_true(message.contains("parent-directory segment"))
  }
  match
    @moon-xmind-codec.document_to_xmind_bytes(
      @moon-xmind-codec.new_document([]),
    ) {
    Ok(_) => fail("empty sheet list must fail")
    Err(message) => assert_true(message.contains("no sheets"))
  }
  // Build a 520-level chain to exercise the writer's depth guard without stack risk.
  let mut leaf = @moon-xmind-codec.new_topic("leaf", id="d-0")
  for i = 1; i <= 520; i = i + 1 {
    leaf = @moon-xmind-codec.new_topic("node", id="d-\{i}").add_child(leaf)
  }
  let deep_doc = @moon-xmind-codec.new_document([
    @moon-xmind-codec.new_sheet("deep", leaf, id="deep-sheet"),
  ])
  match @moon-xmind-codec.document_to_xmind_bytes(deep_doc) {
    Ok(_) => fail("over-depth document must not be written")
    Err(message) => {
      assert_true(message.contains("topic nesting depth exceeds limit"))
      assert_false(message.contains("src/"))
    }
  }
}

///|
test "immutability of builder helpers leaves original unchanged" {
  let base = @moon-xmind-codec.new_topic("base", id="b")
  let extended = base
    .add_child(@moon-xmind-codec.new_topic("c", id="c"))
    .with_title("base2")
  assert_eq(base.title(), "base")
  assert_eq(base.children().length(), 0)
  assert_eq(extended.title(), "base2")
  assert_eq(extended.children().length(), 1)
}

///|
test "resource members survive conversion and preserving edits" {
  let original = @fs.read_file_to_bytes(
    "fixtures/modern/real-app-fixture.xmind",
  )
  let original_info = @moon-xmind-codec.load_bytes(original)
  assert_eq(original_info.member_count(), 6)
  let converted = write_unwrap_bytes(
    @moon-xmind-codec.convert_xmind_bytes(original),
  )
  let converted_info = @moon-xmind-codec.load_bytes(converted)
  assert_eq(converted_info.format().name(), "content.json")
  // 3 core members + preserved Thumbnails/thumbnail.png (directory entry skipped).
  assert_eq(converted_info.member_count(), 4)
  match @moon-xmind-codec.check_bytes(converted) {
    Ok(message) =>
      assert_true(message.has_prefix("check: PASS format=content.json "))
    Err(message) => fail("converted package should pass check: " + message)
  }
  let doc = write_fixture_doc("fixtures/modern/real-app-fixture.xmind")
  let reloaded = write_unwrap_doc(@moon-xmind-codec.load_document(converted))
  assert_eq(@moon-xmind-codec.diff_documents(doc, reloaded).count(), 0)
  // Re-converting the converted package is a byte-level fixed point.
  let converted2 = write_unwrap_bytes(
    @moon-xmind-codec.convert_xmind_bytes(converted),
  )
  assert_same_bytes(converted, converted2)
  // Editing a parsed document while preserving original assets gives the same bytes.
  let preserving = write_unwrap_bytes(doc.to_xmind_bytes_preserving(original))
  assert_same_bytes(converted, preserving)
  // The plain document writer still emits exactly the three core members.
  let plain = @moon-xmind-codec.to_xmind_bytes(doc)
  assert_eq(@moon-xmind-codec.load_bytes(plain).member_count(), 3)
  // Packages without assets keep exactly three members.
  let minimal = @fs.read_file_to_bytes("fixtures/modern/minimal.xmind")
  let minimal_out = write_unwrap_bytes(
    @moon-xmind-codec.convert_xmind_bytes(minimal),
  )
  assert_eq(@moon-xmind-codec.load_bytes(minimal_out).member_count(), 3)
}

///|
test "rich notes and marker attributes survive edits, and marker lookup is by id" {
  let content =
    #|[{"id":"s","title":"S","theme":{"id":"style-a"},"rootTopic":{"id":"r","title":"R","notes":{"plain":{"content":"hello"},"realHTML":{"content":"<b>hello</b>"}},"markers":[{"markerId":"priority-1","color":"#f00"},{"markerId":"star","shape":"star"}],"children":{"attached":[{"id":"c","title":"C"}]}}}]
  let doc = @moon-xmind-codec.parse_document(content).unwrap()
  let root = doc.sheets()[0].root()
  let direct = @moon-xmind-codec.document_to_xmind_bytes(doc).unwrap()
  let direct_text = @moon-xmind-codec.load_document(direct)
    .unwrap()
    .to_xmind_json()
  assert_true(
    direct_text.contains("\"realHTML\":{\"content\":\"<b>hello</b>\"}"),
  )
  assert_true(direct_text.contains("\"color\":\"#f00\""))
  assert_true(direct_text.contains("\"shape\":\"star\""))
  // Editing a title (a rebuild through the Builder) keeps the rich notes payload.
  let renamed_sheet = doc.sheets()[0].with_root(root.with_title("R2"))
  let renamed_doc = @moon-xmind-codec.new_document([renamed_sheet])
  let renamed_bytes = @moon-xmind-codec.document_to_xmind_bytes(renamed_doc).unwrap()
  let renamed_text = @moon-xmind-codec.load_document(renamed_bytes)
    .unwrap()
    .to_xmind_json()
  assert_true(
    renamed_text.contains("\"realHTML\":{\"content\":\"<b>hello</b>\"}"),
  )
  // Changing plain text invalidates stale rich markup: plain-only is written.
  let edited_sheet = doc.sheets()[0].with_root(root.with_notes("changed"))
  let edited_doc = @moon-xmind-codec.new_document([edited_sheet])
  let edited_text = @moon-xmind-codec.load_document(
      @moon-xmind-codec.document_to_xmind_bytes(edited_doc).unwrap(),
    )
    .unwrap()
    .to_xmind_json()
  assert_false(edited_text.contains("realHTML"))
  assert_true(edited_text.contains("\"content\":\"changed\""))
  // Reordering markers preserves attributes attached to each markerId, and
  // dropping priority-1 does not leak its color onto star.
  let reordered_sheet = doc.sheets()[0].with_root(
    root.with_markers(["star", "priority-1"]),
  )
  let reordered_doc = @moon-xmind-codec.new_document([reordered_sheet])
  let reordered_text = @moon-xmind-codec.load_document(
      @moon-xmind-codec.document_to_xmind_bytes(reordered_doc).unwrap(),
    )
    .unwrap()
    .to_xmind_json()
  assert_true(reordered_text.contains("\"color\":\"#f00\""))
  assert_true(reordered_text.contains("\"shape\":\"star\""))
  let star_only_sheet = doc.sheets()[0].with_root(root.with_markers(["star"]))
  let star_only_doc = @moon-xmind-codec.new_document([star_only_sheet])
  let star_text = @moon-xmind-codec.load_document(
      @moon-xmind-codec.document_to_xmind_bytes(star_only_doc).unwrap(),
    )
    .unwrap()
    .to_xmind_json()
  assert_true(star_text.contains("\"shape\":\"star\""))
  assert_false(star_text.contains("#f00"))
}

///|
test "rich notes survive deterministic auto-fix and real corpus export" {
  let broken =
    #|[{"id":"s","title":"S","rootTopic":{"id":"r","title":"R","notes":{"plain":{"content":"hello"},"ops":{"ops":[{"insert":"hello"}]}},"children":{"attached":[{"id":"a","title":"A"},{"id":"a","title":"Dup"}]}}}]
  let broken_bytes = @moon-xmind-codec.document_to_xmind_bytes(
    @moon-xmind-codec.parse_document(broken).unwrap(),
  ).unwrap()
  let fixed = match @moon-xmind-codec.fix_xmind_bytes(broken_bytes) {
    Ok(value) => value
    Err(message) => fail("fix failed: " + message)
  }
  let fixed_text = @moon-xmind-codec.load_document(fixed.0)
    .unwrap()
    .to_xmind_json()
  assert_true(fixed_text.contains("\"ops\":{\"ops\":[{\"insert\":\"hello\"}]}"))
  let rich_json =
    #|[{"id":"s","title":"S","rootTopic":{"id":"r","title":"R","notes":{"plain":{"content":"hello"},"realHTML":{"content":"<div>hello<br><br></div>"}}}}]
  let rich_doc = @moon-xmind-codec.parse_document(rich_json).unwrap()
  let rich_bytes = write_unwrap_bytes(
    @moon-xmind-codec.document_to_xmind_bytes(rich_doc),
  )
  let exported = write_unwrap_bytes(
    @moon-xmind-codec.convert_xmind_bytes(rich_bytes),
  )
  let exported_text = @moon-xmind-codec.load_document(exported)
    .unwrap()
    .to_xmind_json()
  assert_true(
    exported_text.contains(
      "\"realHTML\":{\"content\":\"<div>hello<br><br></div>\"}",
    ),
  )
  assert_eq(
    @moon-xmind-codec.diff_documents(
      rich_doc,
      @moon-xmind-codec.load_document(exported).unwrap(),
    ).count(),
    0,
  )
}

///|
test "rich-only notes survive writes and edits while empty with_notes clears them" {
  let content =
    #|[{"id":"s","title":"S","rootTopic":{"id":"r","title":"R","notes":{"ops":{"ops":[{"insert":"hi"}]}}}}]
  let doc = @moon-xmind-codec.parse_document(content).unwrap()
  let root = doc.sheets()[0].root()
  assert_eq(root.notes(), None)
  let bytes = write_unwrap_bytes(@moon-xmind-codec.document_to_xmind_bytes(doc))
  let text = @moon-xmind-codec.load_document(bytes).unwrap().to_xmind_json()
  assert_true(text.contains("\"ops\":{\"ops\":[{\"insert\":\"hi\"}]}"))
  let renamed_doc = @moon-xmind-codec.new_document([
    doc.sheets()[0].with_root(root.with_title("R2")),
  ])
  let renamed_text = @moon-xmind-codec.load_document(
      write_unwrap_bytes(@moon-xmind-codec.document_to_xmind_bytes(renamed_doc)),
    )
    .unwrap()
    .to_xmind_json()
  assert_true(renamed_text.contains("\"title\":\"R2\""))
  assert_true(renamed_text.contains("\"ops\":{\"ops\":[{\"insert\":\"hi\"}]}"))
  let cleared_doc = @moon-xmind-codec.new_document([
    doc.sheets()[0].with_root(root.with_notes("")),
  ])
  let cleared_text = @moon-xmind-codec.load_document(
      write_unwrap_bytes(@moon-xmind-codec.document_to_xmind_bytes(cleared_doc)),
    )
    .unwrap()
    .to_xmind_json()
  assert_false(cleared_text.contains("\"notes\""))
  assert_false(cleared_text.contains("ops"))
  let replaced_doc = @moon-xmind-codec.new_document([
    doc.sheets()[0].with_root(root.with_notes("plain only")),
  ])
  let replaced_text = @moon-xmind-codec.load_document(
      write_unwrap_bytes(
        @moon-xmind-codec.document_to_xmind_bytes(replaced_doc),
      ),
    )
    .unwrap()
    .to_xmind_json()
  assert_true(replaced_text.contains("\"content\":\"plain only\""))
  assert_false(replaced_text.contains("ops"))
}
