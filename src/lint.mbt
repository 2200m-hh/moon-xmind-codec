// Semantic linter for parsed `.xmind` documents.
//
// The archive layer (`check_bytes`) answers "is this a structurally safe,
// parseable package?". The linter answers the next question: "does the logical
// document make sense?" It reports stable diagnostic codes with severity
// (`error` / `warning`), the sheet, topic id and a readable topic path so both
// the CLI and the browser demo can show actionable results.
//
// Error rules (make `lint` exit 1):
//   duplicate-sheet-id / duplicate-topic-id / duplicate-relationship-id
//   duplicate-boundary-id / duplicate-summary-id
//   dangling-relationship / dangling-summary-topic
//   invalid-boundary-range / invalid-summary-range
// Warning rules:
//   empty-title / duplicate-label

///|
pub(all) enum LintSeverity {
  Error
  Warning
}

///|
pub fn LintSeverity::name(self : LintSeverity) -> String {
  match self {
    Error => "error"
    Warning => "warning"
  }
}

///|
pub struct LintIssue {
  code : String
  severity : LintSeverity
  sheet : String
  topic_id : String
  path : String
  message : String
}

///|
pub fn LintIssue::code(self : LintIssue) -> String {
  self.code
}

///|
pub fn LintIssue::severity(self : LintIssue) -> LintSeverity {
  self.severity
}

///|
pub fn LintIssue::severity_name(self : LintIssue) -> String {
  self.severity.name()
}

///|
pub fn LintIssue::sheet(self : LintIssue) -> String {
  self.sheet
}

///|
pub fn LintIssue::topic_id(self : LintIssue) -> String {
  self.topic_id
}

///|
pub fn LintIssue::path(self : LintIssue) -> String {
  self.path
}

///|
pub fn LintIssue::message(self : LintIssue) -> String {
  self.message
}

///|
pub fn LintIssue::is_error(self : LintIssue) -> Bool {
  match self.severity {
    Error => true
    Warning => false
  }
}

///|
/// One-line CLI rendering: `error[dangling-relationship] sheet=Sheet topic=rel1 path=relationships: ...`.
pub fn LintIssue::to_string(self : LintIssue) -> String {
  let topic_part = if self.topic_id == "" { "-" } else { self.topic_id }
  let path_part = if self.path == "" { "-" } else { self.path }
  "\{self.severity.name()}[\{self.code}] sheet=\{self.sheet} topic=\{topic_part} path=\{path_part}: \{self.message}"
}

///|
/// Lint result for a whole document. Issues are emitted in deterministic
/// traversal order (sheet order, then pre-order topics, then relationships).
pub struct LintReport {
  sheets : Int32
  issues : Array[LintIssue]
}

///|
pub fn LintReport::sheets(self : LintReport) -> Int32 {
  self.sheets
}

///|
pub fn LintReport::issues(self : LintReport) -> Array[LintIssue] {
  self.issues
}

///|
pub fn LintReport::error_count(self : LintReport) -> Int32 {
  let mut total = 0
  for issue in self.issues {
    if issue.is_error() {
      total = total + 1
    }
  }
  total
}

///|
pub fn LintReport::warning_count(self : LintReport) -> Int32 {
  let mut total = 0
  for issue in self.issues {
    match issue.severity() {
      Warning => total = total + 1
      Error => ()
    }
  }
  total
}

///|
pub fn LintReport::is_clean(self : LintReport) -> Bool {
  self.error_count() == 0
}

///|
/// Compact summary line plus one line per issue. Starts with `lint: PASS` when
/// there are no errors (warnings allowed) and `lint: FAIL` otherwise.
pub fn LintReport::to_string(self : LintReport) -> String {
  let status = if self.is_clean() { "PASS" } else { "FAIL" }
  let sb = StringBuilder()
  sb.write_string(
    "lint: \{status} sheets=\{self.sheets} errors=\{self.error_count()} warnings=\{self.warning_count()}",
  )
  for issue in self.issues {
    sb.write_string("\n" + issue.to_string())
  }
  sb.to_string()
}

