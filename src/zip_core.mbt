///|
/// A ZIP member name that violates the package safety policy.
pub struct ZipIssue {
  path : String
  reason : String
}

///|
pub fn ZipIssue::path(self : ZipIssue) -> String {
  self.path
}

///|
pub fn ZipIssue::reason(self : ZipIssue) -> String {
  self.reason
}

///|
pub fn ZipIssue::to_string(self : ZipIssue) -> String {
  "unsafe member \{self.path}: \{self.reason}"
}

///|
pub let max_members : Int32 = 4096

///|
pub let max_single_uncompressed : Int32 = 16 * 1024 * 1024

///|
pub let max_total_uncompressed : Int32 = 64 * 1024 * 1024

///|
fn is_drive_prefixed(name : String) -> Bool {
  name.length() >= 2 && name[1:2] == ":"
}

///|
fn has_parent_segment(name : String) -> Bool {
  for segment in name.split("/") {
    if segment == ".." {
      return true
    }
  }
  false
}

///|
/// Windows strips trailing spaces and dots from path segments. A segment such
/// as `.. ` therefore becomes `..` on disk; trim them before policy checks.
fn trim_trailing_space_or_dot(value : String) -> String {
  let mut end = value.length()
  while end > 0 {
    let ch = value[end - 1:end]
    if ch == " " || ch == "." {
      end = end - 1
    } else {
      break
    }
  }
  value[0:end].to_owned()
}

///|
/// Check a raw central-directory name before `@fpath.Fpath` normalizes it.
///
/// The library normalizes `\` to `/`, truncates at NUL and may trim trailing
/// spaces/dots. Checking only the normalized name lets those raw forms pass;
/// this validator applies the same policy to the bytes the ZIP actually
/// contains.
fn raw_name_issue(name : String) -> String? {
  if name.length() == 0 {
    return Some("empty member name")
  }
  if name.has_prefix("/") {
    return Some("absolute path")
  }
  if is_drive_prefixed(name) {
    return Some("drive-letter path")
  }
  if name.contains("\\") {
    return Some("backslash in member name")
  }
  if name.contains(":") {
    return Some("colon in member name")
  }
  for ch in name {
    if ch.to_int() < 0x20 {
      return Some("control character in member name")
    }
  }
  let segments : Array[String] = []
  for segment in name.split("/") {
    segments.push(segment.to_owned())
  }
  for i = 0; i < segments.length(); i = i + 1 {
    let segment = segments[i]
    if segment == "" {
      // A single trailing slash denotes a directory; interior empty segments
      // and empty names are ambiguous and rejected.
      if i == segments.length() - 1 && name.has_suffix("/") {
        continue
      }
      return Some("empty path segment")
    }
    if segment == "." || segment == ".." {
      return Some("parent-directory segment")
    }
    let trimmed = trim_trailing_space_or_dot(segment)
    if trimmed != segment {
      return Some("trailing space or dot in path segment")
    }
    if trimmed == "." || trimmed == ".." {
      return Some("parent-directory segment")
    }
  }
  None
}

///|
/// Validate raw names from the physical central directory. This runs before
/// the ZIP library can normalize names, so a backslash/NUL/trailing-space
/// spelling cannot reach the normalized-name validator.
pub fn validate_physical_names(entries : Array[PhysicalEntry]) -> Unit raise {
  for entry in entries {
    match raw_name_issue(entry.name) {
      Some(reason) => fail("unsafe member \{entry.name}: \{reason}")
      None => ()
    }
  }
}

///|
fn entry_uncompressed_size(entry : @member.Member) -> Int32 {
  match entry.kind() {
    @member.File(file) => file.decompressed_size().to_int()
    @member.Dir => 0
  }
}

///|
/// Check member names and resource limits before extracting anything.
///
/// The policy rejects absolute paths, drive letters, backslashes, `..`
/// segments, empty names, too many members, very large members and oversized
/// total uncompressed content.
///
/// Note on duplicate names: the ZIP library indexes members by name before
/// this runs, so a repeated name is collapsed to one entry and the duplicate
/// check below is effectively unreachable for archives parsed from bytes.
/// `load_bytes` compares the EOCD entry count with the parsed member count so
/// that such a collapse is rejected before an archive is accepted. This check
/// is kept as a guard for archives constructed through other sources.
pub fn validate_archive(archive : @zip.Archive) -> Array[ZipIssue] {
  let issues : Array[ZipIssue] = []
  let count = archive.member_count().to_int()
  if count > max_members {
    issues.push({
      path: "<archive>",
      reason: "member count \{count} exceeds limit \{max_members}",
    })
  }
  let seen : Map[String, Bool] = Map([])
  let mut total = 0
  for entry in archive.to_array() {
    let name = entry.path().to_string()
    if name.length() == 0 {
      issues.push({ path: "<empty>", reason: "empty member name", })
    }
    if name.has_prefix("/") {
      issues.push({ path: name, reason: "absolute path", })
    }
    if is_drive_prefixed(name) {
      issues.push({ path: name, reason: "drive-letter path", })
    }
    if name.contains("\\") {
      issues.push({ path: name, reason: "backslash in member name", })
    }
    if has_parent_segment(name) {
      issues.push({ path: name, reason: "parent-directory segment", })
    }
    if seen.contains(name) {
      issues.push({ path: name, reason: "duplicate member name", })
    } else {
      seen.set(name, true)
    }
    let size = entry_uncompressed_size(entry)
    if size > max_single_uncompressed {
      issues.push({
        path: name,
        reason: "uncompressed size \{size} exceeds per-member limit",
      })
    }
    total = total + size
  }
  if total > max_total_uncompressed {
    issues.push({
      path: "<archive>",
      reason: "total uncompressed size \{total} exceeds limit",
    })
  }
  issues
}

///|
pub fn assert_safe_archive(archive : @zip.Archive) -> Unit raise {
  let issues = validate_archive(archive)
  if issues.length() > 0 {
    fail(issues[0].to_string())
  }
}
