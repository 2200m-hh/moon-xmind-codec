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
fn quote_string(s : String) -> String {
  let mut out = "\""
  for ch in s {
    let code = ch.to_int()
    if ch == '"' {
      out = out + "\\\""
    } else if ch == '\\' {
      out = out + "\\\\"
    } else if ch == '\n' {
      out = out + "\\n"
    } else if ch == '\r' {
      out = out + "\\r"
    } else if ch == '\t' {
      out = out + "\\t"
    } else if ch == '\u{08}' {
      out = out + "\\b"
    } else if ch == '\u{0C}' {
      out = out + "\\f"
    } else if code < 0x20 {
      out = out + "\\u" + hex4(code)
    } else {
      out = out + ch.to_string()
    }
  }
  out + "\""
}

///|
/// Serialize a JSON number the way ECMAScript `Number::toString` does, per RFC 8785.
///
/// Every token -- integer or fractional -- is parsed into a Double by the JSON
/// reader and rendered through the same path. This is essential for determinism:
/// treating integer tokens as raw digit strings left values beyond 2^53
/// un-normalized and made equivalent spellings (e.g. 1e21 vs 1000000000000000000000)
/// produce different fingerprints. MoonBit's Double::to_string matches
/// ECMAScript on the boundaries we rely on (-0, exponent form, rounding beyond
/// the safe-integer range).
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
fn canonical_json_inner(value : @json.Json) -> String {
  match value {
    Null => "null"
    True => "true"
    False => "false"
    String(s) => quote_string(s)
    Number(n, ..) => canonical_number(n)
    Array(items) => {
      let mut out = "["
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          out = out + ","
        }
        out = out + canonical_json_inner(items[i])
      }
      out + "]"
    }
    Object(map) => {
      let entries = map.to_array()
      entries.sort_by(fn(a, b) { compare_utf16(a.0, b.0) })
      let mut out = "{"
      for i = 0; i < entries.length(); i = i + 1 {
        if i > 0 {
          out = out + ","
        }
        let (key, item) = entries[i]
        out = out + quote_string(key) + ":" + canonical_json_inner(item)
      }
      out + "}"
    }
  }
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
