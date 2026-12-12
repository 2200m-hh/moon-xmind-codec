///|
/// Read the member count declared in the ZIP end-of-central-directory record.
///
/// `bobzhang/zip` stores members in a `Map[Fpath, Member]`: `Archive::add`
/// replaces an existing path and `Archive::of_bytes` therefore silently
/// collapses duplicate central-directory names. Reading the EOCD count before
/// handing the bytes to that library lets us detect the collapse instead of
/// accepting a package whose central directory disagrees with its members.
///
/// The parser deliberately mirrors the library's own EOCD rules (no ZIP64,
/// no multi-disk archives), so anything the library would accept is covered.
const ZIP_EOCD_SIG : UInt32 = 0x06054b50

///|
pub fn eocd_entry_count(data : Bytes) -> Int32 raise {
  let len = data.length()
  guard len >= 22 else {
    fail("File too small to contain EOCD (minimum 22 bytes)")
  }
  let search_start = if len > 65557 { len - 65557 } else { 0 }
  for i = len - 22; i >= search_start; i = i - 1 {
    if data[i:] is [u32le(ZIP_EOCD_SIG), .. next] {
      match next {
        [
          u16le(_disk),
          u16le(_cd_disk),
          u16le(entries_this_disk),
          u16le(entries_total),
          u32le(_cd_size),
          u32le(_cd_offset),
          ..,
        ] => {
          guard entries_this_disk == entries_total else {
            fail("Inconsistent entry count in EOCD")
          }
          return entries_total.reinterpret_as_int()
        }
        _ => fail("Truncated EOCD record")
      }
    }
  }
  fail("Could not find end of central directory")
}
