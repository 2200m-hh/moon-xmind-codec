///|
/// Detected storage format inside an .xmind ZIP package.
pub(all) enum PackageFormat {
  Json
  Xml
}

///|
/// Minimal loaded package used by the feasibility spike.
pub struct PackageInfo {
  format : PackageFormat
  content : String
  member_count : Int32
}

///|
pub fn PackageFormat::name(self : PackageFormat) -> String {
  match self {
    Json => "content.json"
    Xml => "content.xml"
  }
}

///|
pub fn PackageInfo::format(self : PackageInfo) -> PackageFormat {
  self.format
}

///|
pub fn PackageInfo::content(self : PackageInfo) -> String {
  self.content
}

///|
pub fn PackageInfo::member_count(self : PackageInfo) -> Int32 {
  self.member_count
}

///|
fn has_member(archive : @zip.Archive, name : String) -> Bool {
  archive.mem(@fpath.Fpath(name))
}

///|
/// Decompress a member under a hard streaming output budget, then verify the
/// CRC-32 stored in the ZIP header.
///
/// Decoding uses `moonbitlang/core/compress/flate` with `max_output_bytes` set
/// to `max_single_uncompressed`: the byte budget is checked before each output
/// chunk is emitted, so a forged header declaring a tiny size (or a compressed
/// bomb) is stopped during decoding instead of inflating to full size first.
/// Unlike `bobzhang/zip/deflate`, which calls `panic` on corrupt Huffman codes
/// (bypassing `catch`), `core/compress/flate` raises catchable `InflateError`
/// values so malformed packages surface as normal validation errors.
fn read_member_bytes(file : @member.File, name : String) -> Bytes raise {
  // The library allocates an array from the declared compressed size. A
  // malformed header can make that value negative and throw an uncaught
  // RangeError, so reject it before the allocation is attempted.
  let declared_compressed = file.compressed_size()
  if declared_compressed < 0 ||
    declared_compressed > file.compressed_bytes().length() {
    fail("invalid compressed size for member: " + name)
  }
  let raw = file.compressed_bytes_to_bytes()
  let data = match file.compression() {
    Stored => raw
    Deflate =>
      @flate.inflate_exact(raw[:], max_output_bytes=max_single_uncompressed) catch {
        error => fail("cannot inflate member \{name}: \{error.to_string()}")
      }
    _ => fail("unsupported compression for member: " + name)
  }
  let size = data.length()
  if size > max_single_uncompressed {
    fail(
      "member \{name} expands to \{size} bytes, exceeding limit \{max_single_uncompressed}",
    )
  }
  let found = @crc32.bytes_crc32(data[:])
  if found != file.decompressed_crc32() {
    fail(
      "CRC-32 mismatch for member \{name}: expected \{file.decompressed_crc32()}, found \{found}",
    )
  }
  data
}

///|
fn read_member_text(archive : @zip.Archive, name : String) -> String raise {
  let entry = match archive.find(@fpath.Fpath(name)) {
    Some(m) => m
    None => fail("missing ZIP member: " + name)
  }
  match entry.kind() {
    @member.File(file) => @utf8.decode(read_member_bytes(file, name))
    @member.Dir => fail("ZIP member is a directory: " + name)
  }
}

///|
/// Load an .xmind package from bytes.
///
/// Modern packages carry `content.json`; legacy packages carry `content.xml`.
/// A modern package may also contain a placeholder `content.xml`, so JSON wins.
pub fn load_bytes(bytes : Bytes) -> PackageInfo raise {
  // Inspect the physical central directory before the library sees the bytes:
  // its EOCD-derived entry count can be forged and its Map collapses duplicate
  // names. Physical bounds are validated with unsigned arithmetic so declared
  // sizes like 0xFFFFFFF0 cannot become negative Int32 allocation lengths.
  let physical = scan_central_directory(bytes)
  validate_physical_names(physical)
  validate_local_headers(bytes, physical)
  let declared = eocd_entry_count(bytes)
  let duplicates = duplicate_physical_names(physical)
  if !duplicates.is_empty() {
    fail("duplicate member names are not allowed: \{duplicates.join(", ")}")
  }
  let archive = @zip.Archive::of_bytes(bytes)
  assert_safe_archive(archive)
  let unique = archive.member_count()
  if declared != physical.length() || unique != physical.length() {
    fail(
      "ZIP member counts disagree: EOCD declares \{declared}, central directory contains \{physical.length()}, archive exposes \{unique}",
    )
  }
  let format = if has_member(archive, "content.json") {
    PackageFormat::Json
  } else if has_member(archive, "content.xml") {
    PackageFormat::Xml
  } else {
    fail("not an .xmind package: missing content.json/content.xml")
  }
  let content = read_member_text(archive, format.name())
  { format, content, member_count: archive.member_count().to_int(), }
}

///|
/// RFC 8785-style canonical SHA-256 of a modern `content.json` document.
pub fn fingerprint_json(text : String) -> String raise {
  match canonical_digest(text) {
    Ok(digest) => digest
    Err(message) => fail(message)
  }
}

///|
pub fn fingerprint(info : PackageInfo) -> String raise {
  match info.format {
    Json => fingerprint_json(info.content)
    Xml =>
      match parse_legacy_document(info.content) {
        Ok(document) => fingerprint_json(document.to_json_string())
        Err(message) => fail(message)
      }
  }
}

///|
/// Parse the logical document. Legacy content.xml is projected into the same
/// Topic tree as modern content.json, so callers share one model.
pub fn load_document(bytes : Bytes) -> Result[Document, String] {
  let info = load_bytes(bytes) catch {
    error => return Err(clean_report_error(error.to_string()))
  }
  match info.format {
    Json => parse_document(info.content)
    Xml => parse_legacy_document(info.content)
  }
}

///|
/// Run structural checks: ZIP safety, format detection, JSON parse, topic tree.
pub fn check_bytes(bytes : Bytes) -> Result[String, String] {
  match load_document(bytes) {
    Ok(document) => {
      let sheets = document.sheets().length()
      let topics = document.topic_count()
      let relationships = document.relationship_count()
      Ok(
        "check: PASS format=\{document.format().name()} sheets=\{sheets} topics=\{topics} relationships=\{relationships}",
      )
    }
    Err(message) => Err("check: FAIL " + message)
  }
}

///|
/// Compact summary for the CLI.
pub fn summary(path : String, info : PackageInfo) -> String raise {
  let digest = fingerprint(info)
  let format = info.format.name()
  let count = info.member_count
  let structure = match info.format {
    Json =>
      match parse_document(info.content) {
        Ok(document) =>
          "sheets=\{document.sheets().length()} topics=\{document.topic_count()} depth=\{document.max_depth()} relationships=\{document.relationship_count()}"
        Err(message) => "document-error=\{message}"
      }
    Xml =>
      match parse_legacy_document(info.content) {
        Ok(document) =>
          "sheets=\{document.sheets().length()} topics=\{document.topic_count()} depth=\{document.max_depth()} relationships=\{document.relationship_count()}"
        Err(message) => "document-error=\{message}"
      }
  }
  "path=\{path} format=\{format} members=\{count} \{structure} digest=\{digest}"
}
