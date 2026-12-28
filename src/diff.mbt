///|
/// One machine-readable difference entry. `kind` is `add`, `remove` or
/// `change`; `entity` is `sheet`, `topic`, `relationship`, `boundary` or
/// `summary`. `field` names the changed field (e.g. `title`, `raw.style`,
/// `notes.realHTML.content`, `boundaries.b1.range`).
pub struct DiffChange {
  kind : String
  entity : String
  sheet : String
  topic_id : String
  path : String
  field : String
  before : String
  after : String
}

///|
pub fn DiffChange::kind(self : DiffChange) -> String {
  self.kind
}

///|
pub fn DiffChange::entity(self : DiffChange) -> String {
  self.entity
}

///|
pub fn DiffChange::sheet(self : DiffChange) -> String {
  self.sheet
}

///|
pub fn DiffChange::topic_id(self : DiffChange) -> String {
  self.topic_id
}

///|
pub fn DiffChange::path(self : DiffChange) -> String {
  self.path
}

///|
pub fn DiffChange::field(self : DiffChange) -> String {
  self.field
}

///|
pub fn DiffChange::before(self : DiffChange) -> String {
  self.before
}

///|
pub fn DiffChange::after(self : DiffChange) -> String {
  self.after
}

///|
pub fn DiffChange::to_json(self : DiffChange) -> @json.Json {
  @json.Json::object(
    Map([
      ("kind", @json.to_json(self.kind)),
      ("entity", @json.to_json(self.entity)),
      ("sheet", @json.to_json(self.sheet)),
      ("topicId", @json.to_json(self.topic_id)),
      ("path", @json.to_json(self.path)),
      ("field", @json.to_json(self.field)),
      ("before", @json.to_json(self.before)),
      ("after", @json.to_json(self.after)),
    ]),
  )
}

///|
/// A deterministic structural diff between two documents. `changes()` keeps
/// the historical one-line-per-change view; `entries()` exposes the same
/// differences as typed records and `to_json_string()` is the stable wire form.
pub struct DiffReport {
  changes : Array[String]
  entries : Array[DiffChange]
}

///|
pub fn DiffReport::changes(self : DiffReport) -> Array[String] {
  self.changes
}

