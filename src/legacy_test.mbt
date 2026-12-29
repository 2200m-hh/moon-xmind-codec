///|
test "legacy topic position maps to numeric modern position field" {
  let xml = "<xmap-content xmlns=\"urn:xmind:xmap:xmlns:content:2.0\" xmlns:svg=\"http://www.w3.org/2000/svg\" version=\"2.0\">" +
    "<sheet id=\"s1\"><title>Sheet</title>" +
    "<topic id=\"root\"><title>Root</title>" +
    "<children><topics type=\"detached\">" +
    "<topic id=\"d1\"><title>Floating</title><position svg:x=\"62\" svg:y=\"-44.5\"/></topic>" +
    "<topic id=\"d2\"><title>PlainAttr</title><position x=\"0\" y=\"30\"/></topic>" +
    "</topics></children>" +
    "</topic></sheet></xmap-content>"
  let doc = @moon-xmind-codec.parse_legacy_document(xml).unwrap()
  assert_eq(doc.sheets().length(), 1)
  let detached = doc.sheets()[0].root().detached()
  assert_eq(detached.length(), 2)
  match detached[0].raw() {
    Object(m) => {
      let pos = m.get("position").unwrap()
      assert_eq(@moon-xmind-codec.canonical_json(pos), "{\"x\":62,\"y\":-44.5}")
    }
    _ => fail("expected topic raw object")
  }
}

///|
test "legacy position survives export to modern xmind and reload without diff" {
  let xml = "<xmap-content xmlns=\"urn:xmind:xmap:xmlns:content:2.0\" version=\"2.0\">" +
    "<sheet id=\"s1\"><title>Sheet</title>" +
    "<topic id=\"root\"><title>Root</title>" +
    "<children><topics type=\"detached\">" +
    "<topic id=\"d1\"><title>Floating</title><position x=\"62\" y=\"344\"/></topic>" +
    "<topic id=\"bad\"><title>BadPos</title><position x=\"abc\" y=\"5\"/></topic>" +
    "<topic id=\"half\"><title>HalfPos</title><position x=\"10\"/></topic>" +
    "</topics></children>" +
    "</topic></sheet></xmap-content>"
  let doc = @moon-xmind-codec.parse_legacy_document(xml).unwrap()
  let bytes = @moon-xmind-codec.document_to_xmind_bytes(doc).unwrap()
  let reloaded = @moon-xmind-codec.load_document(bytes).unwrap()
  assert_eq(@moon-xmind-codec.diff_documents(doc, reloaded).count(), 0)
  let detached = reloaded.sheets()[0].root().detached()
  assert_eq(detached.length(), 3)
  assert_true(
    detached[0].raw().stringify().contains("\"position\":{\"x\":62,\"y\":344}"),
  )
  assert_false(detached[1].raw().stringify().contains("\"position\""))
  assert_false(detached[2].raw().stringify().contains("\"position\""))
}

///|
test "legacy topics without explicit type default to attached children" {
  let xml = "<xmap-content xmlns=\"urn:xmind:xmap:xmlns:content:2.0\" version=\"2.0\">" +
    "<sheet id=\"s\"><topic id=\"root\"><title>XMind Preview</title>" +
    "<children><topics><topic id=\"child\"><title>Child topic</title>" +
    "<children><topics><topic id=\"grand\"><title>Grand child</title></topic></topics></children>" +
    "</topic></topics></children></topic></sheet></xmap-content>"
  let doc = @moon-xmind-codec.parse_legacy_document(xml).unwrap()
  assert_eq(doc.topic_count(), 3)
  assert_eq(doc.sheets()[0].root().children()[0].id(), "child")
  assert_eq(doc.sheets()[0].root().children()[0].children()[0].id(), "grand")
}

///|
test "legacy callout topics project to children.callout and round-trip" {
  let xml = "<xmap-content xmlns=\"urn:xmind:xmap:xmlns:content:2.0\" version=\"2.0\">" +
    "<sheet id=\"s1\"><topic id=\"root\"><title>Root</title>" +
    "<children>" +
    "<topics type=\"attached\"><topic id=\"a1\"><title>Branch</title>" +
    "<children><topics type=\"callout\"><topic id=\"co1\"><title>标注callout</title><position x=\"10\" y=\"20\"/></topic></topics></children>" +
    "</topic></topics>" +
    "</children></topic></sheet></xmap-content>"
  let doc = @moon-xmind-codec.parse_legacy_document(xml).unwrap()
  let bytes = @moon-xmind-codec.document_to_xmind_bytes(doc).unwrap()
  let reloaded = @moon-xmind-codec.load_document(bytes).unwrap()
  assert_eq(@moon-xmind-codec.diff_documents(doc, reloaded).count(), 0)
  let branch = reloaded.sheets()[0].root().children()[0]
  match branch.raw() {
    Object(m) => {
      let children = match m.get("children") {
        Some(Object(cm)) => cm
        _ => fail("missing children object")
      }
      match children.get("callout") {
        Some(Array(items)) => {
          assert_eq(items.length(), 1)
          let callout_str = items[0].stringify()
          assert_true(callout_str.contains("标注callout"))
          assert_true(
            callout_str.contains("\"position\":{") ||
            callout_str.contains("\"position\": {"),
          )
        }
        _ => fail("missing children.callout array")
      }
    }
    _ => fail("expected branch object")
  }
}
