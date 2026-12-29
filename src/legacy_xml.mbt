///|
/// Minimal XML tree used only for legacy `content.xml` conversion.
struct XmlNode {
  name : String
  attrs : Map[String, String]
  mut text : String
  children : Array[XmlNode]
  parts : Array[XmlPart]
}

///|
/// Ordered text/element children of an XML node so XHTML notes can be
/// serialized back without reordering inline text around `<span>` runs.
priv enum XmlPart {
  TextPart(String)
  ElemPart(XmlNode)
}

///|
priv enum HtmlEmit {
  EmitText(String)
  EmitOpen(XmlNode)
  EmitClose(String)
}

///|
fn make_xml_node(element : @xml.NamespaceElement) -> XmlNode {
  let attrs : Map[String, String] = Map([])
  for attribute in element.attributes {
    attrs.set(attribute.name.local_name, attribute.value)
  }
  { name: element.name.local_name, attrs, text: "", children: [], parts: [], }
}

///|
fn xml_attr(node : XmlNode, key : String) -> String {
  match node.attrs.get(key) {
    Some(value) => value
    None => ""
  }
}

///|
fn xml_child(node : XmlNode, name : String) -> XmlNode? {
  for child in node.children {
    if child.name == name {
      return Some(child)
    }
  }
  None
}

///|
fn xml_child_text(node : XmlNode, name : String) -> String {
  match xml_child(node, name) {
    Some(child) => child.text
    None => ""
  }
}

///|
fn xml_object(pairs : Array[(String, @json.Json)]) -> @json.Json {
  @json.Json::object(Map(pairs))
}

///|
fn xml_string_array(values : Array[String]) -> @json.Json {
  let items : Array[@json.Json] = []
  for value in values {
    items.push(@json.Json::string(value))
  }
  @json.Json::array(items)
}

///|
/// Parse legacy XML into a small generic tree using the namespace-aware reader.
pub fn parse_legacy_tree(input : String) -> Result[XmlNode, String] {
  let reader = @xml.NamespaceReader::from_string(input)
  let stack : Array[XmlNode] = []
  let mut root : XmlNode? = None
  let mut done = false
  while !done {
    let event = reader.read_event() catch {
      error => return Err("xml parse error: " + error.to_string())
    }
    match event.kind {
      @xml.Start(element) => stack.push(make_xml_node(element))
      @xml.Empty(element) => {
        let node = make_xml_node(element)
        if stack.length() == 0 {
          if root is Some(_) {
            return Err("xml contains multiple root elements")
          }
          root = Some(node)
        } else {
          stack[stack.length() - 1].children.push(node)
          stack[stack.length() - 1].parts.push(ElemPart(node))
        }
      }
      @xml.Text(content) =>
        if stack.length() > 0 {
          stack[stack.length() - 1].text = stack[stack.length() - 1].text +
            content
          stack[stack.length() - 1].parts.push(TextPart(content))
        }
      @xml.CData(content) =>
        if stack.length() > 0 {
          stack[stack.length() - 1].text = stack[stack.length() - 1].text +
            content
          stack[stack.length() - 1].parts.push(TextPart(content))
        }
      @xml.End(_) => {
        if stack.length() == 0 {
          return Err("xml has an unmatched closing tag")
        }
        let node = stack.pop().unwrap()
        if stack.length() == 0 {
          if root is Some(_) {
            return Err("xml contains multiple root elements")
          }
          root = Some(node)
        } else {
          stack[stack.length() - 1].children.push(node)
          stack[stack.length() - 1].parts.push(ElemPart(node))
        }
      }
      @xml.Eof => done = true
      _ => ()
    }
  }
  match root {
    Some(node) => Ok(node)
    None => Err("xml contains no root element")
  }
}

///|
fn legacy_topic_children(node : XmlNode, wanted_kind : String) -> @json.Json {
  let items : Array[@json.Json] = []
  match xml_child(node, "children") {
    Some(children) =>
      for topics in children.children {
        if topics.name == "topics" {
          // XMind 8 omits `type` on the default attached list (`<topics>`).
          let raw_kind = xml_attr(topics, "type")
          let actual_kind = if raw_kind == "" { "attached" } else { raw_kind }
          if actual_kind == wanted_kind {
            for topic in topics.children {
              if topic.name == "topic" {
                match legacy_topic_to_json(topic) {
                  Ok(value) => items.push(value)
                  Err(_) => ()
                }
              }
            }
          }
        }
      }
    None => ()
  }
  @json.Json::array(items)
}

