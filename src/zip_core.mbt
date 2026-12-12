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
