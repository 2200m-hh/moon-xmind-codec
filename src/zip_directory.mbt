///|
/// Low-level ZIP central-directory inspection performed BEFORE handing bytes
/// to the `bobzhang/zip` library. The library trusts the EOCD entry count and
/// indexes members by name in a Map, so a forged EOCD count or a repeated name
/// can make it parse a different set of members than a standard ZIP reader.
///
/// We therefore scan the physical central directory ourselves (bounded by the
/// EOCD-declared cd_size and the buffer length, with a hard member cap), then
/// require the physical count, the EOCD-declared count and the library's unique
/// member count to agree. All size/offset arithmetic uses unsigned integers so
/// that declared values such as 0xFFFFFFF0 cannot become negative Int32s.
///
/// The parser deliberately mirrors the library's own EOCD rules (no ZIP64,
/// no multi-disk archives), so anything the library would accept is covered.
const ZIP_EOCD_SIG : UInt32 = 0x06054b50

///|
const ZIP_CENTRAL_SIG : UInt32 = 0x02014b50

///|
const ZIP_LOCAL_SIG : UInt32 = 0x04034b50

///|
const MAX_PHYSICAL_ENTRIES : Int32 = 4097

///|
/// One physical central-directory entry as raw, unsigned fields.
pub struct PhysicalEntry {
  name : String
  compressed_size : UInt32
  local_offset : UInt32
}

///|
pub fn PhysicalEntry::name(self : PhysicalEntry) -> String {
  self.name
}

///|
fn eocd_fields(data : Bytes) -> (UInt32, UInt32, UInt32) raise {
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
          u32le(cd_size),
          u32le(cd_offset),
          ..,
        ] => {
          guard entries_this_disk == entries_total else {
            fail("Inconsistent entry count in EOCD")
          }
          return (entries_total, cd_offset, cd_size)
        }
        _ => fail("Truncated EOCD record")
      }
    }
  }
  fail("Could not find end of central directory")
}

///|
/// EOCD-declared entry count (for reporting only; never used as a scan bound).
pub fn eocd_entry_count(data : Bytes) -> Int32 raise {
  let (count, _offset, _size) = eocd_fields(data)
  return count.to_uint64().to_int()
}

///|
/// Scan the physical central directory from cd_offset, following signatures
/// rather than the EOCD count. Stops at the first non-central signature, at
/// cd_offset + cd_size, or at the hard cap, whichever comes first.
pub fn scan_central_directory(data : Bytes) -> Array[PhysicalEntry] raise {
  let (_declared, cd_offset_u, cd_size_u) = eocd_fields(data)
  let len = data.length()
  let cd_start_u64 = cd_offset_u.to_uint64()
  let cd_end_u64 = cd_start_u64 + cd_size_u.to_uint64()
  guard cd_start_u64 <= len.to_uint64() && cd_end_u64 <= len.to_uint64() else {
    fail("Central directory bounds out of range")
  }
  let cd_end = cd_end_u64.to_int()
  let entries : Array[PhysicalEntry] = []
  let mut position = cd_start_u64.to_int()
  for _ in 0..<MAX_PHYSICAL_ENTRIES {
    if position >= cd_end {
      break
    }
    guard position + 46 <= len && position + 46 <= cd_end else {
      fail("Truncated central directory header")
    }
    if data[position:] is [u32le(sig), ..] {
      guard sig == ZIP_CENTRAL_SIG else { break }
    } else {
      break
    }
    // Header layout: compressed_size +20, name_len +28, extra_len +30,
    // comment_len +32, local-header offset +42.
    let compressed_size = match data[position + 20:] {
      [u32le(v), ..] => v
      _ => fail("Truncated central directory compressed size")
    }
    let name_len = match data[position + 28:] {
      [u16le(v), ..] => v
      _ => fail("Truncated central directory name length")
    }
    let extra_len = match data[position + 30:] {
      [u16le(v), ..] => v
      _ => fail("Truncated central directory extra length")
    }
    let comment_len = match data[position + 32:] {
      [u16le(v), ..] => v
      _ => fail("Truncated central directory comment length")
    }
    let local_offset = match data[position + 42:] {
      [u32le(v), ..] => v
      _ => fail("Truncated central directory local offset")
    }
    let name_len_i = name_len.to_uint64().to_int()
    let extra_len_i = extra_len.to_uint64().to_int()
    let comment_len_i = comment_len.to_uint64().to_int()
    let name_start = position + 46
    let name_end = name_start + name_len_i
    guard name_end <= len && name_end <= cd_end else {
      fail("Truncated central directory file name")
    }
    let name = @utf8.decode(data[name_start:name_end])
    entries.push({ name, compressed_size, local_offset, })
    let next = name_end + extra_len_i + comment_len_i
    guard next > position && next <= cd_end && next <= len else {
      fail("Invalid central directory entry length")
    }
    position = next
  }
  guard entries.length() < MAX_PHYSICAL_ENTRIES else {
    fail("Too many central directory entries")
  }
  entries
}