///|
fn write_html_escaped_text(sb : StringBuilder, value : String) -> Unit {
  for ch in value {
    match ch {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      _ => sb.write_char(ch)
    }
  }
}

///|
fn write_html_escaped_attr(sb : StringBuilder, value : String) -> Unit {
  for ch in value {
    match ch {
      '&' => sb.write_string("&amp;")
      '<' => sb.write_string("&lt;")
      '>' => sb.write_string("&gt;")
      '"' => sb.write_string("&quot;")
      _ => sb.write_char(ch)
    }
  }
}

///|
fn html_emit_of_part(part : XmlPart) -> HtmlEmit {
  match part {
    TextPart(t) => EmitText(t)
    ElemPart(n) => EmitOpen(n)
  }
}

///|
/// Serialize the inner markup of an element (`<html>` notes body) iteratively so
/// deeply nested HTML tags cannot overflow the call stack. Non-void tags always
/// use explicit `<tag>...</tag>` pairs; attribute names are sorted so output is
/// deterministic across runs and targets.
fn serialize_xml_inner_html(node : XmlNode) -> String {
  let sb = StringBuilder()
  let stack : Array[HtmlEmit] = []
  for i = node.parts.length() - 1; i >= 0; i = i - 1 {
    stack.push(html_emit_of_part(node.parts[i]))
  }
  while stack.length() > 0 {
    match stack.pop().unwrap() {
      EmitText(text) => write_html_escaped_text(sb, text)
      EmitClose(name) => {
        sb.write_string("</")
        sb.write_string(name)
        sb.write_char('>')
      }
      EmitOpen(child) => {
        sb.write_char('<')
        sb.write_string(child.name)
        let keys : Array[String] = []
        for k, _ in child.attrs {
          keys.push(k)
        }
        keys.sort()
        for key in keys {
          sb.write_char(' ')
          sb.write_string(key)
          sb.write_string("=\"")
          write_html_escaped_attr(sb, child.attrs.get(key).unwrap())
          sb.write_char('"')
        }
        sb.write_char('>')
        stack.push(EmitClose(child.name))
        for i = child.parts.length() - 1; i >= 0; i = i - 1 {
          stack.push(html_emit_of_part(child.parts[i]))
        }
      }
    }
  }
  sb.to_string()
}

///|
fn legacy_topic_notes(node : XmlNode) -> @json.Json {
  let notes = xml_child(node, "notes")
  let content = match notes {
    Some(notes) => xml_child_text(notes, "plain")
    None => ""
  }
  let html_content = match notes {
    Some(notes) =>
      match xml_child(notes, "html") {
        Some(html_node) => serialize_xml_inner_html(html_node)
        None => ""
      }
    None => ""
  }
  let pairs : Array[(String, @json.Json)] = []
  if content != "" {
    pairs.push(
      ("plain", xml_object([("content", @json.Json::string(content))])),
    )
  }
  if html_content != "" {
    pairs.push(
      ("realHTML", xml_object([("content", @json.Json::string(html_content))])),
    )
  }
  if pairs.length() == 0 {
    @json.Json::null()
  } else {
    xml_object(pairs)
  }
}

///|
fn legacy_extensions(node : XmlNode) -> Array[@json.Json] {
  let items : Array[@json.Json] = []
  match xml_child(node, "extensions") {
    Some(extensions) =>
      for ext in extensions.children {
        if ext.name == "extension" {
          let provider = xml_attr(ext, "provider")
          let content_items : Array[@json.Json] = []
          match xml_child(ext, "content") {
            Some(content_node) =>
              for entry in content_node.children {
                if entry.name != "" {
                  content_items.push(
                    xml_object([
                      ("name", @json.Json::string(entry.name)),
                      ("content", @json.Json::string(entry.text)),
                    ]),
                  )
                }
              }
            None => ()
          }
          if provider != "" && content_items.length() > 0 {
            items.push(
              xml_object([
                ("provider", @json.Json::string(provider)),
                ("content", @json.Json::array(content_items)),
              ]),
            )
          }
        }
      }
    None => ()
  }
  items
}

