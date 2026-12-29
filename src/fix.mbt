// Deterministic, conservative auto-fix for semantic lint errors.
//
// `fix_document` repairs only structural/semantic problems that have an
// unambiguous safe repair:
//   - duplicate sheet / topic / relationship ids -> later duplicates are
//     renamed with a `~N` suffix (the first occurrence keeps the original id);
//   - duplicate labels -> first occurrence kept, later duplicates dropped;
//   - dangling relationships -> removed;
//   - invalid boundary ranges -> boundary removed;
//   - invalid summary ranges / dangling summary topics -> summary entry removed.
//
// Warnings such as `empty-title` are intentionally left untouched: inventing
// user-visible text is not a safe automatic repair. Unknown JSON fields and
// binary resources from the original package are preserved when writing back.

///|
pub struct FixAction {
  code : String
  sheet : String
  target : String
  message : String
}

///|
pub fn FixAction::code(self : FixAction) -> String {
  self.code
}

///|
pub fn FixAction::sheet(self : FixAction) -> String {
  self.sheet
}

///|
pub fn FixAction::target(self : FixAction) -> String {
  self.target
}

///|
pub fn FixAction::message(self : FixAction) -> String {
  self.message
}

///|
/// One-line CLI rendering: `fixed[duplicate-topic-id] sheet=Lint Demo target=plan: ...`.
pub fn FixAction::to_string(self : FixAction) -> String {
  "fixed[\{self.code}] sheet=\{self.sheet} target=\{self.target}: \{self.message}"
}

///|
pub struct FixReport {
  actions : Array[FixAction]
  before_errors : Int32
  before_warnings : Int32
  after_errors : Int32
  after_warnings : Int32
}

///|
pub fn FixReport::actions(self : FixReport) -> Array[FixAction] {
  self.actions
}

///|
pub fn FixReport::applied_count(self : FixReport) -> Int32 {
  self.actions.length()
}

///|
pub fn FixReport::changed(self : FixReport) -> Bool {
  self.actions.length() > 0
}

///|
pub fn FixReport::before_errors(self : FixReport) -> Int32 {
  self.before_errors
}

///|
pub fn FixReport::before_warnings(self : FixReport) -> Int32 {
  self.before_warnings
}

///|
pub fn FixReport::after_errors(self : FixReport) -> Int32 {
  self.after_errors
}

///|
pub fn FixReport::after_warnings(self : FixReport) -> Int32 {
  self.after_warnings
}

///|
/// True when the fixed document has no remaining Error-level lint issues.
pub fn FixReport::is_clean(self : FixReport) -> Bool {
  self.after_errors == 0
}

///|
/// Compact summary line plus one line per applied repair.
pub fn FixReport::to_string(self : FixReport) -> String {
  let status = if self.is_clean() { "PASS" } else { "FAIL" }
  let sb = StringBuilder()
  sb.write_string(
    "fix: \{status} applied=\{self.actions.length()} errors=\{self.before_errors}->\{self.after_errors} warnings=\{self.before_warnings}->\{self.after_warnings}",
  )
  for action in self.actions {
    sb.write_string("\n" + action.to_string())
  }
  sb.to_string()
}

///|
pub fn FixReport::to_json(self : FixReport) -> @json.Json {
  let items : Array[@json.Json] = []
  for action in self.actions {
    items.push(
      @json.Json::object(
        Map([
          ("code", @json.to_json(action.code())),
          ("sheet", @json.to_json(action.sheet())),
          ("target", @json.to_json(action.target())),
          ("message", @json.to_json(action.message())),
        ]),
      ),
    )
  }
  @json.Json::object(
    Map([
      ("ok", @json.to_json(self.is_clean())),
      ("applied", @json.to_json(self.actions.length())),
      ("beforeErrors", @json.to_json(self.before_errors)),
      ("beforeWarnings", @json.to_json(self.before_warnings)),
      ("afterErrors", @json.to_json(self.after_errors)),
      ("afterWarnings", @json.to_json(self.after_warnings)),
      ("actions", @json.Json::array(items)),
    ]),
  )
}

