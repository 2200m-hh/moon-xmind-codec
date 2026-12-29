// Immutable constructors and editing helpers for building or editing a
// `Document` in pure MoonBit without starting from an existing archive.
//
// All `with_*` / `add_*` helpers return a new value and keep `raw` synchronized
// with the updated model fields (preserving unknown fields already in `raw`),
// so `to_markdown`, `diff_documents` and `to_xmind_bytes` all see the same tree.

///|
fn new_topic_raw(
  id : String,
  title : String,
  notes : String?,
  labels : Array[String],
  markers : Array[String],
  href : String?,
) -> @json.Json {
  let map : Map[String, @json.Json] = Map([])
  if id != "" {
    map.set("id", @json.Json::string(id))
  }
  map.set("title", @json.Json::string(title))
  match notes {
    Some(text) if text != "" =>
      map.set(
        "notes",
        @json.Json::object(
          Map([
            (
              "plain",
              @json.Json::object(Map([("content", @json.Json::string(text))])),
            ),
          ]),
        ),
      )
    _ => ()
  }
  match href {
    Some(value) if value != "" => map.set("href", @json.Json::string(value))
    _ => ()
  }
  if labels.length() > 0 {
    map.set("labels", json_string_array(labels))
  }
  if markers.length() > 0 {
    let items : Array[@json.Json] = []
    for marker in markers {
      items.push(
        @json.Json::object(Map([("markerId", @json.Json::string(marker))])),
      )
    }
    map.set("markers", @json.Json::array(items))
  }
  @json.Json::object(map)
}

///|
fn rebuild_topic_raw(topic : Topic) -> @json.Json {
  topic_to_content_value(topic, "topic:\{topic.id()}:\{topic.title()}", 1)
}

///|
/// Create a new topic with the given title, an optional id and empty children.
pub fn new_topic(title : String, id~ : String = "") -> Topic {
  {
    id,
    title,
    notes: None,
    labels: [],
    markers: [],
    href: None,
    children: [],
    detached: [],
    summary_children: [],
    boundaries: [],
    summaries: [],
    raw: new_topic_raw(id, title, None, [], [], None),
  }
}

///|
/// Return a copy of this topic with `title` replaced.
pub fn Topic::with_title(self : Topic, title : String) -> Topic {
  let next = { ..self, title, }
  { ..next, raw: rebuild_topic_raw(next), }
}

///|
/// Return a copy of this topic with `id` replaced.
pub fn Topic::with_id(self : Topic, id : String) -> Topic {
  let next = { ..self, id, }
  { ..next, raw: rebuild_topic_raw(next), }
}

///|
/// Return a copy of this topic with plain-text `notes` set (empty clears notes).
///
/// Clearing notes must also remove a raw rich-notes payload (`realHTML`,
/// `html`, `ops`, or a plain object without text); otherwise the writer's
/// fidelity fallback would keep the old notes because `Topic::notes()` is
/// `None` for rich-only notes.
pub fn Topic::with_notes(self : Topic, notes : String) -> Topic {
  let next = { ..self, notes: if notes == "" { None } else { Some(notes) }, }
  let raw = rebuild_topic_raw(next)
  if notes == "" {
    let cleaned = match raw {
      @json.Object(_) => {
        let map = json_object_copy(raw)
        map.remove("notes")
        @json.Json::object(map)
      }
      _ => raw
    }
    { ..next, raw: cleaned, }
  } else {
    { ..next, raw, }
  }
}

///|
/// Return a copy of this topic with hyperlink `href` set (empty clears href).
pub fn Topic::with_href(self : Topic, href : String) -> Topic {
  let next = { ..self, href: if href == "" { None } else { Some(href) }, }
  { ..next, raw: rebuild_topic_raw(next), }
}

///|
/// Return a copy of this topic with `labels` replaced.
pub fn Topic::with_labels(self : Topic, labels : Array[String]) -> Topic {
  let next = { ..self, labels: labels.copy(), }
  { ..next, raw: rebuild_topic_raw(next), }
}

///|
/// Return a copy of this topic with marker ids `markers` replaced.
pub fn Topic::with_markers(self : Topic, markers : Array[String]) -> Topic {
  let next = { ..self, markers: markers.copy(), }
  { ..next, raw: rebuild_topic_raw(next), }
}

///|
/// Return a copy of this topic with `child` appended to `attached` children.
pub fn Topic::add_child(self : Topic, child : Topic) -> Topic {
  let children = self.children.copy()
  children.push(child)
  let next = { ..self, children, }
  { ..next, raw: rebuild_topic_raw(next), }
}

