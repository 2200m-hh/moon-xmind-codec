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

///|
test "legacy structure branch width extensions and realHTML round-trip losslessly" {
  let xml = "<xmap-content xmlns=\"urn:xmind:xmap:xmlns:content:2.0\" version=\"2.0\">" +
    "<sheet id=\"s1\"><title>Sheet</title>" +
    "<extensions><extension provider=\"sheet.provider\"><content><flag>yes</flag></content></extension></extensions>" +
    "<topic id=\"root\" structure-class=\"org.xmind.ui.logic.right\" branch=\"folded\">" +
    "<title>Root</title>" +
    "<extensions><extension provider=\"org.xmind.ui.map.unbalanced\"><content><right-number>3</right-number></content></extension></extensions>" +
    "<notes><html><p>hi &amp; <span style-id=\"st1\">bold</span></p><p/></html></notes>" +
    "<children><topics>" +
    "<topic id=\"t2\"><title>T2</title><notes><plain>plain text</plain><html><div><b>plain text</b></div></html></notes></topic>" +
    "<topic id=\"t3\"><title width=\"abc\">BadWidth</title></topic>" +
    "</topics></children></topic></sheet></xmap-content>"
  let doc = @moon-xmind-codec.parse_legacy_document(xml).unwrap()
  let sheet_json = @moon-xmind-codec.canonical_json(doc.sheets()[0].raw())
  assert_true(
    sheet_json.contains(
      "\"extensions\":[{\"content\":[{\"content\":\"yes\",\"name\":\"flag\"}],\"provider\":\"sheet.provider\"}]",
    ),
  )
  let root_raw = doc.sheets()[0].root().raw()
  let root_str = @moon-xmind-codec.canonical_json(root_raw)
  assert_true(
    root_str.contains("\"structureClass\":\"org.xmind.ui.logic.right\""),
  )
  assert_true(root_str.contains("\"branch\":\"folded\""))
  assert_true(
    root_str.contains(
      "\"extensions\":[{\"content\":[{\"content\":\"3\",\"name\":\"right-number\"}],\"provider\":\"org.xmind.ui.map.unbalanced\"}]",
    ),
  )
  let root_html = match root_raw {
    Object(m) =>
      match m.get("notes") {
        Some(Object(nm)) =>
          match nm.get("realHTML") {
            Some(Object(hm)) => hm.get("content")
            _ => None
          }
        _ => None
      }
    _ => None
  }
  assert_eq(
    root_html.map(fn(v) { v.stringify() }).unwrap_or(""),
    "\"<p>hi &amp; <span style-id=\\\"st1\\\">bold</span></p><p></p>\"",
  )
  let kids = doc.sheets()[0].root().children()
  assert_eq(kids.length(), 2)
  assert_false(kids[1].raw().stringify().contains("\"width\""))
  let bytes = @moon-xmind-codec.document_to_xmind_bytes(doc).unwrap()
  let reloaded = @moon-xmind-codec.load_document(bytes).unwrap()
  assert_eq(@moon-xmind-codec.diff_documents(doc, reloaded).count(), 0)
  let reloaded_root_str = @moon-xmind-codec.canonical_json(
    reloaded.sheets()[0].root().raw(),
  )
  assert_true(reloaded_root_str.contains("\"realHTML\""))
  assert_true(reloaded_root_str.contains("<span style-id="))
  assert_true(
    reloaded.sheets()[0].root().children()[0]
    .raw()
    .stringify()
    .contains("\"plain\":{\"content\":\"plain text\"}") ||
    reloaded.sheets()[0].root().children()[0]
    .raw()
    .stringify()
    .contains("\"plain\": {\"content\": \"plain text\"}"),
  )
}

///|
test "legacy HTML notes serializer handles deep nesting without stack overflow" {
  let mut html_body = ""
  for _ in 0..<2000 {
    html_body = html_body + "<div>"
  }
  html_body = html_body + "deep"
  for _ in 0..<2000 {
    html_body = html_body + "</div>"
  }
  let xml = "<xmap-content xmlns=\"urn:xmind:xmap:xmlns:content:2.0\" version=\"2.0\">" +
    "<sheet id=\"s1\"><topic id=\"root\"><title>R</title>" +
    "<notes><html>" +
    html_body +
    "</html></notes>" +
    "</topic></sheet></xmap-content>"
  let doc = @moon-xmind-codec.parse_legacy_document(xml).unwrap()
  let raw_str = doc.sheets()[0].root().raw().stringify()
  assert_true(raw_str.contains("\"realHTML\""))
  let bytes = @moon-xmind-codec.document_to_xmind_bytes(doc).unwrap()
  let reloaded = @moon-xmind-codec.load_document(bytes).unwrap()
  assert_eq(@moon-xmind-codec.diff_documents(doc, reloaded).count(), 0)
}
