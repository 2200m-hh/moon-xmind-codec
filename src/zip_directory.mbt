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
fn eocd_fields(data : Bytes) -> (Int32, Int32) raise {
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
          u32le(cd_offset),
          ..,
        ] => {
          guard entries_this_disk == entries_total else {
            fail("Inconsistent entry count in EOCD")
          }
          return (
            entries_total.reinterpret_as_int(),
            cd_offset.reinterpret_as_int(),
          )
        }
        _ => fail("Truncated EOCD record")
      }
    }
  }
  fail("Could not find end of central directory")
}

///|
pub fn eocd_entry_count(data : Bytes) -> Int32 raise {
  let (count, _offset) = eocd_fields(data)
  return count
}

///|
/// Collect names that appear more than once in the ZIP central directory.
/// Called only after the EOCD declared count disagrees with the unique count,
/// so the archive is already known to be defective.
pub fn duplicate_central_names(data : Bytes) -> Array[String] raise {
  let (count, offset) = eocd_fields(data)
  let seen : Map[String, Bool] = Map([])
  let duplicates : Array[String] = []
  let cd_sig : UInt32 = 0x02014b50
  let mut position = offset
  for _ in 0..<count {
    guard position + 46 <= data.length() else {
      fail("Truncated central directory header")
    }
    if data[position:] is [u32le(sig), ..] {
      guard sig == cd_sig else {
        fail("Invalid central directory header signature")
      }
    } else {
      fail("Truncated central directory header")
    }
    if data[position + 28:]
      is [u16le(name_len), u16le(extra_len), u16le(comment_len), ..] {
      let length = name_len.reinterpret_as_int()
      let name_start = position + 46
      let name_end = name_start + length
      guard name_end <= data.length() else {
        fail("Truncated central directory file name")
      }
      let name = @utf8.decode(data[name_start:name_end])
      if seen.contains(name) {
        if !duplicates.contains(name) {
          duplicates.push(name)
        }
      } else {
        seen.set(name, true)
      }
      position = name_end +
        extra_len.reinterpret_as_int() +
        comment_len.reinterpret_as_int()
    } else {
      fail("Truncated central directory header")
    }
  }
  return duplicates
}
