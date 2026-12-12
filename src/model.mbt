///|
/// Source format of a parsed document.
pub(all) enum DocumentFormat {
  Json
  Xml
  Markdown
}

///|
pub fn DocumentFormat::name(self : DocumentFormat) -> String {
  match self {
    Json => "content.json"
    Xml => "content.xml"
    Markdown => "markdown"
  }
}

///|
/// A relationship between two topics.
pub struct Relationship {
  id : String
  end1_id : String
  end2_id : String
  title : String
  raw : @json.Json
}

///|
/// A boundary around a range of sibling topics.
pub struct Boundary {
  id : String
  title : String
  range : String
  raw : @json.Json
}

///|
/// A summary node attached to a range of sibling topics.
pub struct Summary {
  id : String
  range : String
  topic_id : String
  raw : @json.Json
}

///|
/// A topic in an XMind sheet. `raw` keeps the original JSON object so unknown
/// fields survive a parse/serialize round trip.
pub struct Topic {
  id : String
  title : String
  notes : String?
  labels : Array[String]
  markers : Array[String]
  href : String?
  children : Array[Topic]
  detached : Array[Topic]
  summary_children : Array[Topic]
  boundaries : Array[Boundary]
  summaries : Array[Summary]
  raw : @json.Json
}

///|
pub struct Sheet {
  id : String
  title : String
  root : Topic
  relationships : Array[Relationship]
  raw : @json.Json
}

///|
pub struct Document {
  sheets : Array[Sheet]
  raw : @json.Json
  format : DocumentFormat
}

///|
pub fn Relationship::id(self : Relationship) -> String {
  self.id
}

///|
pub fn Relationship::end1_id(self : Relationship) -> String {
  self.end1_id
}

///|
pub fn Relationship::end2_id(self : Relationship) -> String {
  self.end2_id
}

///|
pub fn Relationship::title(self : Relationship) -> String {
  self.title
}

///|
pub fn Relationship::raw(self : Relationship) -> @json.Json {
  self.raw
}

///|
pub fn Boundary::id(self : Boundary) -> String {
  self.id
}

///|
pub fn Boundary::title(self : Boundary) -> String {
  self.title
}

///|
pub fn Boundary::range(self : Boundary) -> String {
  self.range
}

///|
pub fn Boundary::raw(self : Boundary) -> @json.Json {
  self.raw
}

///|
pub fn Summary::id(self : Summary) -> String {
  self.id
}

///|
pub fn Summary::range(self : Summary) -> String {
  self.range
}

///|
pub fn Summary::topic_id(self : Summary) -> String {
  self.topic_id
}

///|
pub fn Summary::raw(self : Summary) -> @json.Json {
  self.raw
}

///|
pub fn Topic::id(self : Topic) -> String {
  self.id
}

///|
pub fn Topic::title(self : Topic) -> String {
  self.title
}

///|
pub fn Topic::notes(self : Topic) -> String? {
  self.notes
}

///|
pub fn Topic::labels(self : Topic) -> Array[String] {
  self.labels
}

///|
pub fn Topic::markers(self : Topic) -> Array[String] {
  self.markers
}

///|
pub fn Topic::href(self : Topic) -> String? {
  self.href
}

///|
pub fn Topic::children(self : Topic) -> Array[Topic] {
  self.children
}

///|
pub fn Topic::detached(self : Topic) -> Array[Topic] {
  self.detached
}

///|
pub fn Topic::summary_children(self : Topic) -> Array[Topic] {
  self.summary_children
}

///|
pub fn Topic::boundaries(self : Topic) -> Array[Boundary] {
  self.boundaries
}

///|
pub fn Topic::summaries(self : Topic) -> Array[Summary] {
  self.summaries
}

///|
pub fn Topic::raw(self : Topic) -> @json.Json {
  self.raw
}

///|
pub fn Topic::subtree_count(self : Topic) -> Int32 {
  let mut total = 1
  for child in self.children {
    total = total + child.subtree_count()
  }
  for child in self.detached {
    total = total + child.subtree_count()
  }
  for child in self.summary_children {
    total = total + child.subtree_count()
  }
  total
}

///|
pub fn Topic::max_depth(self : Topic) -> Int32 {
  let mut deepest = 0
  for child in self.children {
    let depth = child.max_depth()
    if depth > deepest {
      deepest = depth
    }
  }
  for child in self.detached {
    let depth = child.max_depth()
    if depth > deepest {
      deepest = depth
    }
  }
  for child in self.summary_children {
    let depth = child.max_depth()
    if depth > deepest {
      deepest = depth
    }
  }
  1 + deepest
}

