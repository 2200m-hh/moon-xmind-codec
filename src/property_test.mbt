// Deterministic property-based and fuzz tests. No external dependencies and no
// clock/randomness: every value derives from a fixed-seed SplitMix64 generator
// so runs are reproducible byte-for-byte on every backend.

// ---------------------------------------------------------------------------
// Deterministic PRNG and value pickers
// ---------------------------------------------------------------------------

///|
fn prop_next(rng : Array[UInt64]) -> UInt64 {
  let s = rng[0] + 0x9E3779B97F4A7C15UL
  rng[0] = s
  let mut z = s
  z = (z ^ (z >> 30)) * 0xBF58476D1CE4E5B9UL
  z = (z ^ (z >> 27)) * 0x94D049BB133111EBUL
  z ^ (z >> 31)
}

///|
fn prop_below(rng : Array[UInt64], bound : Int32) -> Int32 {
  (prop_next(rng) % bound.to_uint64()).to_int()
}

///|
fn prop_bool(rng : Array[UInt64], percent : Int32) -> Bool {
  prop_below(rng, 100) < percent
}

///|
fn prop_pick(rng : Array[UInt64], items : Array[String]) -> String {
  items[prop_below(rng, items.length())]
}

// ---------------------------------------------------------------------------
// Random model generators (builder API only, so every document is valid by
// construction: unique ids, real summary-child targets, bounded depth).
// ---------------------------------------------------------------------------

///|
fn prop_new_id(counter : Array[Int32], prefix : String) -> String {
  let n = counter[0]
  counter[0] = n + 1
  prefix + n.to_string()
}

///|
fn prop_pick_notes(rng : Array[UInt64], single_line_only : Bool) -> String {
  if single_line_only {
    // Callers that ask for the compact subset use single-line notes only.
    [
      "root note", "single line note", "备注 123", "quote \"x\" \\ slash", "tab\tinside",
    ][prop_below(rng, 5)]
  } else {
    [
      "root note", "line1\nline2 🚀", "tab\tinside and \"quotes\"", "中文备注\n第二行",
      "trailing backslash \\", "emoji 🚀🌳 end",
    ][prop_below(rng, 6)]
  }
}

///|
fn prop_pick_label_set(rng : Array[UInt64]) -> Array[String] {
  let sets : Array[Array[String]] = [
    ["p0"],
    ["p0", "研发"],
    ["q1", "urgent", "后端"],
    ["设计 review"],
  ]
  sets[prop_below(rng, sets.length())]
}

///|
fn prop_pick_marker_set(rng : Array[UInt64]) -> Array[String] {
  let sets : Array[Array[String]] = [
    ["priority-1"],
    ["star", "flag-red"],
    ["smiley"],
    ["priority-2", "star", "task-done"],
  ]
  sets[prop_below(rng, sets.length())]
}

///|
fn prop_ranges() -> Array[String] {
  ["0,1", "1,2", "(0,0)", "(0,1)", "(0,2)"]
}

///|
fn prop_topic_titles() -> Array[String] {
  [
    "alpha", "Beta-2", "项目计划", "节点 🚀", "Q&A notes", "phase (1)", "50% done",
    "设计/评审", "misc", "line1\nline2", "carriage\r\nreturn", "back\\n literal",
    "trailing \\", "pipe | stays", " leading space", "# hash prefix", "emoji\n🚀",
  ]
}