///|
fn fix_push_action(
  actions : Array[FixAction],
  code : String,
  sheet : String,
  target : String,
  message : String,
) -> Unit {
  actions.push({
    code,
    sheet: lint_label(sheet),
    target: lint_label(target),
    message: lint_label(message),
  })
}

///|
fn fix_next_unique_id(base : String, taken : Map[String, Bool]) -> String {
  let mut n = 2
  let mut candidate = "\{base}~\{n}"
  while taken.get(candidate) is Some(_) {
    n = n + 1
    candidate = "\{base}~\{n}"
  }
  candidate
}

///|
fn fix_collect_topic_ids(topic : Topic, taken : Map[String, Bool]) -> Unit {
  if topic.id() != "" {
    taken.set(topic.id(), true)
  }
  for child in topic.children() {
    fix_collect_topic_ids(child, taken)
  }
  for child in topic.detached() {
    fix_collect_topic_ids(child, taken)
  }
  for child in topic.summary_children() {
    fix_collect_topic_ids(child, taken)
  }
}

///|
fn fix_sheet_label(sheet : Sheet) -> String {
  if lint_is_blank(sheet.title()) {
    if sheet.id() == "" {
      "（未命名画布）"
    } else {
      lint_label(sheet.id())
    }
  } else {
    lint_truncate(lint_label(sheet.title()), 40)
  }
}

///|
fn fix_rebuild_topic(topic : Topic) -> Topic {
  { ..topic, raw: rebuild_topic_raw(topic), }
}

