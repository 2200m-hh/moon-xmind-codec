///|
fn clean_failure_reason(reason : String) -> String {
  let marker : Array[Char] = []
  for ch in " FAILED: " {
    marker.push(ch)
  }
  let chars : Array[Char] = []
  for ch in reason {
    chars.push(ch)
  }
  for i in 0..<chars.length() {
    if i + marker.length() <= chars.length() {
      let mut matched = true
      for j in 0..<marker.length() {
        if chars[i + j] != marker[j] {
          matched = false
          break
        }
      }
      if matched {
        let sb = StringBuilder()
        for k = i + marker.length(); k < chars.length(); k = k + 1 {
          sb.write_char(chars[k])
        }
        return sb.to_string()
      }
    }
  }
  reason
}

///|
fn clean_report_error(message : String) -> String {
  // `fail(...)` wraps errors as `Failure: <loc> FAILED: <reason>`; strip the
  // compiler-internal source location while keeping the `check:` status label.
  let prefix = "check: FAIL "
  let pchars : Array[Char] = []
  for ch in prefix {
    pchars.push(ch)
  }
  let mchars : Array[Char] = []
  for ch in message {
    mchars.push(ch)
  }
  if mchars.length() >= pchars.length() {
    let mut has_prefix = true
    for i in 0..<pchars.length() {
      if mchars[i] != pchars[i] {
        has_prefix = false
        break
      }
    }
    if has_prefix {
      let rest : Array[Char] = []
      for i = pchars.length(); i < mchars.length(); i = i + 1 {
        rest.push(mchars[i])
      }
      let rest_str = StringBuilder()
      for ch in rest {
        rest_str.write_char(ch)
      }
      return prefix + clean_failure_reason(rest_str.to_string())
    }
  }
  clean_failure_reason(message)
}

///|
fn report_load_info(bytes : Bytes) -> Result[PackageInfo, String] {
  let info = load_bytes(bytes) catch { error => return Err(error.to_string()) }
  Ok(info)
}

///|
fn report_fingerprint(info : PackageInfo) -> String {
  fingerprint(info) catch {
    _ => ""
  }
}

///|
fn report_string_array_json(items : Array[String]) -> @json.Json {
  let values : Array[@json.Json] = []
  for item in items {
    values.push(@json.to_json(item))
  }
  @json.Json::array(values)
}

///|
/// Tree view of one topic for the browser demo: identity, display metadata and
/// nested child lists. All values are plain JSON strings/arrays so the web UI
/// can render them with `textContent` (no HTML injection).
fn report_topic_tree_json(topic : Topic) -> @json.Json {
  let fields : Map[String, @json.Json] = Map([])
  fields.set("id", @json.to_json(topic.id()))
  fields.set("title", @json.to_json(topic.title()))
  match topic.notes() {
    Some(notes) => fields.set("notes", @json.to_json(notes))
    None => ()
  }
  if topic.labels().length() > 0 {
    fields.set("labels", report_string_array_json(topic.labels()))
  }
  if topic.markers().length() > 0 {
    fields.set("markers", report_string_array_json(topic.markers()))
  }
  match topic.href() {
    Some(href) => fields.set("href", @json.to_json(href))
    None => ()
  }
  if topic.boundaries().length() > 0 {
    let items : Array[@json.Json] = []
    for boundary in topic.boundaries() {
      items.push(
        @json.Json::object(
          Map([
            ("id", @json.to_json(boundary.id())),
            ("title", @json.to_json(boundary.title())),
            ("range", @json.to_json(boundary.range())),
          ]),
        ),
      )
    }
    fields.set("boundaries", @json.Json::array(items))
  }
  if topic.summaries().length() > 0 {
    let items : Array[@json.Json] = []
    for summary in topic.summaries() {
      items.push(
        @json.Json::object(
          Map([
            ("id", @json.to_json(summary.id())),
            ("range", @json.to_json(summary.range())),
            ("topicId", @json.to_json(summary.topic_id())),
          ]),
        ),
      )
    }
    fields.set("summaries", @json.Json::array(items))
  }
  let children : Array[@json.Json] = []
  for child in topic.children() {
    children.push(report_topic_tree_json(child))
  }
  fields.set("children", @json.Json::array(children))
  if topic.detached().length() > 0 {
    let detached : Array[@json.Json] = []
    for child in topic.detached() {
      detached.push(report_topic_tree_json(child))
    }
    fields.set("detached", @json.Json::array(detached))
  }
  if topic.summary_children().length() > 0 {
    let summary_children : Array[@json.Json] = []
    for child in topic.summary_children() {
      summary_children.push(report_topic_tree_json(child))
    }
    fields.set("summaryChildren", @json.Json::array(summary_children))
  }
  @json.Json::object(fields)
}