///|
fn prop_gen_topic(
  rng : Array[UInt64],
  counter : Array[Int32],
  all_ids : Array[String],
  depth : Int32,
  full_features : Bool,
) -> @moon-xmind-codec.Topic {
  let id = prop_new_id(counter, "t")
  all_ids.push(id)
  let mut topic = @moon-xmind-codec.new_topic(
    prop_pick(rng, prop_topic_titles()),
    id~,
  )
  if prop_bool(rng, 55) {
    topic = topic.with_notes(prop_pick_notes(rng, !full_features))
  }
  if prop_bool(rng, 45) {
    topic = topic.with_labels(prop_pick_label_set(rng))
  }
  if prop_bool(rng, 40) {
    topic = topic.with_markers(prop_pick_marker_set(rng))
  }
  if prop_bool(rng, 35) {
    let hrefs : Array[String] = [
      "https://example.com/a?b=1",
      "xmind:#" + id,
      "file:///tmp/x",
      "https://例子.test/路径",
    ]
    topic = topic.with_href(prop_pick(rng, hrefs))
  }
  if prop_bool(rng, 35) {
    let boundary_title : Array[String] = [
      "group", "阶段", "Phase 1", "边界 (a)",
    ]
    topic = topic.add_boundary(
      prop_pick(rng, prop_ranges()),
      prop_pick(rng, boundary_title),
      id=prop_new_id(counter, "bd-"),
    )
  }
  // Native `.xmind` write-back and Markdown (`@role:`) both model summary
  // children and nested detached topics; keep them behind the full-feature flag
  // so the generator can still produce compact documents when needed.
  if full_features && prop_bool(rng, 30) {
    let summary_child = prop_gen_topic(rng, counter, all_ids, 99, full_features)
    topic = topic
      .add_summary_child(summary_child)
      .add_summary(
        prop_pick(rng, prop_ranges()),
        summary_child.id(),
        id=prop_new_id(counter, "sum-"),
      )
  }
  if full_features && prop_bool(rng, 30) {
    let detached_topic = prop_gen_topic(
      rng, counter, all_ids, 99, full_features,
    )
    topic = topic.add_detached(detached_topic)
  }
  if depth < 3 {
    let child_count = prop_below(rng, 3)
    for i = 0; i < child_count; i = i + 1 {
      topic = topic.add_child(
        prop_gen_topic(rng, counter, all_ids, depth + 1, full_features),
      )
    }
  }
  topic
}

///|
fn prop_gen_sheet(
  rng : Array[UInt64],
  counter : Array[Int32],
  full_features : Bool,
) -> @moon-xmind-codec.Sheet {
  let all_ids : Array[String] = []
  let mut root = prop_gen_topic(rng, counter, all_ids, 0, full_features)
  if !full_features && prop_bool(rng, 35) {
    // Markdown supports root-level detached topics (under "## Detached").
    root = root.add_detached(
      prop_gen_topic(rng, counter, all_ids, 1, full_features),
    )
  }
  let sheet_titles : Array[String] = [
    "主画布", "Second Sheet", "Roadmap 2027", "Plan\n2027", "Back\\slash", "Design | roadmap",
  ]
  let mut sheet = @moon-xmind-codec.new_sheet(
    prop_pick(rng, sheet_titles),
    root,
    id=prop_new_id(counter, "s-"),
  )
  if all_ids.length() >= 2 {
    let rel_titles : Array[String] = ["depends on", "关联", "next", "blocks"]
    let rel_count = prop_below(rng, 3)
    for i = 0; i < rel_count; i = i + 1 {
      let a = prop_below(rng, all_ids.length())
      let mut b = prop_below(rng, all_ids.length())
      if b == a {
        b = (b + 1) % all_ids.length()
      }
      sheet = sheet.add_relationship(
        all_ids[a],
        all_ids[b],
        prop_pick(rng, rel_titles),
        id=prop_new_id(counter, "rel-"),
      )
    }
  }
  sheet
}

///|
fn prop_gen_document(
  seed : UInt64,
  full_features : Bool,
) -> @moon-xmind-codec.Document {
  let rng : Array[UInt64] = [seed]
  let counter : Array[Int32] = [0]
  let sheet_count = 1 + prop_below(rng, 3)
  let sheets : Array[@moon-xmind-codec.Sheet] = []
  for i = 0; i < sheet_count; i = i + 1 {
    sheets.push(prop_gen_sheet(rng, counter, full_features))
  }
  @moon-xmind-codec.new_document(sheets)
}

///|
fn prop_unwrap_bytes(result : Result[Bytes, String]) -> Bytes raise {
  match result {
    Ok(bytes) => bytes
    Err(message) => fail("expected write to succeed, got: " + message)
  }
}

///|
fn prop_unwrap_doc(
  result : Result[@moon-xmind-codec.Document, String],
) -> @moon-xmind-codec.Document raise {
  match result {
    Ok(doc) => doc
    Err(message) => fail("expected parse to succeed, got: " + message)
  }
}

// ---------------------------------------------------------------------------
// Properties
// ---------------------------------------------------------------------------

