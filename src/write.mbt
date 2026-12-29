// Native modern `.xmind` writer.
//
// Every parsed `Document` (modern `content.json`, legacy `content.xml`, or
// Markdown import) carries a unified modern-JSON `raw` projection. Serialization
// starts from that `raw` object so unknown fields (theme, extensions, style,
// structureClass, etc.) survive, then overlays the current model fields so edits
// made through the builder API take effect. Placeholder nulls produced by the
// legacy/Markdown adapters (`href: null`, `notes: null`, empty child arrays) are
// normalized into omitted keys that match XMind's own `content.json` style.
//
// Output packages contain three DEFLATE members with fixed DOS timestamps:
// `content.json` (canonical JSON text), `metadata.json` and `manifest.json`.
// Given the same `Document`, bytes are deterministic and can be reloaded by
// `load_bytes` / `load_document` and opened as a standard ZIP archive.

///|
/// Copy an existing JSON object into a fresh mutable map (empty if not an object).
fn json_object_copy(raw : @json.Json) -> Map[String, @json.Json] {
  let map : Map[String, @json.Json] = Map([])
  match raw {
    @json.Object(obj) =>
      for key, value in obj {
        map.set(key, value)
      }
    _ => ()
  }
  map
}

///|
/// Ensure the object has a non-empty `id`. Missing ids are derived
/// deterministically from a structural seed so repeated writes are byte-stable
/// and never depend on random UUIDs or clock time.
fn set_stable_id(
  map : Map[String, @json.Json],
  current : String,
  seed : String,
) -> Unit {
  if current != "" {
    map.set("id", @json.Json::string(current))
  } else {
    let digest = sha256_hex(@utf8.encode("moon-xmind-codec/id:" + seed))
    map.set("id", @json.Json::string(digest[0:24].to_owned()))
  }
}

///|
fn json_string_array(items : Array[String]) -> @json.Json {
  let values : Array[@json.Json] = []
  for item in items {
    values.push(@json.Json::string(item))
  }
  @json.Json::array(values)
}

///|
/// Plain-text notes value in XMind's modern JSON shape.
fn plain_notes_json(text : String) -> @json.Json {
  let plain : Map[String, @json.Json] = Map([])
  plain.set("content", @json.Json::string(text))
  let notes : Map[String, @json.Json] = Map([])
  notes.set("plain", @json.Json::object(plain))
  @json.Json::object(notes)
}

///|
/// Preserve a topic's original rich notes payload (`realHTML`, `html`, `ops`,
/// or extra `plain` keys) while its plain text is unchanged. XMind keeps
/// formatting in these sibling fields; rebuilding `notes` from `plain` alone
/// would silently discard rich text on every re-export. Once the plain text is
/// edited, stale rich markup no longer matches it, so a plain-only payload is
/// written instead.
fn preserved_notes_json(raw_notes : @json.Json?, text : String) -> @json.Json {
  match raw_notes {
    Some(@json.Object(note_map)) =>
      match note_map.get("plain") {
        Some(@json.Object(plain)) =>
          match plain.get("content") {
            Some(@json.String(previous)) =>
              if previous == text {
                @json.Json::object(note_map)
              } else {
                plain_notes_json(text)
              }
            _ => plain_notes_json(text)
          }
        _ => plain_notes_json(text)
      }
    _ => plain_notes_json(text)
  }
}

///|
fn raw_marker_id(item : @json.Json) -> String? {
  match item {
    @json.Object(map) =>
      match map.get("markerId") {
        Some(@json.String(value)) => Some(value)
        _ => None
      }
    _ => None
  }
}

///|
/// Rebuild marker objects from the current marker id list, reusing the raw
/// object with the same `markerId` (not the same array index). Unknown marker
/// attributes such as colors survive reordering, and changing marker ids no
/// longer leaks attributes from whichever raw marker happened to share an index.
fn marker_items_json(
  markers : Array[String],
  raw_markers : @json.Json?,
) -> @json.Json {
  let raw_items = match raw_markers {
    Some(@json.Array(items)) => items
    _ => []
  }
  let used : Map[Int32, Bool] = Map([])
  let result : Array[@json.Json] = []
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
    let entry : Map[String, @json.Json] = if found >= 0 {
      used.set(found, true)
      json_object_copy(raw_items[found])
    } else {
      Map([])
    }
    entry.set("markerId", @json.Json::string(marker_id))
    result.push(@json.Json::object(entry))
  }
  @json.Json::array(result)
}