///|
fn legacy_title_width(node : XmlNode) -> @json.Json? {
  match xml_child(node, "title") {
    Some(title) => {
      let raw_width = xml_attr(title, "width")
      if raw_width == "" {
        return None
      }
      let value = @json.parse(raw_width) catch { _ => return None }
      match value {
        Number(_, ..) => Some(value)
        _ => None
      }
    }
    None => None
  }
}

///|
fn legacy_topic_labels(node : XmlNode) -> @json.Json {
  let values : Array[String] = []
  match xml_child(node, "labels") {
    Some(labels) =>
      for label in labels.children {
        if label.name == "label" && label.text != "" {
          values.push(label.text)
        }
      }
    None => ()
  }
  xml_string_array(values)
}

///|
fn legacy_topic_markers(node : XmlNode) -> @json.Json {
  let items : Array[@json.Json] = []
  match xml_child(node, "marker-refs") {
    Some(refs) =>
      for marker in refs.children {
        if marker.name == "marker-ref" {
          let id = xml_attr(marker, "marker-id")
          if id != "" {
            items.push(xml_object([("markerId", @json.Json::string(id))]))
          }
        }
      }
    None => ()
  }
  @json.Json::array(items)
}

///|
fn legacy_topic_boundaries(node : XmlNode) -> @json.Json {
  let items : Array[@json.Json] = []
  match xml_child(node, "boundaries") {
    Some(boundaries) =>
      for boundary in boundaries.children {
        if boundary.name == "boundary" {
          items.push(
            xml_object([
              ("id", @json.Json::string(xml_attr(boundary, "id"))),
              ("title", @json.Json::string(xml_child_text(boundary, "title"))),
              ("range", @json.Json::string(xml_attr(boundary, "range"))),
            ]),
          )
        }
      }
    None => ()
  }
  @json.Json::array(items)
}

///|
fn legacy_topic_summaries(node : XmlNode) -> @json.Json {
  let items : Array[@json.Json] = []
  match xml_child(node, "summaries") {
    Some(summaries) =>
      for summary in summaries.children {
        if summary.name == "summary" {
          items.push(
            xml_object([
              ("id", @json.Json::string(xml_attr(summary, "id"))),
              ("range", @json.Json::string(xml_attr(summary, "range"))),
              ("topicId", @json.Json::string(xml_attr(summary, "topic-id"))),
            ]),
          )
        }
      }
    None => ()
  }
  @json.Json::array(items)
}

///|
/// Parse a legacy `<position>` child (attributes `svg:x` / `svg:y`, matched by
/// local name) into the modern `{"x": number, "y": number}` topic field. Returns
/// `None` when absent or non-numeric so malformed values never corrupt `raw`.
fn legacy_position(node : XmlNode) -> @json.Json? {
  match xml_child(node, "position") {
    Some(pos) => {
      let x_text = xml_attr(pos, "x")
      let y_text = xml_attr(pos, "y")
      if x_text == "" || y_text == "" {
        return None
      }
      let xv = @json.parse(x_text) catch { _ => return None }
      let yv = @json.parse(y_text) catch { _ => return None }
      match (xv, yv) {
        (Number(_, ..), Number(_, ..)) =>
          Some(xml_object([("x", xv), ("y", yv)]))
        _ => None
      }
    }
    None => None
  }
}

///|
fn legacy_topic_to_json(node : XmlNode) -> Result[@json.Json, String] {
  if node.name != "topic" {
    return Err("expected topic element")
  }
  // Modern XMind stores callout topics under `children.callout`. Only emit the
  // key when non-empty so files without callouts keep their existing shape.
  let child_pairs : Array[(String, @json.Json)] = [
    ("attached", legacy_topic_children(node, "attached")),
    ("detached", legacy_topic_children(node, "detached")),
    ("summary", legacy_topic_children(node, "summary")),
  ]
  let callout_items = legacy_topic_children(node, "callout")
  match callout_items {
    Array(arr) if arr.length() > 0 =>
      child_pairs.push(("callout", callout_items))
    _ => ()
  }
  let children = xml_object(child_pairs)
  let pairs : Array[(String, @json.Json)] = [
    ("id", @json.Json::string(xml_attr(node, "id"))),
    ("title", @json.Json::string(xml_child_text(node, "title"))),
    ("href", @json.Json::string(xml_attr(node, "href"))),
    ("notes", legacy_topic_notes(node)),
    ("labels", legacy_topic_labels(node)),
    ("markers", legacy_topic_markers(node)),
    ("boundaries", legacy_topic_boundaries(node)),
    ("summaries", legacy_topic_summaries(node)),
    ("children", children),
  ]
  match legacy_position(node) {
    Some(position) => pairs.push(("position", position))
    None => ()
  }
  let structure_class = xml_attr(node, "structure-class")
  if structure_class != "" {
    pairs.push(("structureClass", @json.Json::string(structure_class)))
  }
  let branch = xml_attr(node, "branch")
  if branch != "" {
    pairs.push(("branch", @json.Json::string(branch)))
  }
  match legacy_title_width(node) {
    Some(width) => pairs.push(("width", width))
    None => ()
  }
  let extensions = legacy_extensions(node)
  if extensions.length() > 0 {
    pairs.push(("extensions", @json.Json::array(extensions)))
  }
  Ok(xml_object(pairs))
}