///|
test "property: random builder documents round-trip xmind write without diff" {
  let seeds : Array[UInt64] = [
    1UL, 2UL, 42UL, 18446744073709551615UL, 0xDEADBEEFCAFEBABEUL, 0x123456789ABCDEF0UL,
  ]
  for base_seed in seeds {
    for round = 0; round < 6; round = round + 1 {
      let seed = base_seed + round.to_uint64() * 0x9E3779B97F4A7C15UL
      let doc = prop_gen_document(seed, true)
      let bytes1 = prop_unwrap_bytes(
        @moon-xmind-codec.document_to_xmind_bytes(doc),
      )
      // Writing the same in-memory model twice is deterministic.
      let bytes1b = prop_unwrap_bytes(
        @moon-xmind-codec.document_to_xmind_bytes(doc),
      )
      assert_eq(
        @moon-xmind-codec.sha256_hex(bytes1),
        @moon-xmind-codec.sha256_hex(bytes1b),
      )
      let info = @moon-xmind-codec.load_bytes(bytes1)
      assert_eq(info.format().name(), "content.json")
      assert_eq(info.member_count(), 3)
      let reloaded = prop_unwrap_doc(@moon-xmind-codec.load_document(bytes1))
      assert_eq(@moon-xmind-codec.diff_documents(doc, reloaded).count(), 0)
      assert_eq(reloaded.topic_count(), doc.topic_count())
      assert_eq(reloaded.max_depth(), doc.max_depth())
      assert_eq(reloaded.relationship_count(), doc.relationship_count())
      assert_eq(reloaded.sheets().length(), doc.sheets().length())
      // Reloading then writing again yields byte-identical packages.
      let bytes2 = prop_unwrap_bytes(
        @moon-xmind-codec.document_to_xmind_bytes(reloaded),
      )
      assert_eq(
        @moon-xmind-codec.sha256_hex(bytes1),
        @moon-xmind-codec.sha256_hex(bytes2),
      )
      // The single-call JSON report agrees with the model.
      let report = @moon-xmind-codec.report_json(bytes1)
      assert_true(report.contains("\"ok\":true"))
      assert_true(report.contains("\"format\":\"content.json\""))
      assert_false(report.contains("src/zip_"))
      assert_false(report.contains("src/archive"))
    }
  }
}

///|
test "property: random full-feature documents round-trip markdown and xmind" {
  let seeds : Array[UInt64] = [
    7UL, 99UL, 20261228UL, 0x5DEECE66DUL, 0xFFFFFFFFFFFFFFFFUL, 0x0F0F0F0F0F0F0F0FUL,
  ]
  for base_seed in seeds {
    for round = 0; round < 5; round = round + 1 {
      let seed = base_seed + round.to_uint64() * 0xBF58476D1CE4E5B9UL
      let doc = prop_gen_document(seed, true)
      let exported = @moon-xmind-codec.to_markdown(doc)
      assert_eq(exported.losses().length(), 0)
      let md = exported.markdown()
      let imported = prop_unwrap_doc(@moon-xmind-codec.from_markdown(md))
      assert_eq(@moon-xmind-codec.diff_documents(doc, imported).count(), 0)
      assert_eq(@moon-xmind-codec.to_markdown(imported).markdown(), md)
      // The same outline also produces a valid native package.
      let bytes = prop_unwrap_bytes(
        @moon-xmind-codec.markdown_to_xmind_bytes(md),
      )
      let reloaded = prop_unwrap_doc(@moon-xmind-codec.load_document(bytes))
      assert_eq(@moon-xmind-codec.diff_documents(doc, reloaded).count(), 0)
      let bytes2 = prop_unwrap_bytes(
        @moon-xmind-codec.document_to_xmind_bytes(reloaded),
      )
      assert_eq(
        @moon-xmind-codec.sha256_hex(bytes),
        @moon-xmind-codec.sha256_hex(bytes2),
      )
      let report = @moon-xmind-codec.report_json(bytes)
      assert_true(report.contains("\"ok\":true"))
      assert_true(report.contains("\"losses\":[]"))
    }
  }
}

// ---------------------------------------------------------------------------
// Fuzzing: malformed archives and malformed text must never panic or leak
// compiler source locations.
// ---------------------------------------------------------------------------

///|
fn prop_check_no_leak(message : String) -> Unit raise {
  assert_true(message.length() > 0)
  assert_false(message.contains("src/"))
  assert_false(message.contains("FAILED: "))
}