///|
/// Validate the physical bounds of every entry's local header and compressed
/// payload before the ZIP library allocates any buffer from declared sizes.
pub fn validate_local_headers(
  data : Bytes,
  entries : Array[PhysicalEntry],
) -> Unit raise {
  let len_u = data.length().to_uint64()
  let (_eocd_count, cd_off_u, cd_size_u) = eocd_fields(data)
  let cd_start_u = cd_off_u.to_uint64()
  let cd_end_u = cd_start_u + cd_size_u.to_uint64()
  guard cd_start_u <= len_u && cd_end_u <= len_u else {
    fail("Central directory bounds out of range")
  }
  let spans : Array[(UInt64, UInt64)] = []
  for entry in entries {
    let off_u = entry.local_offset.to_uint64()
    guard off_u + 30 <= len_u else {
      fail("Local header offset out of range for member \{entry.name}")
    }
    let off = off_u.to_int()
    if data[off:] is [u32le(sig), ..] {
      guard sig == ZIP_LOCAL_SIG else {
        fail("Invalid local file header signature for member \{entry.name}")
      }
    } else {
      fail("Truncated local file header for member \{entry.name}")
    }
    let local_name_len = match data[off + 26:] {
      [u16le(v), ..] => v
      _ =>
        fail("Truncated local file header name length for member \{entry.name}")
    }
    let local_extra_len = match data[off + 28:] {
      [u16le(v), ..] => v
      _ =>
        fail(
          "Truncated local file header extra length for member \{entry.name}",
        )
    }
    let data_start = off_u +
      30 +
      local_name_len.to_uint64() +
      local_extra_len.to_uint64()
    let size_u = entry.compressed_size.to_uint64()
    guard size_u <= len_u else {
      fail("Invalid compressed size for member \{entry.name}")
    }
    guard data_start + size_u <= len_u else {
      fail("Compressed payload out of range for member \{entry.name}")
    }
    // The local header filename must match the central directory filename byte
    // for byte. UTF-8 decoding is injective, so comparing decoded strings also
    // compares the raw bytes. Without this, `../` or a backslash name hidden in
    // only the local header passes physical-name checks.
    let local_name_start = (off_u + 30).to_int()
    let local_name_end = local_name_start + local_name_len.to_uint64().to_int()
    let local_name = @utf8.decode(data[local_name_start:local_name_end])
    guard local_name == entry.name else {
      fail("Local header file name mismatch for member \{entry.name}")
    }
    spans.push((off_u, data_start + size_u))
  }
  // Reject local header/data ranges that overlap each other or the central
  // directory (ambiguous-entry / zip-bomb layout tricks rejected by CPython
  // `zipfile`'s Overlapped-entries check).
  for span in spans {
    let (s0, s1) = span
    guard s1 <= cd_start_u || s0 >= cd_end_u else {
      fail("Member local data overlaps central directory")
    }
  }
  for i = 0; i < spans.length(); i = i + 1 {
    let (a0, a1) = spans[i]
    for j = i + 1; j < spans.length(); j = j + 1 {
      let (b0, b1) = spans[j]
      if a0 < b1 && b0 < a1 {
        fail("Overlapping local member ranges")
      }
    }
  }
}

///|
/// Collect names that appear more than once in the physical central directory.
pub fn duplicate_physical_names(
  entries : Array[PhysicalEntry],
) -> Array[String] {
  let seen : Map[String, Bool] = Map([])
  let duplicates : Array[String] = []
  for entry in entries {
    if seen.contains(entry.name) {
      if !duplicates.contains(entry.name) {
        duplicates.push(entry.name)
      }
    } else {
      seen.set(entry.name, true)
    }
  }
  duplicates
}

///|
/// Compatibility wrapper: duplicate names from raw bytes.
pub fn duplicate_central_names(data : Bytes) -> Array[String] raise {
  duplicate_physical_names(scan_central_directory(data))
}