///|
/// Return a copy of this topic with `topic` appended to `detached` children.
pub fn Topic::add_detached(self : Topic, topic : Topic) -> Topic {
  let detached = self.detached.copy()
  detached.push(topic)
  let next = { ..self, detached, }
  { ..next, raw: rebuild_topic_raw(next), }
}

///|
/// Return a copy of this topic with `topic` appended to `summary` children.
pub fn Topic::add_summary_child(self : Topic, topic : Topic) -> Topic {
  let summary_children = self.summary_children.copy()
  summary_children.push(topic)
  let next = { ..self, summary_children, }
  { ..next, raw: rebuild_topic_raw(next), }
}

///|
/// Return a copy of this topic with a boundary appended.
pub fn Topic::add_boundary(
  self : Topic,
  range : String,
  title : String,
  id~ : String = "",
) -> Topic {
  let boundary : Boundary = {
    id,
    title,
    range,
    raw: @json.Json::object(
      Map([
        ("id", @json.Json::string(id)),
        ("title", @json.Json::string(title)),
        ("range", @json.Json::string(range)),
      ]),
    ),
  }
  let boundaries = self.boundaries.copy()
  boundaries.push(boundary)
  let next = { ..self, boundaries, }
  { ..next, raw: rebuild_topic_raw(next), }
}

///|
/// Return a copy of this topic with a summary entry appended. `topic_id` should
/// reference the id of a summary child topic created with `add_summary_child`.
pub fn Topic::add_summary(
  self : Topic,
  range : String,
  topic_id : String,
  id~ : String = "",
) -> Topic {
  let summary : Summary = {
    id,
    range,
    topic_id,
    raw: @json.Json::object(
      Map([
        ("id", @json.Json::string(id)),
        ("range", @json.Json::string(range)),
        ("topicId", @json.Json::string(topic_id)),
      ]),
    ),
  }
  let summaries = self.summaries.copy()
  summaries.push(summary)
  let next = { ..self, summaries, }
  { ..next, raw: rebuild_topic_raw(next), }
}

///|
/// Create a new sheet with `title` and `root` root topic.
pub fn new_sheet(title : String, root : Topic, id~ : String = "") -> Sheet {
  let raw = @json.Json::object(
    Map([
      ("id", @json.Json::string(id)),
      ("title", @json.Json::string(title)),
      ("rootTopic", rebuild_topic_raw(root)),
    ]),
  )
  { id, title, root, relationships: [], raw, }
}

///|
fn rebuild_sheet_raw(sheet : Sheet) -> @json.Json {
  let map = json_object_copy(sheet.raw)
  if sheet.id != "" {
    map.set("id", @json.Json::string(sheet.id))
  }
  map.set("title", @json.Json::string(sheet.title))
  map.set("rootTopic", rebuild_topic_raw(sheet.root))
  if sheet.relationships.length() > 0 {
    let rels : Array[@json.Json] = []
    for i = 0; i < sheet.relationships.length(); i = i + 1 {
      rels.push(
        relationship_to_content_value(sheet.relationships[i], "rel:\{i}"),
      )
    }
    map.set("relationships", @json.Json::array(rels))
  } else {
    map.remove("relationships")
  }
  @json.Json::object(map)
}

///|
/// Return a copy of this sheet with `title` replaced.
pub fn Sheet::with_title(self : Sheet, title : String) -> Sheet {
  let next = { ..self, title, }
  { ..next, raw: rebuild_sheet_raw(next), }
}

///|
/// Return a copy of this sheet with `root` root topic replaced.
pub fn Sheet::with_root(self : Sheet, root : Topic) -> Sheet {
  let next = { ..self, root, }
  { ..next, raw: rebuild_sheet_raw(next), }
}

///|
/// Return a copy of this sheet with a relationship appended between `end1_id`
/// and `end2_id` (topic ids).
pub fn Sheet::add_relationship(
  self : Sheet,
  end1_id : String,
  end2_id : String,
  title : String,
  id~ : String = "",
) -> Sheet {
  let rel : Relationship = {
    id,
    end1_id,
    end2_id,
    title,
    raw: @json.Json::object(
      Map([
        ("id", @json.Json::string(id)),
        ("end1Id", @json.Json::string(end1_id)),
        ("end2Id", @json.Json::string(end2_id)),
        ("title", @json.Json::string(title)),
      ]),
    ),
  }
  let relationships = self.relationships.copy()
  relationships.push(rel)
  let next = { ..self, relationships, }
  { ..next, raw: rebuild_sheet_raw(next), }
}

///|
/// Assemble a `Document` from one or more sheets, ready for `to_xmind_bytes`,
/// `to_markdown` or `diff_documents`.
pub fn new_document(sheets : Array[Sheet]) -> Document {
  {
    sheets: sheets.copy(),
    raw: sheets_to_content_value(sheets),
    format: Markdown,
  }
}