///|
test "fuzz: mutated and random packages never crash or leak locations" {
  let fixtures = [
    "fixtures/modern/minimal.xmind", "fixtures/generated/minimal-deflate-9.xmind",
  ]
  for fixture in fixtures {
    let base = @fs.read_file_to_bytes(fixture)
    let rng : Array[UInt64] = [0xC0FFEEUL]
    for iteration = 0; iteration < 120; iteration = iteration + 1 {
      let mode = prop_below(rng, 4)
      let bytes = if mode == 0 {
        // Random byte flips in a valid package (may hit headers or payload).
        let arr = base.to_array()
        let flips = 1 + prop_below(rng, 8)
        for i = 0; i < flips; i = i + 1 {
          let pos = prop_below(rng, arr.length())
          let mask = (1 + prop_below(rng, 255)).to_byte()
          arr[pos] = arr[pos] ^ mask
        }
        Bytes::from_array(arr)
      } else if mode == 1 {
        // Prefix truncation at an arbitrary offset.
        let cut = prop_below(rng, base.length())
        let arr : Array[Byte] = []
        for i = 0; i < cut; i = i + 1 {
          arr.push(base[i])
        }
        Bytes::from_array(arr)
      } else if mode == 2 {
        // Valid prefix followed by random trailing garbage.
        let arr = base.to_array()
        let extra = 1 + prop_below(rng, 64)
        for i = 0; i < extra; i = i + 1 {
          arr.push(prop_below(rng, 256).to_byte())
        }
        Bytes::from_array(arr)
      } else {
        // Completely random bytes.
        let len = prop_below(rng, 256)
        let arr : Array[Byte] = []
        for i = 0; i < len; i = i + 1 {
          arr.push(prop_below(rng, 256).to_byte())
        }
        Bytes::from_array(arr)
      }
      match @moon-xmind-codec.load_document(bytes) {
        Ok(doc) => {
          // If a mutation still produced a valid package, writing it back must
          // also succeed cleanly and round-trip its logical model.
          let rewritten = prop_unwrap_bytes(
            @moon-xmind-codec.document_to_xmind_bytes(doc),
          )
          let reloaded = prop_unwrap_doc(
            @moon-xmind-codec.load_document(rewritten),
          )
          assert_eq(@moon-xmind-codec.diff_documents(doc, reloaded).count(), 0)
        }
        Err(message) => prop_check_no_leak(message)
      }
      match @moon-xmind-codec.check_bytes(bytes) {
        Ok(_) => ()
        Err(message) => prop_check_no_leak(message)
      }
      // `report_json` is the browser-facing entry point: it must always return
      // a JSON object string and never surface compiler source locations.
      let report = @moon-xmind-codec.report_json(bytes)
      assert_true(report.contains("\"ok\":"))
      assert_false(report.contains("src/zip_"))
      assert_false(report.contains("src/archive"))
      assert_false(report.contains("FAILED: "))
    }
  }
}

///|
test "fuzz: random JSON and Markdown text never crash the parsers" {
  let alphabet : Array[String] = [
    "{", "}", "[", "]", "\"", ":", ",", "a", "b", "1", "0", "\n", " ", "\t", "#",
    "-", "@", "|", "\\", "_", "t", "r", "u", "e", "f", "n", "l", "s", ":", "\"id\"",
    "\"title\"", "\"children\"", "\"attached\"", "### ", "@id: ", "@labels: ", "- ",
    "  ", "true", "null", "[0]", "{}",
  ]
  let rng : Array[UInt64] = [0xF00DUL]
  for iteration = 0; iteration < 160; iteration = iteration + 1 {
    let parts = prop_below(rng, 24)
    let mut text = ""
    for i = 0; i < parts; i = i + 1 {
      text = text + prop_pick(rng, alphabet)
    }
    match @moon-xmind-codec.parse_document(text) {
      Ok(doc) => {
        // Any parseable document must also be writable and reloadable.
        let bytes = prop_unwrap_bytes(
          @moon-xmind-codec.document_to_xmind_bytes(doc),
        )
        let reloaded = prop_unwrap_doc(@moon-xmind-codec.load_document(bytes))
        assert_eq(reloaded.topic_count(), doc.topic_count())
      }
      Err(message) => prop_check_no_leak(message)
    }
    match @moon-xmind-codec.from_markdown(text) {
      Ok(doc) => {
        let exported = @moon-xmind-codec.to_markdown(doc)
        let again = prop_unwrap_doc(
          @moon-xmind-codec.from_markdown(exported.markdown()),
        )
        assert_eq(@moon-xmind-codec.diff_documents(doc, again).count(), 0)
      }
      Err(message) => prop_check_no_leak(message)
    }
    match @moon-xmind-codec.markdown_to_xmind_bytes(text) {
      Ok(bytes) => {
        let doc = prop_unwrap_doc(@moon-xmind-codec.load_document(bytes))
        assert_true(doc.topic_count() >= 1)
      }
      Err(message) => prop_check_no_leak(message)
    }
  }
}

