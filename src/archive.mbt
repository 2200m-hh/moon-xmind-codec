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
/// Decompress a member using a dynamically growing buffer and enforce the
/// real byte budget, then verify the CRC-32 stored in the ZIP header.
///
/// The bundled zip library allocates its Inflate buffer from the *declared*
/// uncompressed size with `fixed=true`. A crafted archive can declare a tiny
/// size while carrying a huge deflate stream; that makes the library abort
/// with an uncaught panic instead of a validation error. Decompressing into a
/// dynamic buffer removes the dependency on the declaration: we check the
/// actual output length and the actual checksum ourselves.
fn read_member_bytes(file : @member.File, name : String) -> Bytes raise {
  let raw = file.compressed_bytes_to_bytes()
  let data = match file.compression() {
    Stored => raw
    Deflate => @deflate.inflate(raw[:])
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
  let declared = eocd_entry_count(bytes)
  let archive = @zip.Archive::of_bytes(bytes)
  assert_safe_archive(archive)
  let unique = archive.member_count()
  if declared != unique {
    let names = duplicate_central_names(bytes)
    let detail = if names.is_empty() {
      "names unavailable"
    } else {
      names.join(", ")
    }
    fail(
      "central directory declares \{declared} entries but archive exposes \{unique} unique names; duplicate member names are not allowed: \{detail}",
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
  let info = load_bytes(bytes) catch { error => return Err(error.to_string()) }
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