///|
pub fn Sheet::id(self : Sheet) -> String {
  self.id
}

///|
pub fn Sheet::title(self : Sheet) -> String {
  self.title
}

///|
pub fn Sheet::root(self : Sheet) -> Topic {
  self.root
}

///|
pub fn Sheet::relationships(self : Sheet) -> Array[Relationship] {
  self.relationships
}

///|
pub fn Sheet::raw(self : Sheet) -> @json.Json {
  self.raw
}

///|
pub fn Document::sheets(self : Document) -> Array[Sheet] {
  self.sheets
}

///|
pub fn Document::raw(self : Document) -> @json.Json {
  self.raw
}

///|
pub fn Document::format(self : Document) -> DocumentFormat {
  self.format
}

///|
pub fn Document::topic_count(self : Document) -> Int32 {
  let mut total = 0
  for sheet in self.sheets {
    total = total + sheet.root.subtree_count()
  }
  total
}

///|
pub fn Document::max_depth(self : Document) -> Int32 {
  let mut deepest = 0
  for sheet in self.sheets {
    let depth = sheet.root.max_depth()
    if depth > deepest {
      deepest = depth
    }
  }
  deepest
}

///|
pub fn Document::relationship_count(self : Document) -> Int32 {
  let mut total = 0
  for sheet in self.sheets {
    total = total + sheet.relationships.length()
  }
  total
}

///|
pub fn Document::to_json_string(self : Document) -> String {
  self.raw.stringify()
}

///|
fn field_string(map : Map[String, @json.Json], key : String) -> String {
  match map.get(key) {
    Some(@json.String(value)) => value
    _ => ""
  }
}

///|
fn field_opt_string(map : Map[String, @json.Json], key : String) -> String? {
  match map.get(key) {
    Some(@json.String(value)) => if value == "" { None } else { Some(value) }
    _ => None
  }
}

///|
fn field_array(
  map : Map[String, @json.Json],
  key : String,
) -> Array[@json.Json] {
  match map.get(key) {
    Some(@json.Array(items)) => items
    _ => []
  }
}

///|
fn topic_notes(map : Map[String, @json.Json]) -> String? {
  let notes = match map.get("notes") {
    Some(@json.Object(value)) => value
    _ => return None
  }
  let plain = match notes.get("plain") {
    Some(@json.Object(value)) => value
    _ => return None
  }
  field_opt_string(plain, "content")
}

///|
fn topic_labels(map : Map[String, @json.Json]) -> Array[String] {
  let labels : Array[String] = []
  for item in field_array(map, "labels") {
    match item {
      @json.String(value) => labels.push(value)
      _ => ()
    }
  }
  labels
}

///|
fn topic_markers(map : Map[String, @json.Json]) -> Array[String] {
  let markers : Array[String] = []
  for item in field_array(map, "markers") {
    match item {
      @json.Object(value) =>
        match field_opt_string(value, "markerId") {
          Some(id) => markers.push(id)
          None => ()
        }
      _ => ()
    }
  }
  markers
}

///|
fn parse_relationship(value : @json.Json) -> Result[Relationship, String] {
  let map = match value {
    @json.Object(value) => value
    _ => return Err("relationship is not a JSON object")
  }
  Ok({
    id: field_string(map, "id"),
    end1_id: field_string(map, "end1Id"),
    end2_id: field_string(map, "end2Id"),
    title: field_string(map, "title"),
    raw: value,
  })
}

///|
fn sheet_relationships(
  map : Map[String, @json.Json],
) -> Result[Array[Relationship], String] {
  let parsed : Array[Relationship] = []
  for item in field_array(map, "relationships") {
    match parse_relationship(item) {
      Ok(relationship) => parsed.push(relationship)
      Err(message) => return Err(message)
    }
  }
  Ok(parsed)
}

///|
fn parse_boundary(value : @json.Json) -> Result[Boundary, String] {
  let map = match value {
    @json.Object(value) => value
    _ => return Err("boundary is not a JSON object")
  }
  Ok({
    id: field_string(map, "id"),
    title: field_string(map, "title"),
    range: field_string(map, "range"),
    raw: value,
  })
}

///|
fn topic_boundaries(
  map : Map[String, @json.Json],
) -> Result[Array[Boundary], String] {
  let parsed : Array[Boundary] = []
  for item in field_array(map, "boundaries") {
    match parse_boundary(item) {
      Ok(boundary) => parsed.push(boundary)
      Err(message) => return Err(message)
    }
  }
  Ok(parsed)
}