///|
fn topic_child_list_json(
  children : Array[Topic],
  seed_prefix : String,
  depth : Int32,
) -> @json.Json {
  let items : Array[@json.Json] = []
  for i = 0; i < children.length(); i = i + 1 {
    items.push(
      topic_to_content_value(children[i], "\{seed_prefix}:\{i}", depth + 1),
    )
  }
  @json.Json::array(items)
}

///|
fn boundary_to_content_value(boundary : Boundary) -> @json.Json {
  let map = json_object_copy(boundary.raw())
  if boundary.id() != "" {
    map.set("id", @json.Json::string(boundary.id()))
  }
  map.set("title", @json.Json::string(boundary.title()))
  map.set("range", @json.Json::string(boundary.range()))
  @json.Json::object(map)
}

///|
fn summary_to_content_value(summary : Summary) -> @json.Json {
  let map = json_object_copy(summary.raw())
  if summary.id() != "" {
    map.set("id", @json.Json::string(summary.id()))
  }
  map.set("range", @json.Json::string(summary.range()))
  map.set("topicId", @json.Json::string(summary.topic_id()))
  @json.Json::object(map)
}

///|
fn relationship_to_content_value(
  rel : Relationship,
  seed : String,
) -> @json.Json {
  let map = json_object_copy(rel.raw())
  set_stable_id(map, rel.id(), seed)
  map.set("end1Id", @json.Json::string(rel.end1_id()))
  map.set("end2Id", @json.Json::string(rel.end2_id()))
  map.set("title", @json.Json::string(rel.title()))
  @json.Json::object(map)
}

///|
fn topic_to_content_value(
  topic : Topic,
  seed : String,
  depth : Int32,
) -> @json.Json {
  let map = json_object_copy(topic.raw())
  set_stable_id(map, topic.id(), seed)
  map.set("title", @json.Json::string(topic.title()))
  match topic.notes() {
    Some(text) if text != "" =>
      map.set("notes", preserved_notes_json(map.get("notes"), text))
    _ =>
      match map.get("notes") {
        Some(@json.Object(_)) => ()
        Some(_) => map.remove("notes")
        None => ()
      }
  }
  match topic.href() {
    Some(href) if href != "" => map.set("href", @json.Json::string(href))
    _ => map.remove("href")
  }
  if topic.labels().length() > 0 {
    map.set("labels", json_string_array(topic.labels()))
  } else {
    map.remove("labels")
  }
  if topic.markers().length() > 0 {
    map.set("markers", marker_items_json(topic.markers(), map.get("markers")))
  } else {
    map.remove("markers")
  }
  if topic.boundaries().length() > 0 {
    let items : Array[@json.Json] = []
    for boundary in topic.boundaries() {
      items.push(boundary_to_content_value(boundary))
    }
    map.set("boundaries", @json.Json::array(items))
  } else {
    map.remove("boundaries")
  }
  if topic.summaries().length() > 0 {
    let items : Array[@json.Json] = []
    for summary in topic.summaries() {
      items.push(summary_to_content_value(summary))
    }
    map.set("summaries", @json.Json::array(items))
  } else {
    map.remove("summaries")
  }
  let children_map = match map.get("children") {
    Some(value) => json_object_copy(value)
    None => Map([])
  }
  if topic.children().length() > 0 {
    children_map.set(
      "attached",
      topic_child_list_json(topic.children(), "\{seed}/a", depth),
    )
  } else {
    children_map.remove("attached")
  }
  if topic.detached().length() > 0 {
    children_map.set(
      "detached",
      topic_child_list_json(topic.detached(), "\{seed}/d", depth),
    )
  } else {
    children_map.remove("detached")
  }
  if topic.summary_children().length() > 0 {
    children_map.set(
      "summary",
      topic_child_list_json(topic.summary_children(), "\{seed}/s", depth),
    )
  } else {
    children_map.remove("summary")
  }
  if children_map.is_empty() {
    map.remove("children")
  } else {
    map.set("children", @json.Json::object(children_map))
  }
  @json.Json::object(map)
}

///|
fn sheets_to_content_value(sheets : Array[Sheet]) -> @json.Json {
  let items : Array[@json.Json] = []
  for i = 0; i < sheets.length(); i = i + 1 {
    let sheet = sheets[i]
    let map = json_object_copy(sheet.raw())
    set_stable_id(map, sheet.id(), "sheet:\{i}")
    map.set("title", @json.Json::string(sheet.title()))
    map.set(
      "rootTopic",
      topic_to_content_value(sheet.root(), "sheet:\{i}/root", 1),
    )
    if sheet.relationships().length() > 0 {
      let rels : Array[@json.Json] = []
      for j = 0; j < sheet.relationships().length(); j = j + 1 {
        rels.push(
          relationship_to_content_value(
            sheet.relationships()[j],
            "sheet:\{i}/rel:\{j}",
          ),
        )
      }
      map.set("relationships", @json.Json::array(rels))
    } else {
      map.remove("relationships")
    }
    items.push(@json.Json::object(map))
  }
  @json.Json::array(items)
}

