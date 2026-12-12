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