///|
pub fn LintReport::to_json(self : LintReport) -> @json.Json {
  let items : Array[@json.Json] = []
  for issue in self.issues {
    items.push(
      @json.Json::object(
        Map([
          ("code", @json.to_json(issue.code())),
          ("severity", @json.to_json(issue.severity_name())),
          ("sheet", @json.to_json(issue.sheet())),
          ("topicId", @json.to_json(issue.topic_id())),
          ("path", @json.to_json(issue.path())),
          ("message", @json.to_json(issue.message())),
        ]),
      ),
    )
  }
  @json.Json::object(
    Map([
      ("ok", @json.to_json(self.is_clean())),
      ("errors", @json.to_json(self.error_count())),
      ("warnings", @json.to_json(self.warning_count())),
      ("issues", @json.Json::array(items)),
    ]),
  )
}

///|
fn lint_label(value : String) -> String {
  // Replace control characters that would break one-issue-per-line output.
  let sb = StringBuilder()
  for ch in value {
    let c = ch.to_int()
    if c < 0x20 || c == 0x7f {
      sb.write_char(' ')
    } else {
      sb.write_char(ch)
    }
  }
  sb.to_string()
}

///|
fn lint_truncate(value : String, limit : Int32) -> String {
  let sb = StringBuilder()
  let mut used = 0
  let mut truncated = false
  for ch in value {
    if used >= limit {
      truncated = true
      break
    }
    sb.write_char(ch)
    used = used + 1
  }
  if truncated {
    sb.write_string("…")
  }
  sb.to_string()
}

///|
fn lint_topic_label(topic : Topic) -> String {
  let title = lint_label(topic.title())
  if lint_is_blank(title) {
    "（无标题）"
  } else {
    lint_truncate(title, 28)
  }
}

///|
fn lint_is_blank(value : String) -> Bool {
  for ch in value {
    let c = ch.to_int()
    if c > 0x20 && c != 0x7f {
      return false
    }
  }
  true
}

///|
fn lint_push(
  issues : Array[LintIssue],
  severity : LintSeverity,
  code : String,
  sheet : String,
  topic_id : String,
  path : String,
  message : String,
) -> Unit {
  issues.push({
    code,
    severity,
    sheet,
    topic_id: lint_label(topic_id),
    path: lint_label(lint_truncate(path, 140)),
    message: lint_label(message),
  })
}

///|
/// Parse a boundary/summary range string such as `(0,1)` into inclusive
/// `(start, end)` indices. Anything else (spaces inside numbers, negatives,
/// missing parentheses) is rejected.
fn lint_parse_range(text : String) -> (Int32, Int32)? {
  let chars : Array[Int32] = []
  for ch in text {
    chars.push(ch.to_int())
  }
  let mut lo = 0
  let mut hi = chars.length() - 1
  while lo <= hi && chars[lo] <= 32 {
    lo = lo + 1
  }
  while hi >= lo && chars[hi] <= 32 {
    hi = hi - 1
  }
  if hi - lo < 4 {
    return None
  }
  if chars[lo] != 40 || chars[hi] != 41 {
    return None
  }
  let mut commas = 0
  let mut comma_at = -1
  for i = lo + 1; i < hi; i = i + 1 {
    if chars[i] == 44 {
      commas = commas + 1
      comma_at = i
    }
  }
  if commas != 1 {
    return None
  }
  let mut start = 0
  if comma_at == lo + 1 {
    return None
  }
  for i = lo + 1; i < comma_at; i = i + 1 {
    let d = chars[i] - 48
    if d < 0 || d > 9 {
      return None
    }
    start = start * 10 + d
    if start > 1000000 {
      return None
    }
  }
  let mut end = 0
  if comma_at + 1 == hi {
    return None
  }
  for i = comma_at + 1; i < hi; i = i + 1 {
    let d = chars[i] - 48
    if d < 0 || d > 9 {
      return None
    }
    end = end * 10 + d
    if end > 1000000 {
      return None
    }
  }
  Some((start, end))
}

