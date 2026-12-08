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
fn strip_leading_zeros(token : String) -> String {
  let mut i = 0
  if token.length() > 0 && token[0:1] == "-" {
    i = 1
  }
  while i + 1 < token.length() && token[i:i + 1] == "0" {
    i = i + 1
  }
  let sign = if token.length() > 0 && token[0:1] == "-" { "-" } else { "" }
  let body = token[i:token.length()].to_owned()
  if body == "0" {
    "0"
  } else {
    sign + body
  }
}

///|
fn canonical_number(token : String, value : Double) -> String {
  if token.contains(".") || token.contains("e") || token.contains("E") {
    let rendered = value.to_string()
    if rendered.has_suffix(".0") {
      rendered[0:rendered.length() - 2].to_owned()
    } else {
      rendered
    }
  } else {
    strip_leading_zeros(token)
  }
}

///|
/// Serialize a parsed JSON value in RFC 8785 canonical form.
///
/// Scope of this spike: object keys are sorted by UTF-16 code units; strings
/// are escaped; integer number tokens are normalized; non-integer numbers use
/// MoonBit's shortest Double rendering. Full ECMAScript number formatting is
/// still a known gap and must be covered before claiming complete JCS.
pub fn canonical_json(value : @json.Json) -> String {
  match value {
    Null => "null"
    True => "true"
    False => "false"
    String(s) => quote_string(s)
    Number(n, repr~) =>
      match repr {
        Some(token) => canonical_number(token, n)
        None => {
          let rendered = n.to_string()
          if rendered.has_suffix(".0") {
            rendered[0:rendered.length() - 2].to_owned()
          } else {
            rendered
          }
        }
      }
    Array(items) => {
      let mut out = "["
      for i = 0; i < items.length(); i = i + 1 {
        if i > 0 {
          out = out + ","
        }
        out = out + canonical_json(items[i])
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
        out = out + quote_string(key) + ":" + canonical_json(item)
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
  let canonical = canonical_json(value)
  Ok(sha256_hex(@utf8.encode(canonical)))
}
