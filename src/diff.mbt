///|
/// A deterministic, line-oriented structural diff between two documents.
pub struct DiffReport {
  changes : Array[String]
}

///|
pub fn DiffReport::changes(self : DiffReport) -> Array[String] {
  self.changes
}

///|
pub fn DiffReport::count(self : DiffReport) -> Int32 {
  self.changes.length()
}

///|
pub fn DiffReport::to_string(self : DiffReport) -> String {
  if self.changes.length() == 0 {
    "diff: identical"
  } else {
    let mut out = "diff: \{self.changes.length()} change(s)"
    for line in self.changes {
      out = out + "\n" + line
    }
    out
  }
}

///|
fn diff_key(id : String, title : String) -> String {
  if id != "" {
    "id:" + id
  } else {
    "title:" + title
  }
}

///|
fn sheet_key(sheet : Sheet) -> String {
  diff_key(sheet.id(), sheet.title())
}

///|
fn topic_key(topic : Topic) -> String {
  diff_key(topic.id(), topic.title())
}

///|
fn display_title(topic : Topic) -> String {
  if topic.title() == "" {
    "(untitled)"
  } else {
    topic.title()
  }
}

///|
fn join_path(parent : String, child : String) -> String {
  if parent == "" {
    child
  } else if child == "" {
    parent
  } else {
    parent + " / " + child
  }
}

///|
fn option_text(value : String?) -> String {
  match value {
    Some(text) => "[" + text + "]"
    None => "(none)"
  }
}

///|
fn list_text(values : Array[String]) -> String {
  if values.length() == 0 {
    "(none)"
  } else {
    values.join(", ")
  }
}

///|
fn boundary_text(topic : Topic) -> String {
  let values : Array[String] = []
  for boundary in topic.boundaries() {
    values.push(boundary.id() + ":" + boundary.range())
  }
  list_text(values)
}

///|
fn summary_text(topic : Topic) -> String {
  let values : Array[String] = []
  for summary in topic.summaries() {
    values.push(summary.id() + ":" + summary.range())
  }
  list_text(values)
}

///|
fn emit_change(lines : Array[String], line : String) -> Unit {
  lines.push(line)
}

///|
fn diff_field(
  lines : Array[String],
  path : String,
  field : String,
  left : String,
  right : String,
) -> Unit {
  if left != right {
    emit_change(lines, "~ topic \{path} \{field}: \{left} -> \{right}")
  }
}

///|
fn diff_topic_children(
  left : Array[Topic],
  right : Array[Topic],
  parent_path : String,
  section : String,
  lines : Array[String],
) -> Unit {
  // Disambiguate repeated keys by occurrence index. `diff_key` reduces an
  // identified topic to "id:<id>", so two topics sharing an id would
  // otherwise collide in the map: the last one overwrites the first and the
  // boolean "matched" set cannot tell two left topics apart. Indexing each
  // occurrence keeps alignment stable by document order.
  let right_map : Map[String, Topic] = Map([])
  let right_keys : Array[String] = []
  let right_seen : Map[String, Int32] = Map([])
  for topic in right {
    let base = topic_key(topic)
    let index = match right_seen.get(base) {
      Some(n) => n
      None => 0
    }
    right_seen.set(base, index + 1)
    let key = base + "#" + index.to_string()
    right_map.set(key, topic)
    right_keys.push(key)
  }
  let matched : Map[String, Bool] = Map([])
  let left_seen : Map[String, Int32] = Map([])
  for topic in left {
    let base = topic_key(topic)
    let index = match left_seen.get(base) {
      Some(n) => n
      None => 0
    }
    left_seen.set(base, index + 1)
    let key = base + "#" + index.to_string()
    let path = join_path(parent_path, display_title(topic))
    match right_map.get(key) {
      Some(other) => {
        matched.set(key, true)
        diff_topic(topic, other, parent_path, lines)
      }
      None => emit_change(lines, "- topic \{path}\{section}")
    }
  }
  for index = 0; index < right.length(); index = index + 1 {
    if !matched.contains(right_keys[index]) {
      let topic = right[index]
      emit_change(
        lines,
        "+ topic \{join_path(parent_path, display_title(topic))}\{section}",
      )
    }
  }
}