///|
fn parse_summary(value : @json.Json) -> Result[Summary, String] {
  let map = match value {
    @json.Object(value) => value
    _ => return Err("summary is not a JSON object")
  }
  Ok({
    id: field_string(map, "id"),
    range: field_string(map, "range"),
    topic_id: field_string(map, "topicId"),
    raw: value,
  })
}

///|
fn topic_summaries(
  map : Map[String, @json.Json],
) -> Result[Array[Summary], String] {
  let parsed : Array[Summary] = []
  for item in field_array(map, "summaries") {
    match parse_summary(item) {
      Ok(summary) => parsed.push(summary)
      Err(message) => return Err(message)
    }
  }
  Ok(parsed)
}

///|
/// Hard cap on topic nesting. JSON parsing already has its own nesting limit,
/// but legacy XML is converted to JSON after parsing, so the conversion path
/// needs the same bound to avoid recursive stack overflow.
let max_topic_depth : Int32 = 512

///|
fn topic_children(
  map : Map[String, @json.Json],
  key : String,
  depth : Int32,
) -> Result[Array[Topic], String] {
  let children = match map.get("children") {
    Some(@json.Object(value)) => value
    _ => return Ok([])
  }
  let items = match children.get(key) {
    Some(@json.Array(value)) => value
    _ => return Ok([])
  }
  let parsed : Array[Topic] = []
  for item in items {
    match parse_topic_at(item, depth + 1) {
      Ok(topic) => parsed.push(topic)
      Err(message) => return Err(message)
    }
  }
  Ok(parsed)
}

///|
/// Parse one topic object recursively, starting at depth 1.
pub fn parse_topic(value : @json.Json) -> Result[Topic, String] {
  parse_topic_at(value, 1)
}

///|
fn parse_topic_at(value : @json.Json, depth : Int32) -> Result[Topic, String] {
  if depth > max_topic_depth {
    return Err(
      "topic nesting depth exceeds limit \{max_topic_depth} (found at least \{depth})",
    )
  }
  let map = match value {
    @json.Object(value) => value
    _ => return Err("topic is not a JSON object")
  }
  let children = match topic_children(map, "attached", depth) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let detached = match topic_children(map, "detached", depth) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let summary_children = match topic_children(map, "summary", depth) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let boundaries = match topic_boundaries(map) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let summaries = match topic_summaries(map) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  Ok({
    id: field_string(map, "id"),
    title: field_string(map, "title"),
    notes: topic_notes(map),
    labels: topic_labels(map),
    markers: topic_markers(map),
    href: field_opt_string(map, "href"),
    children,
    detached,
    summary_children,
    boundaries,
    summaries,
    raw: value,
  })
}

///|
/// Parse one sheet object. `rootTopic` is required.
pub fn parse_sheet(value : @json.Json) -> Result[Sheet, String] {
  let map = match value {
    @json.Object(value) => value
    _ => return Err("sheet is not a JSON object")
  }
  let root_value = match map.get("rootTopic") {
    Some(value) => value
    None => return Err("sheet is missing rootTopic")
  }
  let root = match parse_topic(root_value) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let relationships = match sheet_relationships(map) {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  Ok({
    id: field_string(map, "id"),
    title: field_string(map, "title"),
    root,
    relationships,
    raw: value,
  })
}

///|
/// Build a document from a parsed JSON value. `Xml` documents use a JSON
/// projection produced by the legacy XML adapter, so both formats share one
/// tree model.
pub fn document_from_json_value(
  value : @json.Json,
  format : DocumentFormat,
) -> Result[Document, String] {
  let items = match value {
    @json.Array(items) => items
    _ => return Err("content must be a JSON array of sheets")
  }
  if items.length() == 0 {
    return Err("content contains no sheets")
  }
  let sheets : Array[Sheet] = []
  for item in items {
    match parse_sheet(item) {
      Ok(sheet) => sheets.push(sheet)
      Err(message) => return Err(message)
    }
  }
  Ok({ sheets, raw: value, format, })
}

///|
/// Parse a modern `.xmind` `content.json` document: an array of sheets.
pub fn parse_document(text : String) -> Result[Document, String] {
  let value = @json.parse(
    text,
    preserve_number_repr=true,
    reject_duplicate_keys=true,
  ) catch {
    error => return Err("invalid content.json: " + error.to_string())
  }
  document_from_json_value(value, Json)
}