///|
fn fix_topic_walk(
  topic : Topic,
  sheet_label : String,
  used_ids : Map[String, Bool],
  taken_ids : Map[String, Bool],
  actions : Array[FixAction],
) -> Topic {
  let mut new_id = topic.id()
  if new_id != "" {
    match used_ids.get(new_id) {
      Some(_) => {
        let replacement = fix_next_unique_id(new_id, taken_ids)
        fix_push_action(
          actions,
          "duplicate-topic-id",
          sheet_label,
          new_id,
          "renamed duplicate topic id '\{new_id}' to '\{replacement}'",
        )
        new_id = replacement
        used_ids.set(replacement, true)
        taken_ids.set(replacement, true)
      }
      None => used_ids.set(new_id, true)
    }
  }
  // Deduplicate labels while preserving first-seen order (Warning rule).
  let label_seen : Map[String, Bool] = Map([])
  let labels : Array[String] = []
  for label in topic.labels() {
    match label_seen.get(label) {
      Some(_) =>
        fix_push_action(
          actions,
          "duplicate-label",
          sheet_label,
          if new_id == "" {
            "-"
          } else {
            new_id
          },
          "removed duplicate label '\{label}'",
        )
      None => {
        label_seen.set(label, true)
        labels.push(label)
      }
    }
  }
  let children_len = topic.children().length()
  let boundary_taken : Map[String, Bool] = Map([])
  for boundary in topic.boundaries() {
    if boundary.id() != "" {
      boundary_taken.set(boundary.id(), true)
    }
  }
  let boundary_seen : Map[String, Bool] = Map([])
  let boundaries : Array[Boundary] = []
  for boundary in topic.boundaries() {
    let original_id = boundary.id()
    let bid = if original_id == "" { "-" } else { original_id }
    match
      lint_range_failure(boundary.range(), children_len, "boundary '\{bid}'") {
      Some(message) =>
        fix_push_action(
          actions,
          "invalid-boundary-range",
          sheet_label,
          bid,
          "removed boundary: \{message}",
        )
      None => {
        let mut final_id = original_id
        if original_id != "" {
          match boundary_seen.get(original_id) {
            Some(_) => {
              let replacement = fix_next_unique_id(original_id, boundary_taken)
              fix_push_action(
                actions,
                "duplicate-boundary-id",
                sheet_label,
                original_id,
                "renamed duplicate boundary id '\{original_id}' to '\{replacement}'",
              )
              final_id = replacement
              boundary_taken.set(replacement, true)
              boundary_seen.set(replacement, true)
            }
            None => boundary_seen.set(original_id, true)
          }
        }
        if final_id == original_id {
          boundaries.push(boundary)
        } else {
          boundaries.push({ ..boundary, id: final_id, })
        }
      }
    }
  }
  let summary_child_ids : Map[String, Bool] = Map([])
  for child in topic.summary_children() {
    if child.id() != "" {
      summary_child_ids.set(child.id(), true)
    }
  }
  let summary_taken : Map[String, Bool] = Map([])
  for summary in topic.summaries() {
    if summary.id() != "" {
      summary_taken.set(summary.id(), true)
    }
  }
  let summary_seen : Map[String, Bool] = Map([])
  let summaries : Array[Summary] = []
  for summary in topic.summaries() {
    let original_id = summary.id()
    let sid = if original_id == "" { "-" } else { original_id }
    let range_error = lint_range_failure(
      summary.range(),
      children_len,
      "summary '\{sid}'",
    )
    let target_missing = match summary_child_ids.get(summary.topic_id()) {
      Some(_) => false
      None => true
    }
    match range_error {
      Some(message) =>
        fix_push_action(
          actions,
          "invalid-summary-range",
          sheet_label,
          sid,
          "removed summary: \{message}",
        )
      None =>
        if target_missing {
          fix_push_action(
            actions,
            "dangling-summary-topic",
            sheet_label,
            sid,
            "removed summary: points to missing summary topic '\{summary.topic_id()}'",
          )
        } else {
          let mut final_id = original_id
          if original_id != "" {
            match summary_seen.get(original_id) {
              Some(_) => {
                let replacement = fix_next_unique_id(original_id, summary_taken)
                fix_push_action(
                  actions,
                  "duplicate-summary-id",
                  sheet_label,
                  original_id,
                  "renamed duplicate summary id '\{original_id}' to '\{replacement}'",
                )
                final_id = replacement
                summary_taken.set(replacement, true)
                summary_seen.set(replacement, true)
              }
              None => summary_seen.set(original_id, true)
            }
          }
          if final_id == original_id {
            summaries.push(summary)
          } else {
            summaries.push({ ..summary, id: final_id, })
          }
        }
    }
  }
  let attached : Array[Topic] = []
  for child in topic.children() {
    attached.push(
      fix_topic_walk(child, sheet_label, used_ids, taken_ids, actions),
    )
  }
  let detached : Array[Topic] = []
  for child in topic.detached() {
    detached.push(
      fix_topic_walk(child, sheet_label, used_ids, taken_ids, actions),
    )
  }
  let summary_children : Array[Topic] = []
  for child in topic.summary_children() {
    summary_children.push(
      fix_topic_walk(child, sheet_label, used_ids, taken_ids, actions),
    )
  }
  let next = {
    ..topic,
    id: new_id,
    labels,
    children: attached,
    detached,
    summary_children,
    boundaries,
    summaries,
  }
  fix_rebuild_topic(next)
}

///|
fn fix_relationship_with_id(rel : Relationship, id : String) -> Relationship {
  let next = { ..rel, id, }
  { ..next, raw: relationship_to_content_value(next, "fix:\{id}"), }
}

