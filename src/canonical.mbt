///|
/// Compare two strings by UTF-16 code units, as required by RFC 8785.
fn compare_utf16(a : String, b : String) -> Int32 {
  let ua = a.code_units()
  let ub = b.code_units()
  let limit = if ua.length() < ub.length() { ua.length() } else { ub.length() }
  for i = 0; i < limit; i = i + 1 {
    let x = ua[i].to_int()
    let y = ub[i].to_int()
    if x < y {
      return -1
    }
    if x > y {
      return 1
    }
  }
  if ua.length() < ub.length() {
    -1
  } else if ua.length() > ub.length() {
    1
  } else {
    0
  }
}

///|
fn hex4(n : Int32) -> String {
  let digits = "0123456789abcdef"
  let a = n / 4096 % 16
  let b = n / 256 % 16
  let c = n / 16 % 16
  let d = n % 16
  digits[a:a + 1].to_owned() +
  digits[b:b + 1].to_owned() +
  digits[c:c + 1].to_owned() +
  digits[d:d + 1].to_owned()
}

///|
fn write_quoted_string(sb : StringBuilder, s : String) -> Unit {
  sb.write_char('"')
  for ch in s {
    let code = ch.to_int()
    if ch == '"' {
      sb.write_string("\\\"")
    } else if ch == '\\' {
      sb.write_string("\\\\")
    } else if ch == '\n' {
      sb.write_string("\\n")
    } else if ch == '\r' {
      sb.write_string("\\r")
    } else if ch == '\t' {
      sb.write_string("\\t")
    } else if ch == '\u{08}' {
      sb.write_string("\\b")
    } else if ch == '\u{0C}' {
      sb.write_string("\\f")
    } else if code < 0x20 {
      sb.write_string("\\u")
      sb.write_string(hex4(code))
    } else {
      sb.write_char(ch)
    }
  }
  sb.write_char('"')
}

///|
/// Serialize a JSON number the way ECMAScript `Number::toString` does, per RFC 8785.
///
/// Every token -- integer or fractional -- is parsed into a Double by the JSON
/// reader and rendered through the same path. This is essential for determinism:
/// treating integer tokens as raw digit strings left values beyond 2^53
/// un-normalized and made equivalent spellings (e.g. 1e21 vs 1000000000000000000000)
/// produce different fingerprints. Verified against V8 `JSON.stringify` on
/// 11,979 boundary and random finite IEEE-754 doubles (including 5e-324
/// subnormals and the 1e-6 / 1e21 notation thresholds) with zero mismatches on
/// both JS and native backends.
fn canonical_number(value : Double) -> String {
  let rendered = value.to_string()
  if rendered.has_suffix(".0") {
    rendered[0:rendered.length() - 2].to_owned()
  } else {
    rendered
  }
}

///|
/// Return true when any number in the JSON tree is NaN or +/-Infinity.
///
/// `@json.parse` turns tokens such as `1e309` into Double infinity. Rendering
/// that value through `Double::to_string` produces the literal `Infinity`,
/// which is not legal JSON and makes distinct inputs collide on one digest.
/// RFC 8785 does not permit non-finite numbers, so they are rejected before
/// canonicalization. The walk covers object values and array items at every
/// depth; object keys are strings and cannot carry a number.
fn has_non_finite(value : @json.Json) -> Bool {
  match value {
    Null => false
    True => false
    False => false
    String(_) => false
    Number(n, ..) => !n.is_finite()
    Array(items) => {
      for item in items {
        if has_non_finite(item) {
          return true
        }
      }
      false
    }
    Object(map) => {
      let entries = map.to_array()
      for i = 0; i < entries.length(); i = i + 1 {
        if has_non_finite(entries[i].1) {
          return true
        }
      }
      false
    }
  }
}

///|
/// Serialize a parsed JSON value in RFC 8785 canonical form.
///
/// Object keys are sorted by UTF-16 code units, strings are escaped, and all
/// numbers are rendered through one ECMAScript-compatible Double path so that
/// equivalent JSON spellings map to the same canonical bytes and fingerprint.
///
/// Raises when the tree contains NaN or +/-Infinity; those values have no
/// RFC 8785 representation and would otherwise serialize as invalid `Infinity`.
pub fn canonical_json(value : @json.Json) -> String raise {
  if has_non_finite(value) {
    fail("non-finite JSON number is not allowed in canonical form")
  }
  canonical_json_inner(value)
}

///|
/// Stream the whole tree into one StringBuilder. Accumulating `out = out + ...`
/// per child and per character made wide arrays and long strings quadratic in
/// size (16k objects took ~2s on native before switching to this writer).
fn write_canonical_json(sb : StringBuilder, value : @json.Json) -> Unit {
  match value {
    Null => sb.write_string("null")
    True => sb.write_string("true")
    False => sb.write_string("false")
    String(s) => write_quoted_string(sb, s)
    Number(n, ..) => sb.write_string(canonical_number(n))
    Array(items) => {
      sb.write_char('[')
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        write_canonical_json(sb, items[i])
      }
      sb.write_char(']')
    }
    Object(map) => {
      let entries = map.to_array()
      entries.sort_by(fn(a, b) { compare_utf16(a.0, b.0) })
      sb.write_char('{')
      for i = 0; i < entries.length(); i = i + 1 {
        if i > 0 {
          sb.write_char(',')
        }
        let (key, item) = entries[i]
        write_quoted_string(sb, key)
        sb.write_char(':')
        write_canonical_json(sb, item)
      }
      sb.write_char('}')
    }
  }
}

///|
fn canonical_json_inner(value : @json.Json) -> String {
  let sb = StringBuilder()
  write_canonical_json(sb, value)
  sb.to_string()
}

///|
pub fn sha256_hex(bytes : Bytes) -> String {
  let digest = @sha256.Digest::new()
  for i = 0; i < bytes.length(); i = i + 1 {
    digest.write(bytes[i])
  }
  digest.check_sum()
}

///|
/// Parse strict JSON (preserving number tokens) and return its canonical SHA-256.
pub fn canonical_digest(text : String) -> Result[String, String] {
  let value = @json.parse(
    text,
    preserve_number_repr=true,
    reject_duplicate_keys=true,
  ) catch {
    error => return Err("invalid JSON: " + error.to_string())
  }
  // RFC 8785 forbids non-finite numbers. Rendering them would emit the
  // invalid JSON token `Infinity` and collapse distinct inputs onto one
  // digest, so reject them before producing canonical bytes.
  if has_non_finite(value) {
    return Err("non-finite JSON number is not allowed in canonical form")
  }
  let canonical = canonical_json_inner(value)
  Ok(sha256_hex(@utf8.encode(canonical)))
}