///|
fn legacy_relationships(sheet : XmlNode) -> @json.Json {
  let items : Array[@json.Json] = []
  match xml_child(sheet, "relationships") {
    Some(relationships) =>
      for relationship in relationships.children {
        if relationship.name == "relationship" {
          items.push(
            xml_object([
              ("id", @json.Json::string(xml_attr(relationship, "id"))),
              ("end1Id", @json.Json::string(xml_attr(relationship, "end1"))),
              ("end2Id", @json.Json::string(xml_attr(relationship, "end2"))),
              (
                "title",
                @json.Json::string(xml_child_text(relationship, "title")),
              ),
            ]),
          )
        }
      }
    None => ()
  }
  @json.Json::array(items)
}

///|
fn legacy_sheet_to_json(sheet : XmlNode) -> Result[@json.Json, String] {
  if sheet.name != "sheet" {
    return Err("expected sheet element")
  }
  let root = match xml_child(sheet, "topic") {
    Some(topic) =>
      match legacy_topic_to_json(topic) {
        Ok(value) => value
        Err(message) => return Err(message)
      }
    None => return Err("legacy sheet is missing topic")
  }
  let sheet_pairs : Array[(String, @json.Json)] = [
    ("id", @json.Json::string(xml_attr(sheet, "id"))),
    ("title", @json.Json::string(xml_child_text(sheet, "title"))),
    ("rootTopic", root),
    ("relationships", legacy_relationships(sheet)),
  ]
  let sheet_extensions = legacy_extensions(sheet)
  if sheet_extensions.length() > 0 {
    sheet_pairs.push(("extensions", @json.Json::array(sheet_extensions)))
  }
  Ok(xml_object(sheet_pairs))
}

///|
/// Count topic nesting iteratively before conversion. `legacy_topic_to_json`
/// and `parse_topic` are recursive; a 2,000-level XML tree would otherwise
/// overflow the JS stack in the adapter or the shared model.
fn legacy_topic_depth(root : XmlNode) -> Int32 {
  let stack : Array[(XmlNode, Int32)] = [(root, 0)]
  let mut deepest = 0
  while stack.length() > 0 {
    let (node, depth) = stack.pop().unwrap()
    let next_depth = if node.name == "topic" { depth + 1 } else { depth }
    if next_depth > deepest {
      deepest = next_depth
    }
    for child in node.children {
      stack.push((child, next_depth))
    }
  }
  deepest
}

///|
/// Convert a legacy `content.xml` document into the shared JSON projection and
/// parse it with the same sheet/topic model as modern files.
pub fn parse_legacy_document(input : String) -> Result[Document, String] {
  let root = match parse_legacy_tree(input) {
    Ok(root) => root
    Err(message) => return Err(message)
  }
  if root.name != "xmap-content" {
    return Err("legacy content.xml root is not xmap-content")
  }
  let depth = legacy_topic_depth(root)
  if depth > max_topic_depth {
    return Err(
      "legacy topic nesting depth exceeds limit \{max_topic_depth} (found at least \{depth})",
    )
  }
  let sheets : Array[@json.Json] = []
  for sheet in root.children {
    if sheet.name == "sheet" {
      match legacy_sheet_to_json(sheet) {
        Ok(value) => sheets.push(value)
        Err(message) => return Err(message)
      }
    }
  }
  if sheets.length() == 0 {
    return Err("legacy content.xml contains no sheets")
  }
  document_from_json_value(@json.Json::array(sheets), Xml)
}