///|
fn lint_range_failure(
  text : String,
  children_len : Int32,
  what : String,
) -> String? {
  match lint_parse_range(text) {
    None =>
      Some("\{what} has malformed range '{text}' (expected \"(start,end)\")")
    Some((start, end)) =>
      if start > end {
        Some("\{what} range '\{text}' has start > end")
      } else if children_len == 0 {
        Some("\{what} range '\{text}' targets a topic with no child topics")
      } else if end >= children_len {
        Some(
          "\{what} range '\{text}' is outside the valid child index range 0..=\{children_len - 1}",
        )
      } else {
        None
      }
  }
}

///|
fn lint_topic_walk(
  topic : Topic,
  path : String,
  sheet_label : String,
  issues : Array[LintIssue],
  topic_paths : Map[String, String],
) -> Unit {
  let id = topic.id()
  if id != "" {
    match topic_paths.get(id) {
      Some(first_path) =>
        lint_push(
          issues,
          Error,
          "duplicate-topic-id",
          sheet_label,
          id,
          path,
          "duplicate topic id '\{id}' (first seen at \{first_path})",
        )
      None => topic_paths.set(id, path)
    }
  }
  if lint_is_blank(topic.title()) {
    lint_push(
      issues,
      Warning,
      "empty-title",
      sheet_label,
      id,
      path,
      "topic has an empty title",
    )
  }
  let label_seen : Map[String, Bool] = Map([])
  for label in topic.labels() {
    match label_seen.get(label) {
      Some(_) =>
        lint_push(
          issues,
          Warning,
          "duplicate-label",
          sheet_label,
          id,
          path,
          "duplicate label '\{label}'",
        )
      None => label_seen.set(label, true)
    }
  }
  let children_len = topic.children().length()
  let boundary_ids : Map[String, Bool] = Map([])
  for boundary in topic.boundaries() {
    let bid = boundary.id()
    let bname = if bid == "" { "（无 id）" } else { bid }
    if bid != "" {
      match boundary_ids.get(bid) {
        Some(_) =>
          lint_push(
            issues,
            Error,
            "duplicate-boundary-id",
            sheet_label,
            id,
            path,
            "duplicate boundary id '\{bid}'",
          )
        None => boundary_ids.set(bid, true)
      }
    }
    match
      lint_range_failure(boundary.range(), children_len, "boundary '\{bname}'") {
      Some(message) =>
        lint_push(
          issues,
          Error,
          "invalid-boundary-range",
          sheet_label,
          id,
          path,
          message,
        )
      None => ()
    }
  }
  if topic.summaries().length() > 0 {
    let summary_child_ids : Map[String, Bool] = Map([])
    for child in topic.summary_children() {
      if child.id() != "" {
        summary_child_ids.set(child.id(), true)
      }
    }
    let summary_ids : Map[String, Bool] = Map([])
    for summary in topic.summaries() {
      let sid = summary.id()
      let sname = if sid == "" { "（无 id）" } else { sid }
      if sid != "" {
        match summary_ids.get(sid) {
          Some(_) =>
            lint_push(
              issues,
              Error,
              "duplicate-summary-id",
              sheet_label,
              id,
              path,
              "duplicate summary id '\{sid}'",
            )
          None => summary_ids.set(sid, true)
        }
      }
      match
        lint_range_failure(summary.range(), children_len, "summary '\{sname}'") {
        Some(message) =>
          lint_push(
            issues,
            Error,
            "invalid-summary-range",
            sheet_label,
            id,
            path,
            message,
          )
        None => ()
      }
      let target = summary.topic_id()
      match summary_child_ids.get(target) {
        Some(_) => ()
        None =>
          lint_push(
            issues,
            Error,
            "dangling-summary-topic",
            sheet_label,
            id,
            path,
            "summary '\{sname}' points to missing summary topic '\{target}'",
          )
      }
    }
  }
  for child in topic.children() {
    lint_topic_walk(
      child,
      "\{path} / \{lint_topic_label(child)}",
      sheet_label,
      issues,
      topic_paths,
    )
  }
  for child in topic.detached() {
    lint_topic_walk(
      child,
      "\{path} / ◇ \{lint_topic_label(child)}",
      sheet_label,
      issues,
      topic_paths,
    )
  }
  for child in topic.summary_children() {
    lint_topic_walk(
      child,
      "\{path} / ◈ \{lint_topic_label(child)}",
      sheet_label,
      issues,
      topic_paths,
    )
  }
}