///|
fn diff_topic(
  left : Topic,
  right : Topic,
  parent_path : String,
  lines : Array[String],
) -> Unit {
  let path = join_path(parent_path, display_title(left))
  if left.title() != right.title() {
    emit_change(
      lines,
      "~ topic \{path} title: \{left.title()} -> \{right.title()}",
    )
  }
  diff_field(
    lines,
    path,
    "notes",
    option_text(left.notes()),
    option_text(right.notes()),
  )
  diff_field(
    lines,
    path,
    "labels",
    list_text(left.labels()),
    list_text(right.labels()),
  )
  diff_field(
    lines,
    path,
    "markers",
    list_text(left.markers()),
    list_text(right.markers()),
  )
  diff_field(
    lines,
    path,
    "href",
    option_text(left.href()),
    option_text(right.href()),
  )
  diff_field(
    lines,
    path,
    "boundaries",
    boundary_text(left),
    boundary_text(right),
  )
  diff_field(lines, path, "summaries", summary_text(left), summary_text(right))
  diff_topic_children(left.children(), right.children(), path, "", lines)
  diff_topic_children(
    left.detached(),
    right.detached(),
    path,
    " [detached]",
    lines,
  )
  diff_topic_children(
    left.summary_children(),
    right.summary_children(),
    path,
    " [summary]",
    lines,
  )
}

///|
fn relationship_key(relationship : Relationship) -> String {
  diff_key(relationship.id(), relationship.title())
}

///|
fn diff_relationships(
  left : Sheet,
  right : Sheet,
  lines : Array[String],
) -> Unit {
  let right_map : Map[String, Relationship] = Map([])
  for relationship in right.relationships() {
    right_map.set(relationship_key(relationship), relationship)
  }
  let matched : Map[String, Bool] = Map([])
  for relationship in left.relationships() {
    let key = relationship_key(relationship)
    let label = if relationship.id() == "" {
      relationship.title()
    } else {
      relationship.id()
    }
    match right_map.get(key) {
      Some(other) => {
        matched.set(key, true)
        if relationship.title() != other.title() {
          emit_change(
            lines,
            "~ relationship \{label} title: \{relationship.title()} -> \{other.title()}",
          )
        }
        if relationship.end1_id() != other.end1_id() {
          emit_change(
            lines,
            "~ relationship \{label} end1: \{relationship.end1_id()} -> \{other.end1_id()}",
          )
        }
        if relationship.end2_id() != other.end2_id() {
          emit_change(
            lines,
            "~ relationship \{label} end2: \{relationship.end2_id()} -> \{other.end2_id()}",
          )
        }
      }
      None => emit_change(lines, "- relationship \{label}")
    }
  }
  for relationship in right.relationships() {
    if !matched.contains(relationship_key(relationship)) {
      let label = if relationship.id() == "" {
        relationship.title()
      } else {
        relationship.id()
      }
      emit_change(lines, "+ relationship \{label}")
    }
  }
}

///|
fn diff_sheet(left : Sheet, right : Sheet, lines : Array[String]) -> Unit {
  if left.title() != right.title() {
    emit_change(
      lines,
      "~ sheet \{left.title()} title: \{left.title()} -> \{right.title()}",
    )
  }
  diff_topic(left.root(), right.root(), left.title(), lines)
  diff_relationships(left, right, lines)
}

///|
/// Compare two documents by stable topic/relationship IDs (falling back to
/// titles when an ID is absent). The result is deterministic for a given pair.
pub fn diff_documents(left : Document, right : Document) -> DiffReport {
  let lines : Array[String] = []
  let right_sheets : Map[String, Sheet] = Map([])
  for sheet in right.sheets() {
    right_sheets.set(sheet_key(sheet), sheet)
  }
  let matched : Map[String, Bool] = Map([])
  for sheet in left.sheets() {
    let key = sheet_key(sheet)
    match right_sheets.get(key) {
      Some(other) => {
        matched.set(key, true)
        diff_sheet(sheet, other, lines)
      }
      None => emit_change(lines, "- sheet \{sheet.title()}")
    }
  }
  for sheet in right.sheets() {
    if !matched.contains(sheet_key(sheet)) {
      emit_change(lines, "+ sheet \{sheet.title()}")
    }
  }
  { changes: lines, }
}
