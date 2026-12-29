///|
/// Markdown export plus an explicit list of fields that cannot be recovered.
pub struct MarkdownReport {
  markdown : String
  losses : Array[String]
}

///|
pub fn MarkdownReport::markdown(self : MarkdownReport) -> String {
  self.markdown
}

///|
pub fn MarkdownReport::losses(self : MarkdownReport) -> Array[String] {
  self.losses
}

///|
fn indent_text(depth : Int32) -> String {
  let mut out = ""
  for i = 0; i < depth; i = i + 1 {
    out = out + "  "
  }
  out
}

///|
// Single-line escape used by `@note:` so multi-line notes survive Markdown
// round-trips without corrupting the outline structure.
fn encode_markdown_note(text : String) -> String {
  let sb = StringBuilder()
  for ch in text {
    match ch {
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn decode_markdown_note(text : String) -> String {
  let chars : Array[Char] = []
  for ch in text {
    chars.push(ch)
  }
  let sb = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '\\' && i + 1 < chars.length() {
      match chars[i + 1] {
        'n' => {
          sb.write_char('\n')
          i = i + 2
        }
        'r' => {
          sb.write_char('\r')
          i = i + 2
        }
        '\\' => {
          sb.write_char('\\')
          i = i + 2
        }
        _ => {
          sb.write_char('\\')
          i = i + 1
        }
      }
    } else {
      sb.write_char(chars[i])
      i = i + 1
    }
  }
  sb.to_string()
}

///|
fn add_loss(losses : Array[String], message : String) -> Unit {
  if !losses.contains(message) {
    losses.push(message)
  }
}

///|
// Metadata fields are separated by ` | ` (or `, ` inside label/marker lists).
// Escape the delimiters, backslashes and line breaks so arbitrary titles, ids,
// hrefs, labels and markers survive Markdown round-trips on one line.
fn encode_markdown_field(text : String) -> String {
  let sb = StringBuilder()
  for ch in text {
    match ch {
      '\\' => sb.write_string("\\\\")
      '|' => sb.write_string("\\|")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn decode_markdown_title(text : String) -> String {
  let chars : Array[Char] = []
  for ch in text {
    chars.push(ch)
  }
  let sb = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '\\' && i + 1 < chars.length() {
      match chars[i + 1] {
        'n' => {
          sb.write_char('\n')
          i = i + 2
        }
        'r' => {
          sb.write_char('\r')
          i = i + 2
        }
        '\\' => {
          sb.write_char('\\')
          i = i + 2
        }
        _ => {
          sb.write_char('\\')
          sb.write_char(chars[i + 1])
          i = i + 2
        }
      }
    } else {
      sb.write_char(chars[i])
      i = i + 1
    }
  }
  sb.to_string()
}

///|
// Outline (`- `) and sheet (`# `) titles are whole remainder-of-line fields (not
// `|`-delimited), so only backslash and CR/LF are escaped. Plain titles without
// backslashes or line breaks serialize byte-identically to before.
fn encode_markdown_title(text : String) -> String {
  let sb = StringBuilder()
  for ch in text {
    match ch {
      '\\' => sb.write_string("\\\\")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn decode_markdown_field(text : String) -> String {
  let chars : Array[Char] = []
  for ch in text {
    chars.push(ch)
  }
  let sb = StringBuilder()
  let mut i = 0
  while i < chars.length() {
    if chars[i] == '\\' && i + 1 < chars.length() {
      match chars[i + 1] {
        'n' => {
          sb.write_char('\n')
          i = i + 2
        }
        'r' => {
          sb.write_char('\r')
          i = i + 2
        }
        '\\' => {
          sb.write_char('\\')
          i = i + 2
        }
        '|' => {
          sb.write_char('|')
          i = i + 2
        }
        ',' => {
          sb.write_char(',')
          i = i + 2
        }
        _ => {
          // Preserve unknown legacy escape sequences verbatim.
          sb.write_char('\\')
          sb.write_char(chars[i + 1])
          i = i + 2
        }
      }
    } else {
      sb.write_char(chars[i])
      i = i + 1
    }
  }
  sb.to_string()
}

///|
// Split on an unescaped delimiter, keeping escape pairs intact for decoding.
fn split_unescaped_delimiter(
  text : String,
  delimiter : String,
) -> Array[String] {
  let chars : Array[Char] = []
  for ch in text {
    chars.push(ch)
  }
  let delim : Array[Char] = []
  for ch in delimiter {
    delim.push(ch)
  }
  let parts : Array[String] = []
  let sb = StringBuilder()
  let mut i = 0
  let dlen = delim.length()
  while i < chars.length() {
    if chars[i] == '\\' && i + 1 < chars.length() {
      sb.write_char(chars[i])
      sb.write_char(chars[i + 1])
      i = i + 2
      continue
    }
    let mut matched = i + dlen <= chars.length()
    if matched {
      let mut j = 0
      while j < dlen {
        if chars[i + j] != delim[j] {
          matched = false
        }
        j = j + 1
      }
    }
    if matched {
      parts.push(sb.to_string())
      sb.reset()
      i = i + dlen
    } else {
      sb.write_char(chars[i])
      i = i + 1
    }
  }
  parts.push(sb.to_string())
  parts
}

///|
fn encode_markdown_list_item(text : String) -> String {
  let sb = StringBuilder()
  for ch in text {
    match ch {
      '\\' => sb.write_string("\\\\")
      ',' => sb.write_string("\\,")
      '\n' => sb.write_string("\\n")
      '\r' => sb.write_string("\\r")
      _ => sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn encode_markdown_list(items : Array[String]) -> String {
  let encoded : Array[String] = []
  for item in items {
    encoded.push(encode_markdown_list_item(item))
  }
  encoded.join(", ")
}

///|
fn append_metadata(out : String, depth : Int32, line : String) -> String {
  out + indent_text(depth) + line + "\n"
}

///|
fn topic_to_markdown(
  topic : Topic,
  depth : Int32,
  losses : Array[String],
  role : String,
) -> String {
  let mut out = indent_text(depth) +
    "- " +
    encode_markdown_title(topic.title()) +
    "\n"
  if topic.id() != "" {
    out = append_metadata(out, depth + 1, "@id: " + topic.id())
  }
  if role != "" {
    out = append_metadata(out, depth + 1, "@role: " + role)
  }
  if topic.labels().length() > 0 {
    out = append_metadata(
      out,
      depth + 1,
      "@labels: " + encode_markdown_list(topic.labels()),
    )
  }
  if topic.markers().length() > 0 {
    out = append_metadata(
      out,
      depth + 1,
      "@markers: " + encode_markdown_list(topic.markers()),
    )
  }
  match topic.href() {
    Some(href) =>
      out = append_metadata(
        out,
        depth + 1,
        "@href: " + encode_markdown_field(href),
      )
    None => ()
  }
  match topic.notes() {
    Some(notes) =>
      out = append_metadata(
        out,
        depth + 1,
        "@note: " + encode_markdown_note(notes),
      )
    None => ()
  }
  for boundary in topic.boundaries() {
    out = append_metadata(
      out,
      depth + 1,
      "@boundary: " +
      encode_markdown_field(boundary.id()) +
      " | " +
      encode_markdown_field(boundary.title()) +
      " | " +
      encode_markdown_field(boundary.range()),
    )
  }
  for summary in topic.summaries() {
    out = append_metadata(
      out,
      depth + 1,
      "@summary: " +
      encode_markdown_field(summary.id()) +
      " | " +
      encode_markdown_field(summary.range()) +
      " | " +
      encode_markdown_field(summary.topic_id()),
    )
  }
  for child in topic.children() {
    out = out + topic_to_markdown(child, depth + 1, losses, "")
  }
  // Summary children are stored as `@role: summary` topics nested under their
  // owner. The importer dispatches them back to `children.summary` instead of
  // `children.attached`.
  for child in topic.summary_children() {
    out = out + topic_to_markdown(child, depth + 1, losses, "summary")
  }
  // Root-level detached topics are emitted by `to_markdown` under
  // "## Detached"; detached topics nested under any non-root topic are emitted
  // in place with `@role: detached` so they round-trip too.
  if depth > 0 || role == "detached" {
    for child in topic.detached() {
      out = out + topic_to_markdown(child, depth + 1, losses, "detached")
    }
  }
  out
}

///|
/// Export a document to a deterministic Markdown outline. The format keeps
/// ids, labels, markers, href, notes, boundaries, summaries and sheet-level
/// relationships as `@` metadata lines so they can be imported again.
fn known_markdown_key(key : String) -> Bool {
  match key {
    "id"
    | "title"
    | "rootTopic"
    | "relationships"
    | "notes"
    | "plain"
    | "content"
    | "href"
    | "labels"
    | "markers"
    | "markerId"
    | "boundaries"
    | "summaries"
    | "range"
    | "topicId"
    | "end1Id"
    | "end2Id"
    | "children"
    | "attached"
    | "detached"
    | "summary" => true
    _ => false
  }
}

///|
fn json_notes_object_has_rich(value : @json.Json) -> Bool {
  match value {
    Object(map) =>
      map.contains("realHTML") || map.contains("html") || map.contains("ops")
    _ => false
  }
}

///|
fn json_has_rich_note_payload(value : @json.Json) -> Bool {
  match value {
    Object(map) => {
      let entries = map.to_array()
      for i = 0; i < entries.length(); i = i + 1 {
        let key = entries[i].0
        let item = entries[i].1
        if (key == "notes" && json_notes_object_has_rich(item)) ||
          json_has_rich_note_payload(item) {
          return true
        }
      }
      false
    }
    Array(items) => {
      for i = 0; i < items.length(); i = i + 1 {
        if json_has_rich_note_payload(items[i]) {
          return true
        }
      }
      false
    }
    _ => false
  }
}

///|
fn json_has_unknown_markdown_fields(value : @json.Json) -> Bool {
  match value {
    Object(map) => {
      let entries = map.to_array()
      for i = 0; i < entries.length(); i = i + 1 {
        let key = entries[i].0
        let item = entries[i].1
        if !known_markdown_key(key) {
          return true
        }
        if key == "notes" && json_notes_object_has_rich(item) {
          continue
        }
        if json_has_unknown_markdown_fields(item) {
          return true
        }
      }
      false
    }
    Array(items) => {
      for i = 0; i < items.length(); i = i + 1 {
        if json_has_unknown_markdown_fields(items[i]) {
          return true
        }
      }
      false
    }
    _ => false
  }
}

///|
pub fn to_markdown(document : Document) -> MarkdownReport {
  let losses : Array[String] = []
  if json_has_unknown_markdown_fields(document.raw()) {
    add_loss(
      losses, "unknown JSON fields (theme, extensions, style, etc.) are not represented",
    )
  }
  if json_has_rich_note_payload(document.raw()) {
    add_loss(
      losses, "rich text notes (realHTML/html/ops) are not represented; only plain text is exported",
    )
  }
  let mut out = ""
  for sheet in document.sheets() {
    out = out + "# " + encode_markdown_title(sheet.title()) + "\n"
    if sheet.id() != "" {
      out = append_metadata(out, 0, "@id: " + sheet.id())
    }
    for relationship in sheet.relationships() {
      out = append_metadata(
        out,
        0,
        "@relationship: " +
        encode_markdown_field(relationship.id()) +
        " | " +
        encode_markdown_field(relationship.end1_id()) +
        " | " +
        encode_markdown_field(relationship.end2_id()) +
        " | " +
        encode_markdown_field(relationship.title()),
      )
    }
    out = out + topic_to_markdown(sheet.root(), 0, losses, "")
    if sheet.root().detached().length() > 0 {
      out = out + "## Detached\n"
      for topic in sheet.root().detached() {
        out = out + topic_to_markdown(topic, 0, losses, "detached")
      }
    }
  }
  { markdown: out, losses, }
}

///|
priv struct MdTopic {
  mut id : String
  mut role : String
  title : String
  labels : Array[String]
  markers : Array[String]
  mut href : String?
  mut note : String?
  boundaries : Array[(String, String, String)]
  summaries : Array[(String, String, String)]
  children : Array[MdTopic]
  detached : Array[MdTopic]
}

///|
priv struct MdSheet {
  mut id : String
  title : String
  relationships : Array[(String, String, String, String)]
  root_holder : Array[MdTopic]
  detached : Array[MdTopic]
}

///|
fn md_parse_boundary(text : String) -> (String, String, String)? {
  let parts = split_unescaped_delimiter(text, " | ")
  if parts.length() != 3 {
    return None
  }
  Some(
    (
      decode_markdown_field(parts[0]),
      decode_markdown_field(parts[1]),
      decode_markdown_field(parts[2]),
    ),
  )
}

///|
fn md_parse_relationship(text : String) -> (String, String, String, String)? {
  let parts = split_unescaped_delimiter(text, " | ")
  if parts.length() != 4 {
    return None
  }
  Some(
    (
      decode_markdown_field(parts[0]),
      decode_markdown_field(parts[1]),
      decode_markdown_field(parts[2]),
      decode_markdown_field(parts[3]),
    ),
  )
}

///|
fn md_topic_to_json(topic : MdTopic) -> @json.Json {
  let label_json : Array[@json.Json] = []
  for label in topic.labels {
    label_json.push(@json.Json::string(label))
  }
  let marker_json : Array[@json.Json] = []
  for marker in topic.markers {
    marker_json.push(
      @json.Json::object(Map([("markerId", @json.Json::string(marker))])),
    )
  }
  let boundary_json : Array[@json.Json] = []
  for (id, title, range) in topic.boundaries {
    boundary_json.push(
      @json.Json::object(
        Map([
          ("id", @json.Json::string(id)),
          ("title", @json.Json::string(title)),
          ("range", @json.Json::string(range)),
        ]),
      ),
    )
  }
  let summary_json : Array[@json.Json] = []
  for (id, range, topic_id) in topic.summaries {
    summary_json.push(
      @json.Json::object(
        Map([
          ("id", @json.Json::string(id)),
          ("range", @json.Json::string(range)),
          ("topicId", @json.Json::string(topic_id)),
        ]),
      ),
    )
  }
  let attached_json : Array[@json.Json] = []
  let detached_json : Array[@json.Json] = []
  let summary_topic_json : Array[@json.Json] = []
  for child in topic.detached {
    detached_json.push(md_topic_to_json(child))
  }
  for child in topic.children {
    let child_json = md_topic_to_json(child)
    match child.role {
      "summary" => summary_topic_json.push(child_json)
      "detached" => detached_json.push(child_json)
      _ => attached_json.push(child_json)
    }
  }
  let notes_json = match topic.note {
    Some(note) =>
      @json.Json::object(
        Map([
          (
            "plain",
            @json.Json::object(Map([("content", @json.Json::string(note))])),
          ),
        ]),
      )
    None => @json.Json::null()
  }
  let href_json = match topic.href {
    Some(href) => @json.Json::string(href)
    None => @json.Json::null()
  }
  @json.Json::object(
    Map([
      ("id", @json.Json::string(topic.id)),
      ("title", @json.Json::string(topic.title)),
      ("href", href_json),
      ("labels", @json.Json::array(label_json)),
      ("markers", @json.Json::array(marker_json)),
      ("notes", notes_json),
      ("boundaries", @json.Json::array(boundary_json)),
      ("summaries", @json.Json::array(summary_json)),
      (
        "children",
        @json.Json::object(
          Map([
            ("attached", @json.Json::array(attached_json)),
            ("detached", @json.Json::array(detached_json)),
            ("summary", @json.Json::array(summary_topic_json)),
          ]),
        ),
      ),
    ]),
  )
}

///|
fn md_sheet_to_json(sheet : MdSheet) -> Result[@json.Json, String] {
  if sheet.root_holder.length() == 0 {
    return Err("sheet '\{sheet.title}' has no root topic")
  }
  let root = sheet.root_holder[0]
  for topic in sheet.detached {
    root.detached.push(topic)
  }
  let relationship_json : Array[@json.Json] = []
  for (id, end1, end2, title) in sheet.relationships {
    relationship_json.push(
      @json.Json::object(
        Map([
          ("id", @json.Json::string(id)),
          ("end1Id", @json.Json::string(end1)),
          ("end2Id", @json.Json::string(end2)),
          ("title", @json.Json::string(title)),
        ]),
      ),
    )
  }
  Ok(
    @json.Json::object(
      Map([
        ("id", @json.Json::string(sheet.id)),
        ("title", @json.Json::string(sheet.title)),
        ("rootTopic", md_topic_to_json(root)),
        ("relationships", @json.Json::array(relationship_json)),
      ]),
    ),
  )
}

///|
/// Import the Markdown subset emitted by `to_markdown`.
pub fn from_markdown(markdown : String) -> Result[Document, String] {
  let sheets : Array[MdSheet] = []
  let mut current_sheet : MdSheet? = None
  let mut stack : Array[MdTopic] = []
  let mut detached_mode = false
  let mut seen_topic = false
  for raw_line in markdown.split("\n") {
    let line = raw_line.to_owned()
    let content = line.trim_start(chars=" ")
    if content == "" {
      continue
    }
    if content.has_prefix("# ") {
      match current_sheet {
        Some(sheet) => sheets.push(sheet)
        None => ()
      }
      current_sheet = Some({
        id: "",
        title: decode_markdown_title(content[2:].to_owned()),
        relationships: [],
        root_holder: [],
        detached: [],
      })
      stack = []
      detached_mode = false
      seen_topic = false
    } else if content == "## Detached" {
      detached_mode = true
      stack = []
    } else if content.has_prefix("@relationship: ") {
      match current_sheet {
        Some(sheet) =>
          match md_parse_relationship(content[15:].to_owned()) {
            Some(value) => sheet.relationships.push(value)
            None => return Err("invalid @relationship line")
          }
        None => return Err("@relationship before sheet heading")
      }
    } else if content.has_prefix("- ") {
      let spaces = line.length() - content.length()
      let depth = spaces / 2
      // Reject over-deep indentation before building MdTopic / JSON trees so
      // recursion never exceeds the stack budget on wasm/js/native alike.
      if depth + 1 > max_topic_depth {
        return Err(
          "topic nesting depth exceeds limit \{max_topic_depth} (found at least \{depth + 1})",
        )
      }
      let topic : MdTopic = {
        id: "",
        role: "",
        title: decode_markdown_title(content[2:].to_owned()),
        labels: [],
        markers: [],
        href: None,
        note: None,
        boundaries: [],
        summaries: [],
        children: [],
        detached: [],
      }
      seen_topic = true
      if detached_mode {
        if depth == 0 {
          match current_sheet {
            Some(sheet) => sheet.detached.push(topic)
            None => return Err("topic before sheet heading")
          }
        } else if stack.length() >= depth {
          stack[depth - 1].children.push(topic)
        } else {
          return Err("detached topic indentation is inconsistent")
        }
        while stack.length() > depth {
          let _ = stack.pop()
        }
        stack.push(topic)
      } else if depth == 0 {
        match current_sheet {
          Some(sheet) => {
            if sheet.root_holder.length() > 0 {
              return Err("sheet has multiple root topics")
            }
            sheet.root_holder.push(topic)
          }
          None => return Err("topic before sheet heading")
        }
        stack = [topic]
      } else {
        if stack.length() < depth {
          return Err("topic indentation is inconsistent")
        }
        stack[depth - 1].children.push(topic)
        while stack.length() > depth {
          let _ = stack.pop()
        }
        stack.push(topic)
      }
    } else if content.has_prefix("@id: ") {
      if stack.length() > 0 {
        stack[stack.length() - 1].id = content[5:].to_owned()
      } else if !seen_topic {
        match current_sheet {
          Some(sheet) => sheet.id = content[5:].to_owned()
          None => return Err("@id before sheet heading")
        }
      } else {
        return Err("@id has no topic")
      }
    } else if content.has_prefix("@role: ") {
      if stack.length() == 0 {
        return Err("@role has no topic")
      }
      let role = content[7:].to_owned()
      if role != "summary" && role != "detached" {
        return Err("invalid @role line")
      }
      stack[stack.length() - 1].role = role
    } else if content.has_prefix("@") {
      if stack.length() == 0 {
        return Err("metadata line has no topic")
      }
      let topic = stack[stack.length() - 1]
      if content.has_prefix("@labels: ") {
        for item in split_unescaped_delimiter(content[9:].to_owned(), ", ") {
          topic.labels.push(decode_markdown_field(item))
        }
      } else if content.has_prefix("@markers: ") {
        for item in split_unescaped_delimiter(content[10:].to_owned(), ", ") {
          topic.markers.push(decode_markdown_field(item))
        }
      } else if content.has_prefix("@href: ") {
        topic.href = Some(decode_markdown_field(content[7:].to_owned()))
      } else if content.has_prefix("@note: ") {
        topic.note = Some(decode_markdown_note(content[7:].to_owned()))
      } else if content.has_prefix("@boundary: ") {
        match md_parse_boundary(content[11:].to_owned()) {
          Some(value) => topic.boundaries.push(value)
          None => return Err("invalid @boundary line")
        }
      } else if content.has_prefix("@summary: ") {
        match md_parse_boundary(content[10:].to_owned()) {
          Some(value) => topic.summaries.push(value)
          None => return Err("invalid @summary line")
        }
      }
    }
  }
  match current_sheet {
    Some(sheet) => sheets.push(sheet)
    None => ()
  }
  if sheets.length() == 0 {
    return Err("Markdown contains no sheet heading")
  }
  let sheet_json : Array[@json.Json] = []
  for sheet in sheets {
    match md_sheet_to_json(sheet) {
      Ok(value) => sheet_json.push(value)
      Err(message) => return Err(message)
    }
  }
  document_from_json_value(@json.Json::array(sheet_json), Markdown)
}