///|
/// Serialize a `Document` to canonical modern XMind `content.json` text.
///
/// Unknown fields from the original `raw` JSON are preserved; model fields are
/// overlaid; missing ids receive deterministic SHA-256-derived ids; adapter
/// placeholder nulls and empty optional arrays are omitted. Object keys are
/// emitted in canonical UTF-16 order, so `fingerprint` of a package written with
/// `to_xmind_bytes(document)` equals `canonical_digest(to_xmind_json(document))`.
pub fn to_xmind_json(document : Document) -> String {
  canonical_json_inner(sheets_to_content_value(document.sheets()))
}

///|
/// Compress `data` with core `compress/flate` (differential-tested against
/// zlib) and wrap it as a DEFLATE ZIP member. `bobzhang/zip@0.1.4`'s built-in
/// `deflate_of_bytes` emits invalid dynamic Huffman code-length sets for some
/// inputs (rejected by zlib), so we build the `File` from core's raw stream and
/// compute CRC-32 over the uncompressed payload ourselves.
fn make_deflate_member_file(data : Bytes) -> @file.File raise {
  let compressed = @flate.deflate_all(data[:])
  let crc = @crc32.bytes_crc32(data[:])
  @file.File::make(
    compressed,
    0,
    compressed.length(),
    @types.Compression::Deflate,
    data.length(),
    crc,
  )
}

///|
fn add_zip_text_member(
  archive : @zip.Archive,
  name : String,
  text : String,
) -> Unit raise {
  let data = @utf8.encode(text)
  if data.length() > max_single_uncompressed {
    fail(
      "member \{name} expands to \{data.length()} bytes, exceeding limit \{max_single_uncompressed}",
    )
  }
  let file = make_deflate_member_file(data)
  archive.add(@member.Member::make(@fpath.Fpath(name), @member.File(file)))
}

///|
/// True for non-core package members that carry binary resources and can be
/// carried through a modern re-pack: XMind stores pasted images / attachments
/// under `resources/` and previews under `Thumbnails/` (legacy packages use
/// `attachments/`). Stale core files (`content.xml`, `metadata.json`, ...) and
/// `Revisions/` snapshots are intentionally never preserved.
fn is_preservable_asset_name(name : String) -> Bool {
  name.has_prefix("resources/") ||
  name.has_prefix("Thumbnails/") ||
  name.has_prefix("attachments/")
}

///|
/// Read binary resource members from an already validated package. Unreadable
/// or oversized optional assets are skipped instead of failing the logical
/// conversion; the core archive checks still gate the input package itself.
fn collect_preserved_assets(bytes : Bytes) -> Array[(String, Bytes)] {
  let assets : Array[(String, Bytes)] = []
  let archive = @zip.Archive::of_bytes(bytes) catch { _ => return assets }
  for entry in archive.to_array() {
    let name = entry.path().to_string()
    if is_preservable_asset_name(name) {
      match entry.kind() {
        @member.File(file) => {
          let data : Bytes? = try read_member_bytes(file, name) catch {
            _ => None
          } noraise {
            value => Some(value)
          }
          match data {
            Some(value) => assets.push((name, value))
            None => ()
          }
        }
        @member.Dir => ()
      }
    }
  }
  assets
}

///|
fn add_zip_bytes_member(
  archive : @zip.Archive,
  name : String,
  data : Bytes,
) -> Unit raise {
  if data.length() > max_single_uncompressed {
    fail(
      "member \{name} expands to \{data.length()} bytes, exceeding limit \{max_single_uncompressed}",
    )
  }
  let file = make_deflate_member_file(data)
  archive.add(@member.Member::make(@fpath.Fpath(name), @member.File(file)))
}

///|
fn build_manifest_json(assets : Array[(String, Bytes)]) -> String raise {
  let entries : Map[String, @json.Json] = Map([])
  let empty : @json.Json = @json.Json::object(Map([]))
  entries.set("content.json", empty)
  entries.set("metadata.json", empty)
  entries.set("manifest.json", empty)
  for i = 0; i < assets.length(); i = i + 1 {
    entries.set(assets[i].0, empty)
  }
  let manifest = @json.Json::object(
    Map([("file-entries", @json.Json::object(entries))]),
  )
  canonical_json(manifest)
}

