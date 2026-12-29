///|
fn load_fixture(path : String) -> @moon-xmind-codec.PackageInfo raise {
  @moon-xmind-codec.load_bytes(@fs.read_file_to_bytes(path))
}

///|
fn fingerprint_fixture(info : @moon-xmind-codec.PackageInfo) -> String raise {
  @moon-xmind-codec.fingerprint(info)
}

///|
test "modern package is detected as content.json" {
  let info = load_fixture("fixtures/modern/real-app-fixture.xmind")
  assert_eq(info.format().name(), "content.json")
  assert_eq(info.member_count(), 6)
}

///|
test "legacy package is detected as content.xml" {
  let info = load_fixture("fixtures/legacy/demo.xmind")
  assert_eq(info.format().name(), "content.xml")
  assert_eq(info.member_count(), 3)
}

///|
test "legacy fingerprint is deterministic and content based" {
  let info = load_fixture("fixtures/legacy/demo.xmind")
  let digest = fingerprint_fixture(info)
  assert_eq(digest.length(), 64)
  assert_eq(
    digest,
    fingerprint_fixture(load_fixture("fixtures/legacy/demo.xmind")),
  )
  assert_true(
    digest != fingerprint_fixture(load_fixture("fixtures/modern/minimal.xmind")),
  )
}

///|
test "fingerprint is invariant across zip compression levels" {
  let a = load_fixture("fixtures/generated/minimal-deflate-1.xmind")
  let b = load_fixture("fixtures/generated/minimal-deflate-9.xmind")
  let c = load_fixture("fixtures/generated/minimal-stored.xmind")
  let da = fingerprint_fixture(a)
  let db = fingerprint_fixture(b)
  let dc = fingerprint_fixture(c)
  assert_eq(da, db)
  assert_eq(db, dc)
}

///|
test "fingerprint ignores zip metadata and JSON key order" {
  let base = load_fixture("fixtures/generated/minimal-deflate-9.xmind")
  let extra = load_fixture("fixtures/generated/minimal-extra-member.xmind")
  let reordered = load_fixture("fixtures/generated/minimal-reordered.xmind")
  let d = fingerprint_fixture(base)
  assert_eq(fingerprint_fixture(extra), d)
  assert_eq(fingerprint_fixture(reordered), d)
}

///|
test "fingerprint changes when title changes" {
  let a = load_fixture("fixtures/generated/minimal-deflate-9.xmind")
  let b = load_fixture("fixtures/generated/minimal-changed.xmind")
  assert_true(fingerprint_fixture(a) != fingerprint_fixture(b))
}

///|
test "modern minimal package loads as content.json" {
  let bytes = @fs.read_file_to_bytes("fixtures/modern/minimal.xmind")
  let info = @moon-xmind-codec.load_bytes(bytes)
  assert_eq(info.format().name(), "content.json")
}

///|
fn reject_error(path : String) -> String raise {
  let bytes = @fs.read_file_to_bytes(path)
  try {
    let _ = @moon-xmind-codec.load_bytes(bytes)
    "no-error"
  } catch {
    error => error.to_string()
  }
}

///|
test "forged EOCD entry count cannot hide duplicate members" {
  let message = reject_error("fixtures/invalid/forged-eocd-count.xmind")
  assert_true(message.contains("duplicate member names are not allowed"))
}

///|
test "forged compressed size is rejected before library allocation" {
  let message = reject_error("fixtures/invalid/forged-compressed-size.xmind")
  assert_true(message.contains("Invalid compressed size"))
}

///|
test "physical central directory count is enforced" {
  // The honest duplicate fixture has two physical entries but the library
  // collapses them to one; it must still be rejected with the duplicate name.
  let message = reject_error("fixtures/invalid/duplicate-content.xmind")
  assert_true(message.contains("duplicate member names are not allowed"))
}

///|
test "raw ZIP names are rejected before Fpath normalization" {
  let paths = [
    "fixtures/invalid/raw-backslash.xmind", "fixtures/invalid/raw-trailing-space.xmind",
    "fixtures/invalid/raw-nul.xmind",
  ]
  for path in paths {
    let message = reject_error(path)
    assert_true(message.contains("unsafe member"))
  }
}

///|
test "legacy XML topic nesting is bounded" {
  let bytes = @fs.read_file_to_bytes("fixtures/invalid/legacy-deep-2000.xmind")
  let message = match @moon-xmind-codec.load_document(bytes) {
    Ok(_) => "no-error"
    Err(message) => message
  }
  assert_true(message.contains("legacy topic nesting depth"))
}

///|
fn reject_mutated_bytes(bytes : Bytes) -> String {
  try {
    let _ = @moon-xmind-codec.load_bytes(bytes)
    "no-error"
  } catch {
    error => error.to_string()
  }
}

///|
fn find_cd_signature(data : Bytes, start : Int32) -> Int32 {
  for i = start; i + 4 <= data.length(); i = i + 1 {
    if data[i] == (0x50 : Byte) &&
      data[i + 1] == (0x4b : Byte) &&
      data[i + 2] == (0x01 : Byte) &&
      data[i + 3] == (0x02 : Byte) {
      return i
    }
  }
  -1
}

///|
test "local header file name differing from central directory is rejected" {
  let original = @fs.read_file_to_bytes(
    "fixtures/generated/minimal-deflate-9.xmind",
  )
  assert_true(original[0] == (0x50 : Byte) && original[1] == (0x4b : Byte))
  let name_len = original[26].to_int() + original[27].to_int() * 256
  assert_true(name_len > 0)
  let arr = original.to_array()
  for k in 0..<name_len {
    arr[30 + k] = (0x58 : Byte)
  }
  let message = reject_mutated_bytes(Bytes::from_array(arr))
  assert_true(message.contains("Local header file name mismatch"))
}

///|
test "overlapping local member ranges are rejected before unzip" {
  let original = @fs.read_file_to_bytes(
    "fixtures/modern/real-app-fixture.xmind",
  )
  let cd1 = find_cd_signature(original, 0)
  assert_true(cd1 >= 0)
  let cd2 = find_cd_signature(original, cd1 + 4)
  assert_true(cd2 > cd1)
  let arr = original.to_array()
  fn u32le(pos : Int32) -> UInt64 {
    original[pos].to_uint64() +
    (original[pos + 1].to_uint64() << 8) +
    (original[pos + 2].to_uint64() << 16) +
    (original[pos + 3].to_uint64() << 24)
  }
  let off1 = u32le(cd1 + 42).to_int()
  let off2 = u32le(cd2 + 42).to_int()
  assert_true(off1 >= 0 && off2 > off1 + 40)
  let name_len1 = original[off1 + 26].to_int() +
    original[off1 + 27].to_int() * 256
  let extra_len1 = original[off1 + 28].to_int() +
    original[off1 + 29].to_int() * 256
  let data_start1 = off1 + 30 + name_len1 + extra_len1
  // Extend central entry 1's compressed size so its payload range covers entry 2's
  // local header by 16 bytes while staying well inside the archive.
  let new_csize = (off2 - data_start1 + 16).reinterpret_as_uint()
  arr[cd1 + 20] = (new_csize & 0xff).to_byte()
  arr[cd1 + 21] = ((new_csize >> 8) & 0xff).to_byte()
  arr[cd1 + 22] = ((new_csize >> 16) & 0xff).to_byte()
  arr[cd1 + 23] = ((new_csize >> 24) & 0xff).to_byte()
  let message = reject_mutated_bytes(Bytes::from_array(arr))
  assert_true(message.contains("Overlapping local member ranges"))
}