///|
pub fn DiffReport::entries(self : DiffReport) -> Array[DiffChange] {
  self.entries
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
pub fn DiffReport::to_json(self : DiffReport) -> @json.Json {
  let items : Array[@json.Json] = []
  for entry in self.entries {
    items.push(entry.to_json())
  }
  @json.Json::object(
    Map([
      ("identical", @json.to_json(self.changes.length() == 0)),
      ("count", @json.to_json(self.changes.length())),
      ("changes", @json.Json::array(items)),
    ]),
  )
}

///|
pub fn DiffReport::to_json_string(self : DiffReport) -> String {
  self.to_json().stringify()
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
fn compact_json_text(value : @json.Json) -> String {
  canonical_json(value) catch {
    _ => value.stringify()
  }
}

///|
fn diff_truncate(value : String, limit : Int32) -> String {
  let chars : Array[Char] = []
  for ch in value {
    chars.push(ch)
  }
  if chars.length() <= limit {
    return value
  }
  let sb = StringBuilder()
  for i = 0; i < limit; i = i + 1 {
    sb.write_char(chars[i])
  }
  sb.write_string("…")
  sb.to_string()
}

///|
fn push_diff(
  entries : Array[DiffChange],
  lines : Array[String],
  kind : String,
  entity : String,
  sheet : String,
  topic_id : String,
  path : String,
  field : String,
  before : String,
  after : String,
  line : String,
) -> Unit {
  entries.push({ kind, entity, sheet, topic_id, path, field, before, after, })
  lines.push(line)
}

///|
fn same_strings(left : Array[String], right : Array[String]) -> Bool {
  if left.length() != right.length() {
    return false
  }
  for i = 0; i < left.length(); i = i + 1 {
    if left[i] != right[i] {
      return false
    }
  }
  true
}

///|
fn ensure_prefix(prefix : String, key : String) -> String {
  if prefix == "" {
    key
  } else {
    prefix + "." + key
  }
}

///|
/// Recursively compare two residual JSON values (fields not modeled by the
/// typed tree). Object keys are walked in UTF-16 order so output is stable;
/// arrays and scalars are compared as canonical JSON values.
fn diff_residual_json(
  entries : Array[DiffChange],
  lines : Array[String],
  sheet : String,
  entity : String,
  topic_id : String,
  path : String,
  field_prefix : String,
  left : @json.Json?,
  right : @json.Json?,
) -> Unit {
  let left_text = match left {
    Some(value) => compact_json_text(value)
    None => "(none)"
  }
  let right_text = match right {
    Some(value) => compact_json_text(value)
    None => "(none)"
  }
  if left_text == right_text {
    return
  }
  let both_objects : (Map[String, @json.Json], Map[String, @json.Json])? = match
    left {
    Some(@json.Object(lmap)) =>
      match right {
        Some(@json.Object(rmap)) => Some((lmap, rmap))
        _ => None
      }
    _ => None
  }
  match both_objects {
    Some((lmap, rmap)) => {
      let keys : Array[String] = []
      let seen : Map[String, Bool] = Map([])
      for key, _ in lmap {
        if seen.get(key) is None {
          seen.set(key, true)
          keys.push(key)
        }
      }
      for key, _ in rmap {
        if seen.get(key) is None {
          seen.set(key, true)
          keys.push(key)
        }
      }
      keys.sort_by(fn(a, b) { compare_utf16(a, b) })
      for key in keys {
        diff_residual_json(
          entries,
          lines,
          sheet,
          entity,
          topic_id,
          path,
          ensure_prefix(field_prefix, key),
          lmap.get(key),
          rmap.get(key),
        )
      }
    }
    None => {
      let before_display = diff_truncate(left_text, 160)
      let after_display = diff_truncate(right_text, 160)
      push_diff(
        entries,
        lines,
        "change",
        entity,
        sheet,
        topic_id,
        path,
        field_prefix,
        left_text,
        right_text,
        "~ \{entity} \{path} \{field_prefix}: \{before_display} -> \{after_display}",
      )
    }
  }
}

///|
fn object_without_keys(
  map : Map[String, @json.Json],
  excluded : Array[String],
) -> @json.Json? {
  let out : Map[String, @json.Json] = Map([])
  for key, value in map {
    if !excluded.contains(key) {
      out.set(key, value)
    }
  }
  if out.is_empty() {
    None
  } else {
    Some(@json.Json::object(out))
  }
}

///|
fn sheet_residual(sheet : Sheet) -> @json.Json? {
  match sheet.raw() {
    @json.Object(map) =>
      object_without_keys(map, ["id", "title", "rootTopic", "relationships"])
    _ => None
  }
}

///|
fn is_topic_managed_key(key : String) -> Bool {
  key == "id" ||
  key == "title" ||
  key == "notes" ||
  key == "href" ||
  key == "labels" ||
  key == "markers" ||
  key == "boundaries" ||
  key == "summaries" ||
  key == "children"
}

///|
fn topic_residual(topic : Topic) -> @json.Json? {
  match topic.raw() {
    @json.Object(map) => {
      let out : Map[String, @json.Json] = Map([])
      for key, value in map {
        if key == "children" {
          // Writer preserves unknown keys inside `children` while rebuilding
          // the known attached/detached/summary lists.
          match value {
            @json.Object(children_map) => {
              let extra : Map[String, @json.Json] = Map([])
              for ck, cv in children_map {
                if ck != "attached" && ck != "detached" && ck != "summary" {
                  extra.set(ck, cv)
                }
              }
              if !extra.is_empty() {
                out.set("children", @json.Json::object(extra))
              }
            }
            _ => ()
          }
        } else if !is_topic_managed_key(key) {
          out.set(key, value)
        }
      }
      if out.is_empty() {
        None
      } else {
        Some(@json.Json::object(out))
      }
    }
    _ => None
  }
}

///|
/// Extra rich-note fields (`realHTML`, `html`, `ops`, extra `plain` keys) that
/// the writer preserves verbatim while the plain note text is unchanged.
fn notes_residual(topic : Topic) -> @json.Json? {
  match topic.notes() {
    None => None
    Some(text) =>
      match topic.raw() {
        @json.Object(map) =>
          match map.get("notes") {
            Some(@json.Object(note_map)) =>
              match note_map.get("plain") {
                Some(@json.Object(plain)) =>
                  match plain.get("content") {
                    Some(@json.String(previous)) =>
                      if previous == text {
                        let note_out : Map[String, @json.Json] = Map([])
                        for key, value in note_map {
                          if key == "plain" {
                            let plain_out : Map[String, @json.Json] = Map([])
                            for pk, pv in plain {
                              if pk != "content" {
                                plain_out.set(pk, pv)
                              }
                            }
                            if !plain_out.is_empty() {
                              note_out.set(
                                "plain",
                                @json.Json::object(plain_out),
                              )
                            }
                          } else {
                            note_out.set(key, value)
                          }
                        }
                        if note_out.is_empty() {
                          None
                        } else {
                          Some(@json.Json::object(note_out))
                        }
                      } else {
                        None
                      }
                    _ => None
                  }
                _ => None
              }
            _ => None
          }
        _ => None
      }
  }
}

///|
/// Extra attributes attached to markers, aligned with the writer's pairing:
/// raw marker objects are reused by `markerId`, not by array index.
fn marker_attrs_residual(topic : Topic) -> @json.Json? {
  let markers = topic.markers()
  if markers.length() == 0 {
    return None
  }
  let raw_items = match topic.raw() {
    @json.Object(map) =>
      match map.get("markers") {
        Some(@json.Array(items)) => items
        _ => []
      }
    _ => []
  }
  let used : Map[Int32, Bool] = Map([])
  let extras : Array[@json.Json] = []
  let mut any_extra = false
  for marker_id in markers {
    let mut found = -1
    for i = 0; i < raw_items.length(); i = i + 1 {
      if found < 0 && used.get(i) is None {
        match raw_marker_id(raw_items[i]) {
          Some(existing) => if existing == marker_id { found = i }
          None => ()
        }
      }
    }
    let extra : Map[String, @json.Json] = Map([])
    if found >= 0 {
      used.set(found, true)
      match raw_items[found] {
        @json.Object(map) =>
          for key, value in map {
            if key != "markerId" {
              extra.set(key, value)
              any_extra = true
            }
          }
        _ => ()
      }
    }
    extras.push(@json.Json::object(extra))
  }
  if any_extra {
    Some(@json.Json::array(extras))
  } else {
    None
  }
}

///|
fn boundary_residual(boundary : Boundary) -> @json.Json? {
  match boundary.raw() {
    @json.Object(map) => object_without_keys(map, ["id", "title", "range"])
    _ => None
  }
}

///|
fn summary_residual(summary : Summary) -> @json.Json? {
  match summary.raw() {
    @json.Object(map) => object_without_keys(map, ["id", "range", "topicId"])
    _ => None
  }
}

///|
fn relationship_residual(relationship : Relationship) -> @json.Json? {
  match relationship.raw() {
    @json.Object(map) =>
      object_without_keys(map, ["id", "end1Id", "end2Id", "title"])
    _ => None
  }
}

///|
/// Pair every element with an occurrence-indexed key. `diff_key` reduces an
/// identified item to "id:<id>", so two items sharing an id would otherwise
/// collide in a map: the last one overwrites the first and a boolean
/// "matched" set cannot tell two left items apart. Appending the occurrence
/// index keeps alignment stable by document order.
fn[T] indexed_keys(
  items : Array[T],
  key_of : (T) -> String,
) -> (Array[String], Map[String, T]) {
  let keys : Array[String] = []
  let table : Map[String, T] = Map([])
  let seen : Map[String, Int32] = Map([])
  for item in items {
    let base = key_of(item)
    let index = match seen.get(base) {
      Some(n) => n
      None => 0
    }
    seen.set(base, index + 1)
    let key = base + "#" + index.to_string()
    keys.push(key)
    table.set(key, item)
  }
  (keys, table)
}

///|
fn diff_topic_field(
  entries : Array[DiffChange],
  lines : Array[String],
  sheet : String,
  topic_id : String,
  path : String,
  field : String,
  left : String,
  right : String,
) -> Unit {
  if left != right {
    push_diff(
      entries,
      lines,
      "change",
      "topic",
      sheet,
      topic_id,
      path,
      field,
      left,
      right,
      "~ topic \{path} \{field}: \{left} -> \{right}",
    )
  }
}

///|
fn common_keys(
  keys : Array[String],
  matched : Map[String, Bool],
) -> Array[String] {
  let common : Array[String] = []
  for key in keys {
    if matched.get(key) is Some(_) {
      common.push(key)
    }
  }
  common
}

///|
fn topic_names_for_keys(
  keys : Array[String],
  table : Map[String, Topic],
) -> Array[String] {
  let names : Array[String] = []
  for key in keys {
    match table.get(key) {
      Some(topic) => names.push(display_title(topic))
      None => ()
    }
  }
  names
}

///|
fn diff_topic_children(
  entries : Array[DiffChange],
  lines : Array[String],
  sheet : String,
  left : Array[Topic],
  right : Array[Topic],
  parent_path : String,
  parent_id : String,
  section : String,
  order_field : String,
) -> Unit {
  let (right_keys, right_map) = indexed_keys(right, topic_key)
  let (left_keys, left_map) = indexed_keys(left, topic_key)
  let matched : Map[String, Bool] = Map([])
  for index = 0; index < left.length(); index = index + 1 {
    let topic = left[index]
    let key = left_keys[index]
    let path = join_path(parent_path, display_title(topic))
    match right_map.get(key) {
      Some(other) => {
        matched.set(key, true)
        diff_topic(entries, lines, sheet, topic, other, parent_path)
      }
      None => {
        let topic_id = topic.id()
        push_diff(
          entries,
          lines,
          "remove",
          "topic",
          sheet,
          topic_id,
          path,
          "",
          display_title(topic),
          "",
          "- topic \{path}\{section}",
        )
      }
    }
  }
  for index = 0; index < right.length(); index = index + 1 {
    if matched.get(right_keys[index]) is None {
      let topic = right[index]
      let path = join_path(parent_path, display_title(topic))
      push_diff(
        entries,
        lines,
        "add",
        "topic",
        sheet,
        topic.id(),
        path,
        "",
        "",
        display_title(topic),
        "+ topic \{path}\{section}",
      )
    }
  }
  // Detect sibling reordering among matched topics. Compare identity keys (not
  // display titles) so a pure title edit is not misreported as a reorder.
  let left_common = common_keys(left_keys, matched)
  let right_common = common_keys(right_keys, matched)
  if !same_strings(left_common, right_common) {
    let before = "[" +
      topic_names_for_keys(left_common, left_map).join(", ") +
      "]"
    let after = "[" +
      topic_names_for_keys(right_common, right_map).join(", ") +
      "]"
    push_diff(
      entries,
      lines,
      "change",
      "topic",
      sheet,
      parent_id,
      parent_path,
      order_field,
      before,
      after,
      "~ topic \{parent_path} \{order_field}: \{before} -> \{after}",
    )
  }
}

///|
fn boundary_key(boundary : Boundary) -> String {
  if boundary.id() != "" {
    "id:" + boundary.id()
  } else {
    "range:" + boundary.range() + "|title:" + boundary.title()
  }
}

///|
fn boundary_label(boundary : Boundary) -> String {
  if boundary.id() != "" {
    boundary.id()
  } else {
    "（无 id）"
  }
}

///|
fn diff_boundaries(
  entries : Array[DiffChange],
  lines : Array[String],
  sheet : String,
  topic : Topic,
  path : String,
  left : Array[Boundary],
  right : Array[Boundary],
) -> Unit {
  let (right_keys, right_map) = indexed_keys(right, boundary_key)
  let (left_keys, left_map) = indexed_keys(left, boundary_key)
  let matched : Map[String, Bool] = Map([])
  for index = 0; index < left.length(); index = index + 1 {
    let before_item = left[index]
    let key = left_keys[index]
    match right_map.get(key) {
      Some(after_item) => {
        matched.set(key, true)
        let label = boundary_label(before_item)
        let prefix = "boundaries.\{label}"
        if before_item.title() != after_item.title() {
          let b = before_item.title()
          let a = after_item.title()
          push_diff(
            entries,
            lines,
            "change",
            "boundary",
            sheet,
            topic.id(),
            path,
            prefix + ".title",
            b,
            a,
            "~ topic \{path} boundary \{label} title: \{b} -> \{a}",
          )
        }
        if before_item.range() != after_item.range() {
          let b = before_item.range()
          let a = after_item.range()
          push_diff(
            entries,
            lines,
            "change",
            "boundary",
            sheet,
            topic.id(),
            path,
            prefix + ".range",
            b,
            a,
            "~ topic \{path} boundary \{label} range: \{b} -> \{a}",
          )
        }
        diff_residual_json(
          entries,
          lines,
          sheet,
          "boundary",
          topic.id(),
          path,
          prefix + ".raw",
          boundary_residual(before_item),
          boundary_residual(after_item),
        )
      }
      None => {
        let label = boundary_label(before_item)
        push_diff(
          entries,
          lines,
          "remove",
          "boundary",
          sheet,
          topic.id(),
          path,
          "",
          label,
          "",
          "- boundary \{label} under \{path}",
        )
      }
    }
  }
  for index = 0; index < right.length(); index = index + 1 {
    if matched.get(right_keys[index]) is None {
      let item = right[index]
      let label = boundary_label(item)
      push_diff(
        entries,
        lines,
        "add",
        "boundary",
        sheet,
        topic.id(),
        path,
        "",
        "",
        label,
        "+ boundary \{label} under \{path}",
      )
    }
  }
  let left_common = common_keys(left_keys, matched)
  let right_common = common_keys(right_keys, matched)
  if !same_strings(left_common, right_common) {
    let left_names : Array[String] = []
    for key in left_common {
      match left_map.get(key) {
        Some(item) => left_names.push(boundary_label(item))
        None => ()
      }
    }
    let right_names : Array[String] = []
    for key in right_common {
      match right_map.get(key) {
        Some(item) => right_names.push(boundary_label(item))
        None => ()
      }
    }
    let before = "[" + left_names.join(", ") + "]"
    let after = "[" + right_names.join(", ") + "]"
    push_diff(
      entries,
      lines,
      "change",
      "boundary",
      sheet,
      topic.id(),
      path,
      "boundaries.order",
      before,
      after,
      "~ topic \{path} boundary order: \{before} -> \{after}",
    )
  }
}

///|
fn summary_key(summary : Summary) -> String {
  if summary.id() != "" {
    "id:" + summary.id()
  } else {
    "range:" + summary.range() + "|topic:" + summary.topic_id()
  }
}

///|
fn summary_label(summary : Summary) -> String {
  if summary.id() != "" {
    summary.id()
  } else {
    "（无 id）"
  }
}

///|
fn diff_summaries(
  entries : Array[DiffChange],
  lines : Array[String],
  sheet : String,
  topic : Topic,
  path : String,
  left : Array[Summary],
  right : Array[Summary],
) -> Unit {
  let (right_keys, right_map) = indexed_keys(right, summary_key)
  let (left_keys, left_map) = indexed_keys(left, summary_key)
  let matched : Map[String, Bool] = Map([])
  for index = 0; index < left.length(); index = index + 1 {
    let before_item = left[index]
    let key = left_keys[index]
    match right_map.get(key) {
      Some(after_item) => {
        matched.set(key, true)
        let label = summary_label(before_item)
        let prefix = "summaries.\{label}"
        if before_item.range() != after_item.range() {
          let b = before_item.range()
          let a = after_item.range()
          push_diff(
            entries,
            lines,
            "change",
            "summary",
            sheet,
            topic.id(),
            path,
            prefix + ".range",
            b,
            a,
            "~ topic \{path} summary \{label} range: \{b} -> \{a}",
          )
        }
        if before_item.topic_id() != after_item.topic_id() {
          let b = before_item.topic_id()
          let a = after_item.topic_id()
          push_diff(
            entries,
            lines,
            "change",
            "summary",
            sheet,
            topic.id(),
            path,
            prefix + ".topicId",
            b,
            a,
            "~ topic \{path} summary \{label} topicId: \{b} -> \{a}",
          )
        }
        diff_residual_json(
          entries,
          lines,
          sheet,
          "summary",
          topic.id(),
          path,
          prefix + ".raw",
          summary_residual(before_item),
          summary_residual(after_item),
        )
      }
      None => {
        let label = summary_label(before_item)
        push_diff(
          entries,
          lines,
          "remove",
          "summary",
          sheet,
          topic.id(),
          path,
          "",
          label,
          "",
          "- summary \{label} under \{path}",
        )
      }
    }
  }
  for index = 0; index < right.length(); index = index + 1 {
    if matched.get(right_keys[index]) is None {
      let item = right[index]
      let label = summary_label(item)
      push_diff(
        entries,
        lines,
        "add",
        "summary",
        sheet,
        topic.id(),
        path,
        "",
        "",
        label,
        "+ summary \{label} under \{path}",
      )
    }
  }
  let left_common = common_keys(left_keys, matched)
  let right_common = common_keys(right_keys, matched)
  if !same_strings(left_common, right_common) {
    let left_names : Array[String] = []
    for key in left_common {
      match left_map.get(key) {
        Some(item) => left_names.push(summary_label(item))
        None => ()
      }
    }
    let right_names : Array[String] = []
    for key in right_common {
      match right_map.get(key) {
        Some(item) => right_names.push(summary_label(item))
        None => ()
      }
    }
    let before = "[" + left_names.join(", ") + "]"
    let after = "[" + right_names.join(", ") + "]"
    push_diff(
      entries,
      lines,
      "change",
      "summary",
      sheet,
      topic.id(),
      path,
      "summaries.order",
      before,
      after,
      "~ topic \{path} summary order: \{before} -> \{after}",
    )
  }
}

///|
fn diff_topic(
  entries : Array[DiffChange],
  lines : Array[String],
  sheet : String,
  left : Topic,
  right : Topic,
  parent_path : String,
) -> Unit {
  let path = join_path(parent_path, display_title(left))
  let topic_id = if left.id() != "" { left.id() } else { right.id() }
  if left.title() != right.title() {
    push_diff(
      entries,
      lines,
      "change",
      "topic",
      sheet,
      topic_id,
      path,
      "title",
      left.title(),
      right.title(),
      "~ topic \{path} title: \{left.title()} -> \{right.title()}",
    )
  }
  diff_topic_field(
    entries,
    lines,
    sheet,
    topic_id,
    path,
    "notes",
    option_text(left.notes()),
    option_text(right.notes()),
  )
  diff_topic_field(
    entries,
    lines,
    sheet,
    topic_id,
    path,
    "labels",
    list_text(left.labels()),
    list_text(right.labels()),
  )
  diff_topic_field(
    entries,
    lines,
    sheet,
    topic_id,
    path,
    "markers",
    list_text(left.markers()),
    list_text(right.markers()),
  )
  diff_topic_field(
    entries,
    lines,
    sheet,
    topic_id,
    path,
    "href",
    option_text(left.href()),
    option_text(right.href()),
  )
  diff_boundaries(
    entries,
    lines,
    sheet,
    left,
    path,
    left.boundaries(),
    right.boundaries(),
  )
  diff_summaries(
    entries,
    lines,
    sheet,
    left,
    path,
    left.summaries(),
    right.summaries(),
  )
  diff_residual_json(
    entries,
    lines,
    sheet,
    "topic",
    topic_id,
    path,
    "raw",
    topic_residual(left),
    topic_residual(right),
  )
  diff_residual_json(
    entries,
    lines,
    sheet,
    "topic",
    topic_id,
    path,
    "notes",
    notes_residual(left),
    notes_residual(right),
  )
  diff_residual_json(
    entries,
    lines,
    sheet,
    "topic",
    topic_id,
    path,
    "markerAttrs",
    marker_attrs_residual(left),
    marker_attrs_residual(right),
  )
  diff_topic_children(
    entries,
    lines,
    sheet,
    left.children(),
    right.children(),
    path,
    topic_id,
    "",
    "child order",
  )
  diff_topic_children(
    entries,
    lines,
    sheet,
    left.detached(),
    right.detached(),
    path,
    topic_id,
    " [detached]",
    "detached order",
  )
  diff_topic_children(
    entries,
    lines,
    sheet,
    left.summary_children(),
    right.summary_children(),
    path,
    topic_id,
    " [summary]",
    "summary order",
  )
}

///|
fn relationship_key(relationship : Relationship) -> String {
  diff_key(relationship.id(), relationship.title())
}

///|
fn relationship_label(relationship : Relationship) -> String {
  if relationship.id() == "" {
    relationship.title()
  } else {
    relationship.id()
  }
}

///|
fn diff_relationships(
  entries : Array[DiffChange],
  lines : Array[String],
  sheet_label : String,
  left : Sheet,
  right : Sheet,
) -> Unit {
  let left_relations = left.relationships()
  let right_relations = right.relationships()
  let (right_keys, right_map) = indexed_keys(right_relations, relationship_key)
  let (left_keys, left_map) = indexed_keys(left_relations, relationship_key)
  let matched : Map[String, Bool] = Map([])
  for index = 0; index < left_relations.length(); index = index + 1 {
    let relationship = left_relations[index]
    let key = left_keys[index]
    let label = relationship_label(relationship)
    match right_map.get(key) {
      Some(other) => {
        matched.set(key, true)
        let path = label
        if relationship.title() != other.title() {
          push_diff(
            entries,
            lines,
            "change",
            "relationship",
            sheet_label,
            relationship.id(),
            path,
            "title",
            relationship.title(),
            other.title(),
            "~ relationship \{label} title: \{relationship.title()} -> \{other.title()}",
          )
        }
        if relationship.end1_id() != other.end1_id() {
          push_diff(
            entries,
            lines,
            "change",
            "relationship",
            sheet_label,
            relationship.id(),
            path,
            "end1",
            relationship.end1_id(),
            other.end1_id(),
            "~ relationship \{label} end1: \{relationship.end1_id()} -> \{other.end1_id()}",
          )
        }
        if relationship.end2_id() != other.end2_id() {
          push_diff(
            entries,
            lines,
            "change",
            "relationship",
            sheet_label,
            relationship.id(),
            path,
            "end2",
            relationship.end2_id(),
            other.end2_id(),
            "~ relationship \{label} end2: \{relationship.end2_id()} -> \{other.end2_id()}",
          )
        }
        diff_residual_json(
          entries,
          lines,
          sheet_label,
          "relationship",
          relationship.id(),
          path,
          "raw",
          relationship_residual(relationship),
          relationship_residual(other),
        )
      }
      None =>
        push_diff(
          entries,
          lines,
          "remove",
          "relationship",
          sheet_label,
          relationship.id(),
          label,
          "",
          label,
          "",
          "- relationship \{label}",
        )
    }
  }
  for index = 0; index < right_relations.length(); index = index + 1 {
    if matched.get(right_keys[index]) is None {
      let relationship = right_relations[index]
      let label = relationship_label(relationship)
      push_diff(
        entries,
        lines,
        "add",
        "relationship",
        sheet_label,
        relationship.id(),
        label,
        "",
        "",
        label,
        "+ relationship \{label}",
      )
    }
  }
  let left_common = common_keys(left_keys, matched)
  let right_common = common_keys(right_keys, matched)
  if !same_strings(left_common, right_common) {
    let left_names : Array[String] = []
    for key in left_common {
      match left_map.get(key) {
        Some(item) => left_names.push(relationship_label(item))
        None => ()
      }
    }
    let right_names : Array[String] = []
    for key in right_common {
      match right_map.get(key) {
        Some(item) => right_names.push(relationship_label(item))
        None => ()
      }
    }
    let before = "[" + left_names.join(", ") + "]"
    let after = "[" + right_names.join(", ") + "]"
    push_diff(
      entries,
      lines,
      "change",
      "relationship",
      sheet_label,
      "",
      "relationships",
      "order",
      before,
      after,
      "~ relationship order: \{before} -> \{after}",
    )
  }
}

///|
fn diff_sheet(
  entries : Array[DiffChange],
  lines : Array[String],
  left : Sheet,
  right : Sheet,
) -> Unit {
  let sheet_label = left.title()
  if left.title() != right.title() {
    push_diff(
      entries,
      lines,
      "change",
      "sheet",
      sheet_label,
      left.id(),
      left.title(),
      "title",
      left.title(),
      right.title(),
      "~ sheet \{left.title()} title: \{left.title()} -> \{right.title()}",
    )
  }
  diff_residual_json(
    entries,
    lines,
    sheet_label,
    "sheet",
    left.id(),
    left.title(),
    "raw",
    sheet_residual(left),
    sheet_residual(right),
  )
  diff_topic(
    entries,
    lines,
    sheet_label,
    left.root(),
    right.root(),
    left.title(),
  )
  diff_relationships(entries, lines, sheet_label, left, right)
}

///|
/// Compare two documents by stable topic/relationship IDs (falling back to
/// titles when an ID is absent). Covers every field serialized by
/// `to_xmind_json`: known model fields, list order, rich-note payloads, marker
/// attributes and unknown `raw` JSON fields. The result is deterministic.
pub fn diff_documents(left : Document, right : Document) -> DiffReport {
  let entries : Array[DiffChange] = []
  let lines : Array[String] = []
  let (right_keys, right_sheets) = indexed_keys(right.sheets(), sheet_key)
  let (left_keys, left_sheets) = indexed_keys(left.sheets(), sheet_key)
  let matched : Map[String, Bool] = Map([])
  for index = 0; index < left.sheets().length(); index = index + 1 {
    let sheet = left.sheets()[index]
    let key = left_keys[index]
    match right_sheets.get(key) {
      Some(other) => {
        matched.set(key, true)
        diff_sheet(entries, lines, sheet, other)
      }
      None =>
        push_diff(
          entries,
          lines,
          "remove",
          "sheet",
          sheet.title(),
          sheet.id(),
          sheet.title(),
          "",
          sheet.title(),
          "",
          "- sheet \{sheet.title()}",
        )
    }
  }
  for index = 0; index < right.sheets().length(); index = index + 1 {
    if matched.get(right_keys[index]) is None {
      let sheet = right.sheets()[index]
      push_diff(
        entries,
        lines,
        "add",
        "sheet",
        sheet.title(),
        sheet.id(),
        sheet.title(),
        "",
        "",
        sheet.title(),
        "+ sheet \{sheet.title()}",
      )
    }
  }
  let left_common = common_keys(left_keys, matched)
  let right_common = common_keys(right_keys, matched)
  if !same_strings(left_common, right_common) {
    let left_names : Array[String] = []
    for key in left_common {
      match left_sheets.get(key) {
        Some(sheet) => left_names.push(sheet.title())
        None => ()
      }
    }
    let right_names : Array[String] = []
    for key in right_common {
      match right_sheets.get(key) {
        Some(sheet) => right_names.push(sheet.title())
        None => ()
      }
    }
    let before = "[" + left_names.join(", ") + "]"
    let after = "[" + right_names.join(", ") + "]"
    push_diff(
      entries,
      lines,
      "change",
      "sheet",
      "",
      "",
      "",
      "order",
      before,
      after,
      "~ sheet order: \{before} -> \{after}",
    )
  }
  { changes: lines, entries, }
}