///|
/// Shared package encoder. Core files are always freshly emitted; preserved
/// resource members are appended as deterministic DEFLATE entries and listed
/// in `manifest.json` `file-entries`.
fn write_xmind_package(
  document : Document,
  assets : Array[(String, Bytes)],
) -> Bytes raise {
  if document.sheets().length() == 0 {
    fail("cannot write an .xmind document with no sheets")
  }
  if document.max_depth() > max_topic_depth {
    fail("topic nesting depth exceeds limit \{max_topic_depth}")
  }
  let archive = @zip.Archive::empty()
  add_zip_text_member(archive, "content.json", to_xmind_json(document))
  add_zip_text_member(
    archive,
    "metadata.json",
    "{\"creator\":{\"name\":\"moon-xmind-codec\",\"version\":\"\{version()}\"},\"dataStructureVersion\":\"3\"}",
  )
  add_zip_text_member(archive, "manifest.json", build_manifest_json(assets))
  for i = 0; i < assets.length(); i = i + 1 {
    add_zip_bytes_member(archive, assets[i].0, assets[i].1)
  }
  archive.to_bytes()
}

///|
/// Encode a `Document` as a complete, standard `.xmind` ZIP package in memory.
///
/// The package contains DEFLATE-compressed `content.json`, `metadata.json` and
/// `manifest.json` with fixed DOS timestamps and canonical `content.json` bytes,
/// so encoding the same `Document` twice produces byte-identical output on every
/// backend (native, js, wasm and wasm-gc). Works in memory only and never touches
/// the filesystem, so browser/WebAssembly callers can use it directly.
pub fn to_xmind_bytes(document : Document) -> Bytes raise {
  write_xmind_package(document, [])
}

///|
/// Encode a `Document` as a `.xmind` package without raising exceptions.
pub fn document_to_xmind_bytes(document : Document) -> Result[Bytes, String] {
  let bytes = to_xmind_bytes(document) catch {
    error =>
      return Err(
        "write .xmind failed: " + clean_report_error(error.to_string()),
      )
  }
  Ok(bytes)
}

///|
/// Convert Markdown in the subset produced by `to_markdown` (or hand-written
/// `# Sheet` + `- Topic` outlines with `@` metadata lines) into a complete
/// modern `.xmind` package. Returns a readable `Err` message on invalid input.
pub fn markdown_to_xmind_bytes(markdown : String) -> Result[Bytes, String] {
  match from_markdown(markdown) {
    Err(message) => Err(message)
    Ok(document) => document_to_xmind_bytes(document)
  }
}

///|
/// Convert any readable `.xmind` package (modern `content.json` or legacy
/// `content.xml`) into a freshly written modern `content.json` `.xmind` package.
/// Legacy XML structure is projected into the unified tree first; unknown
/// fields present in modern `content.json` are preserved through `raw`, and
/// binary resource members (`resources/`, `Thumbnails/`, `attachments/`) from
/// the original package are carried through and listed in `manifest.json`.
pub fn convert_xmind_bytes(bytes : Bytes) -> Result[Bytes, String] {
  match load_document(bytes) {
    Err(message) => Err(message)
    Ok(document) => {
      let assets = collect_preserved_assets(bytes)
      let out = write_xmind_package(document, assets) catch {
        error =>
          return Err(
            "write .xmind failed: " + clean_report_error(error.to_string()),
          )
      }
      Ok(out)
    }
  }
}

///|
/// Method form of `to_xmind_bytes`: encode this document as a modern `.xmind`.
pub fn Document::to_xmind_bytes(self : Document) -> Bytes raise {
  to_xmind_bytes(self)
}

///|
/// Encode this document as a modern `.xmind` while carrying over binary
/// resource members (`resources/`, `Thumbnails/`, `attachments/`) from the
/// `original` package bytes. Used when a parsed document was edited and should
/// keep its images/thumbnail. Returns a readable `Err` on write failure.
pub fn Document::to_xmind_bytes_preserving(
  self : Document,
  original : Bytes,
) -> Result[Bytes, String] {
  let assets = collect_preserved_assets(original)
  let out = write_xmind_package(self, assets) catch {
    error =>
      return Err(
        "write .xmind failed: " + clean_report_error(error.to_string()),
      )
  }
  Ok(out)
}

///|
/// Method form of `to_xmind_json`: canonical `content.json` text of this document.
pub fn Document::to_xmind_json(self : Document) -> String {
  to_xmind_json(self)
}
