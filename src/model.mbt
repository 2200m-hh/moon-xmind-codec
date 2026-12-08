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
  raw : @json.Json
}

///|
pub struct Sheet {
  id : String
  title : String
  root : Topic
  raw : @json.Json
}

///|
pub struct Document {
  sheets : Array[Sheet]
  raw : @json.Json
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
    Some(@json.String(value)) => Some(value)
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
fn topic_children(
  map : Map[String, @json.Json],
  key : String,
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
    match parse_topic(item) {
      Ok(topic) => parsed.push(topic)
      Err(message) => return Err(message)
    }
  }
  Ok(parsed)
}

///|
/// Parse one topic object recursively.
pub fn parse_topic(value : @json.Json) -> Result[Topic, String] {
  let map = match value {
    @json.Object(value) => value
    _ => return Err("topic is not a JSON object")
  }
  let children = match topic_children(map, "attached") {
    Ok(value) => value
    Err(message) => return Err(message)
  }
  let detached = match topic_children(map, "detached") {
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
  Ok({
    id: field_string(map, "id"),
    title: field_string(map, "title"),
    root,
    raw: value,
  })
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
  let items = match value {
    @json.Array(items) => items
    _ => return Err("content.json must be a JSON array of sheets")
  }
  if items.length() == 0 {
    return Err("content.json contains no sheets")
  }
  let sheets : Array[Sheet] = []
  for item in items {
    match parse_sheet(item) {
      Ok(sheet) => sheets.push(sheet)
      Err(message) => return Err(message)
    }
  }
  Ok({ sheets, raw: value, })
}