///|
/// Sheet list with nested topic trees and relationships for visualization.
fn report_tree_json(document : Document) -> @json.Json {
  let sheets : Array[@json.Json] = []
  for sheet in document.sheets() {
    let fields : Map[String, @json.Json] = Map([])
    fields.set("id", @json.to_json(sheet.id()))
    fields.set("title", @json.to_json(sheet.title()))
    fields.set("root", report_topic_tree_json(sheet.root()))
    if sheet.relationships().length() > 0 {
      let relationships : Array[@json.Json] = []
      for relationship in sheet.relationships() {
        relationships.push(
          @json.Json::object(
            Map([
              ("id", @json.to_json(relationship.id())),
              ("end1Id", @json.to_json(relationship.end1_id())),
              ("end2Id", @json.to_json(relationship.end2_id())),
              ("title", @json.to_json(relationship.title())),
            ]),
          ),
        )
      }
      fields.set("relationships", @json.Json::array(relationships))
    }
    sheets.push(@json.Json::object(fields))
  }
  @json.Json::array(sheets)
}

///|
/// Build a JSON inspection report for an .xmind package.
///
/// Used by the browser `wasm-gc` demo and available to library callers that
/// want a single JSON summary for CI integrations. Malformed packages are
/// reported through `ok=false` and `check` instead of raising an exception.
/// Besides counts, digest, Markdown and losses, the report carries a `tree`
/// array (one entry per sheet) with nested topics for visualization.
pub fn report_json(bytes : Bytes) -> String {
  let fields : Map[String, @json.Json] = Map([])
  fields["version"] = @json.to_json(version())
  fields["ok"] = @json.to_json(false)
  match check_bytes(bytes) {
    Ok(message) => {
      fields["ok"] = @json.to_json(true)
      fields["check"] = @json.to_json(clean_report_error(message))
    }
    Err(message) => fields["check"] = @json.to_json(clean_report_error(message))
  }

  let mut format_name = ""
  let mut members = 0
  let mut sheets = 0
  let mut topics = 0
  let mut depth = 0
  let mut relationships = 0
  let mut digest = ""
  let mut markdown = ""
  let losses : Array[@json.Json] = []
  let mut tree : Array[@json.Json] = []
  let mut lint_value = @json.Json::object(
    Map([
      ("ok", @json.to_json(false)),
      ("errors", @json.to_json(0)),
      ("warnings", @json.to_json(0)),
      ("issues", @json.Json::array([])),
    ]),
  )

  match report_load_info(bytes) {
    Ok(info) => {
      format_name = info.format().name()
      members = info.member_count()
      digest = report_fingerprint(info)
    }
    Err(_) => ()
  }

  match load_document(bytes) {
    Ok(document) => {
      sheets = document.sheets().length()
      topics = document.topic_count()
      depth = document.max_depth()
      relationships = document.relationship_count()
      let report = to_markdown(document)
      markdown = report.markdown()
      for loss in report.losses() {
        losses.push(@json.to_json(loss))
      }
      match report_tree_json(document) {
        @json.Array(items) => tree = items
        _ => ()
      }
      lint_value = lint_document(document).to_json()
    }
    Err(_) => ()
  }

  fields["format"] = @json.to_json(format_name)
  fields["members"] = @json.to_json(members)
  fields["sheets"] = @json.to_json(sheets)
  fields["topics"] = @json.to_json(topics)
  fields["depth"] = @json.to_json(depth)
  fields["relationships"] = @json.to_json(relationships)
  fields["digest"] = @json.to_json(digest)
  fields["markdown"] = @json.to_json(markdown)
  fields["losses"] = @json.Json::array(losses)
  fields["tree"] = @json.Json::array(tree)
  fields["lint"] = lint_value
  @json.Json::object(fields).stringify()
}