///|
/// Lint every sheet of a parsed document. Pure and deterministic; never raises.
pub fn lint_document(document : Document) -> LintReport {
  let issues : Array[LintIssue] = []
  let sheet_ids : Map[String, String] = Map([])
  let sheets = document.sheets()
  for i = 0; i < sheets.length(); i = i + 1 {
    let sheet = sheets[i]
    let sheet_label = if lint_is_blank(sheet.title()) {
      if sheet.id() == "" {
        "（未命名画布）"
      } else {
        lint_label(sheet.id())
      }
    } else {
      lint_truncate(lint_label(sheet.title()), 40)
    }
    let sheet_id = sheet.id()
    if sheet_id != "" {
      match sheet_ids.get(sheet_id) {
        Some(first) =>
          lint_push(
            issues,
            Error,
            "duplicate-sheet-id",
            sheet_label,
            sheet_id,
            "sheet",
            "duplicate sheet id '\{sheet_id}' (first seen at sheet '\{first}')",
          )
        None => sheet_ids.set(sheet_id, sheet_label)
      }
    }
    let topic_paths : Map[String, String] = Map([])
    let root_path = lint_topic_label(sheet.root())
    lint_topic_walk(sheet.root(), root_path, sheet_label, issues, topic_paths)
    let relationship_ids : Map[String, Bool] = Map([])
    for relationship in sheet.relationships() {
      let rid = relationship.id()
      if rid != "" {
        match relationship_ids.get(rid) {
          Some(_) =>
            lint_push(
              issues,
              Error,
              "duplicate-relationship-id",
              sheet_label,
              rid,
              "relationships",
              "duplicate relationship id '\{rid}'",
            )
          None => relationship_ids.set(rid, true)
        }
      }
      let end1 = relationship.end1_id()
      let end2 = relationship.end2_id()
      if end1 != "" || end2 != "" {
        let missing : Array[String] = []
        if end1 == "" {
          missing.push("end1Id is empty")
        } else if topic_paths.get(end1) is None {
          missing.push("end1Id '\{end1}' does not match any topic")
        }
        if end2 == "" {
          missing.push("end2Id is empty")
        } else if topic_paths.get(end2) is None {
          missing.push("end2Id '\{end2}' does not match any topic")
        }
        if missing.length() > 0 {
          lint_push(
            issues,
            Error,
            "dangling-relationship",
            sheet_label,
            rid,
            "relationships",
            "relationship '\{rid}': \{missing.join("; ")}",
          )
        }
      }
    }
  }
  { sheets: sheets.length(), issues, }
}

///|
/// Convenience wrapper: load and lint a package, returning a readable error
/// when the package itself is malformed.
pub fn lint_bytes(bytes : Bytes) -> Result[LintReport, String] {
  match load_document(bytes) {
    Err(message) => Err(message)
    Ok(document) => Ok(lint_document(document))
  }
}

///|
/// Machine-readable lint JSON for a package: `{"ok":..,"errors":..,"warnings":..,"issues":[...]}`.
/// Malformed packages return `{"ok":false,"error":"..","errors":0,"warnings":0,"issues":[]}`.
pub fn lint_json(bytes : Bytes) -> String {
  match lint_bytes(bytes) {
    Ok(report) => report.to_json().stringify()
    Err(message) =>
      @json.Json::object(
        Map([
          ("ok", @json.to_json(false)),
          ("error", @json.to_json(clean_report_error(message))),
          ("errors", @json.to_json(0)),
          ("warnings", @json.to_json(0)),
          ("issues", @json.Json::array([])),
        ]),
      ).stringify()
  }
}