///|
/// Repair semantic lint errors in a parsed document and return both the fixed
/// document and a deterministic report of every applied action.
pub fn fix_document(document : Document) -> (Document, FixReport) {
  let before = lint_document(document)
  let actions : Array[FixAction] = []
  let fixed_sheets : Array[Sheet] = []
  let used_sheet_ids : Map[String, Bool] = Map([])
  let taken_sheet_ids : Map[String, Bool] = Map([])
  let sheets = document.sheets()
  for sheet in sheets {
    if sheet.id() != "" {
      taken_sheet_ids.set(sheet.id(), true)
    }
  }
  for i = 0; i < sheets.length(); i = i + 1 {
    let sheet = sheets[i]
    let sheet_label = fix_sheet_label(sheet)
    let mut sheet_id = sheet.id()
    if sheet_id != "" {
      match used_sheet_ids.get(sheet_id) {
        Some(_) => {
          let replacement = fix_next_unique_id(sheet_id, taken_sheet_ids)
          fix_push_action(
            actions,
            "duplicate-sheet-id",
            sheet_label,
            sheet_id,
            "renamed duplicate sheet id '\{sheet_id}' to '\{replacement}'",
          )
          sheet_id = replacement
          used_sheet_ids.set(sheet_id, true)
          taken_sheet_ids.set(sheet_id, true)
        }
        None => used_sheet_ids.set(sheet_id, true)
      }
    }
    let used_topic_ids : Map[String, Bool] = Map([])
    let taken_topic_ids : Map[String, Bool] = Map([])
    fix_collect_topic_ids(sheet.root(), taken_topic_ids)
    let fixed_root = fix_topic_walk(
      sheet.root(),
      sheet_label,
      used_topic_ids,
      taken_topic_ids,
      actions,
    )
    let fixed_rels : Array[Relationship] = []
    let used_rel_ids : Map[String, Bool] = Map([])
    let taken_rel_ids : Map[String, Bool] = Map([])
    for rel in sheet.relationships() {
      if rel.id() != "" {
        taken_rel_ids.set(rel.id(), true)
      }
    }
    for rel in sheet.relationships() {
      let rid = rel.id()
      let end1 = rel.end1_id()
      let end2 = rel.end2_id()
      let end1_ok = end1 != "" && used_topic_ids.get(end1) is Some(_)
      let end2_ok = end2 != "" && used_topic_ids.get(end2) is Some(_)
      if !(end1_ok && end2_ok) {
        let missing = StringBuilder()
        if !end1_ok {
          missing.write_string(
            if end1 == "" {
              "end1Id is empty"
            } else {
              "end1Id '\{end1}' does not match any topic"
            },
          )
        }
        if !end2_ok {
          if missing.to_string() != "" {
            missing.write_string("; ")
          }
          missing.write_string(
            if end2 == "" {
              "end2Id is empty"
            } else {
              "end2Id '\{end2}' does not match any topic"
            },
          )
        }
        fix_push_action(
          actions,
          "dangling-relationship",
          sheet_label,
          if rid == "" {
            "-"
          } else {
            rid
          },
          "removed relationship: \{missing.to_string()}",
        )
      } else {
        let mut new_rid = rid
        if rid != "" {
          match used_rel_ids.get(rid) {
            Some(_) => {
              let replacement = fix_next_unique_id(rid, taken_rel_ids)
              fix_push_action(
                actions,
                "duplicate-relationship-id",
                sheet_label,
                rid,
                "renamed duplicate relationship id '\{rid}' to '\{replacement}'",
              )
              new_rid = replacement
              used_rel_ids.set(new_rid, true)
              taken_rel_ids.set(new_rid, true)
              fixed_rels.push(fix_relationship_with_id(rel, new_rid))
            }
            None => {
              used_rel_ids.set(rid, true)
              fixed_rels.push(rel)
            }
          }
        } else {
          fixed_rels.push(rel)
        }
      }
    }
    let next_sheet = {
      ..sheet,
      id: sheet_id,
      root: fixed_root,
      relationships: fixed_rels,
    }
    let rebuilt_sheet = { ..next_sheet, raw: rebuild_sheet_raw(next_sheet), }
    fixed_sheets.push(rebuilt_sheet)
  }
  let fixed_doc : Document = {
    sheets: fixed_sheets,
    raw: sheets_to_content_value(fixed_sheets),
    format: document.format,
  }
  let after = lint_document(fixed_doc)
  let report : FixReport = {
    actions,
    before_errors: before.error_count(),
    before_warnings: before.warning_count(),
    after_errors: after.error_count(),
    after_warnings: after.warning_count(),
  }
  (fixed_doc, report)
}

///|
/// Parse, auto-fix and re-emit an `.xmind` package while preserving binary
/// resource members (`resources/`, `Thumbnails/`, `attachments/`). Returns the
/// fixed package bytes and the repair report, or a readable parse/write error.
pub fn fix_xmind_bytes(bytes : Bytes) -> Result[(Bytes, FixReport), String] {
  match load_document(bytes) {
    Err(message) => Err(message)
    Ok(document) => {
      let (fixed, report) = fix_document(document)
      match fixed.to_xmind_bytes_preserving(bytes) {
        Ok(out) => Ok((out, report))
        Err(message) => Err(message)
      }
    }
  }
}