// ---------------------------------------------------------------------------
// Regression tests for nesting-depth limits found while fuzzing.
// ---------------------------------------------------------------------------

///|
fn prop_nested_markdown(levels : Int32) -> String {
  let sb = StringBuilder()
  sb.write_string("# deep\n")
  sb.write_string("@id: deep-sheet\n")
  for i = 0; i < levels; i = i + 1 {
    for j = 0; j < i; j = j + 1 {
      sb.write_string("  ")
    }
    sb.write_string("- n")
    sb.write_string(i.to_string())
    sb.write_string("\n")
    for j = 0; j < i + 1; j = j + 1 {
      sb.write_string("  ")
    }
    sb.write_string("@id: n")
    sb.write_string(i.to_string())
    sb.write_string("\n")
  }
  sb.to_string()
}

///|
test "regression: deeply nested Markdown is rejected before recursion" {
  let md = prop_nested_markdown(1500)
  match @moon-xmind-codec.from_markdown(md) {
    Ok(_) => fail("1500-level markdown must be rejected")
    Err(message) => {
      assert_true(message.contains("topic nesting depth exceeds limit 512"))
      prop_check_no_leak(message)
    }
  }
  match @moon-xmind-codec.markdown_to_xmind_bytes(md) {
    Ok(_) => fail("1500-level markdown must not be written")
    Err(message) => {
      assert_true(message.contains("topic nesting depth exceeds limit 512"))
      prop_check_no_leak(message)
    }
  }
}

///|
test "regression: exactly 512 Markdown levels is accepted on every backend" {
  let md = prop_nested_markdown(512)
  let doc = prop_unwrap_doc(@moon-xmind-codec.from_markdown(md))
  assert_eq(doc.max_depth(), 512)
  let bytes = prop_unwrap_bytes(@moon-xmind-codec.markdown_to_xmind_bytes(md))
  let reloaded = prop_unwrap_doc(@moon-xmind-codec.load_document(bytes))
  assert_eq(reloaded.max_depth(), 512)
  assert_eq(@moon-xmind-codec.diff_documents(doc, reloaded).count(), 0)
}

///|
test "regression: over-deep nested JSON content is rejected cleanly" {
  let levels = 513
  let sb = StringBuilder()
  sb.write_string("[{\"title\":\"sheet\",\"rootTopic\":")
  for i = 0; i < levels; i = i + 1 {
    sb.write_string("{\"title\":\"n\",\"children\":{\"attached\":[")
  }
  sb.write_string("{\"title\":\"leaf\"}")
  for i = 0; i < levels; i = i + 1 {
    sb.write_string("]}}")
  }
  sb.write_string("}]")
  match @moon-xmind-codec.parse_document(sb.to_string()) {
    Ok(_) => fail("513-level JSON document must be rejected")
    Err(message) => {
      assert_true(message.contains("topic nesting depth exceeds limit 512"))
      prop_check_no_leak(message)
    }
  }
}

///|
test "property: serialization differences are always reported by diff" {
  let seeds : Array[UInt64] = [
    11UL, 101UL, 20261228UL, 0xABCDEFUL, 0x1234UL, 0xF0F0UL,
  ]
  for base_seed in seeds {
    for round = 0; round < 4; round = round + 1 {
      let seed_a = base_seed + round.to_uint64() * 0x9E3779B97F4A7C15UL
      let seed_b = seed_a + 0xBF58476D1CE4E5B9UL
      let a = prop_gen_document(seed_a, true)
      let b = prop_gen_document(seed_b, true)
      if a.to_xmind_json() != b.to_xmind_json() {
        assert_true(@moon-xmind-codec.diff_documents(a, b).count() > 0)
      }
      assert_eq(@moon-xmind-codec.diff_documents(a, a).count(), 0)
      let sheet = a.sheets()[0]
      let changed = sheet.with_root(
        sheet.root().with_title(sheet.root().title() + "!"),
      )
      let mutated = @moon-xmind-codec.new_document([changed])
      assert_true(a.to_xmind_json() != mutated.to_xmind_json())
      assert_true(@moon-xmind-codec.diff_documents(a, mutated).count() > 0)
    }
  }
}
