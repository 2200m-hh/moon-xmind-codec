// Minimal zero-import WebAssembly bridge for the browser demo.
//
// JS pushes raw `.xmind` bytes, calls `xmind_analyze`, then reads the UTF-8
// JSON produced by `@xmind.report_json` through the byte getters below.

///|
let input_buf : Array[Byte] = []

///|
let output_json : Ref[Bytes] = Ref(b"")

///|
#export_name("xmind_reset_input")
pub fn xmind_reset_input() -> Unit {
  input_buf.clear()
}

///|
#export_name("xmind_push_byte")
pub fn xmind_push_byte(value : Int32) -> Unit {
  input_buf.push((value & 0xff).to_byte())
}

///|
/// Analyze the buffered bytes. Returns 0 when structural checks pass and 1
/// otherwise; the full JSON report is always available through the getters.
#export_name("xmind_analyze")
pub fn xmind_analyze() -> Int32 {
  let bytes = Bytes::from_array(input_buf)
  let status = match @xmind.check_bytes(bytes) {
    Ok(_) => 0
    Err(_) => 1
  }
  output_json.val = @utf8.encode(@xmind.report_json(bytes))
  status
}

///|
#export_name("xmind_get_out_len")
pub fn xmind_get_out_len() -> Int32 {
  output_json.val.length()
}

///|
#export_name("xmind_get_out_byte")
pub fn xmind_get_out_byte(index : Int32) -> Int32 {
  if index >= 0 && index < output_json.val.length() {
    output_json.val[index].to_int()
  } else {
    0
  }
}

///|
let exported_package : Ref[Bytes] = Ref(b"")

///|
let export_error : Ref[Bytes] = Ref(b"")

///|
fn export_success(bytes : Bytes) -> Int32 {
  exported_package.val = bytes
  export_error.val = b""
  0
}

///|
fn export_failure(message : String) -> Int32 {
  exported_package.val = b""
  export_error.val = @utf8.encode(message)
  1
}

///|
/// Re-encode the buffered `.xmind` bytes (modern `content.json` or legacy
/// `content.xml`) as a freshly written modern `.xmind` package. Returns 0 on
/// success and 1 on failure; the error text is available through the error
/// getters below.
#export_name("xmind_export_xmind")
pub fn xmind_export_xmind() -> Int32 {
  let bytes = Bytes::from_array(input_buf)
  match @xmind.convert_xmind_bytes(bytes) {
    Ok(out) => export_success(out)
    Err(message) => export_failure(message)
  }
}

///|
/// Convert the buffered UTF-8 Markdown outline into a modern `.xmind` package.
/// Returns 0 on success and 1 on failure (invalid UTF-8 or invalid outline).
#export_name("xmind_export_markdown")
pub fn xmind_export_markdown() -> Int32 {
  let bytes = Bytes::from_array(input_buf)
  let markdown : String? = try @utf8.decode(bytes) catch {
    _ => None
  } noraise {
    text => Some(text)
  }
  match markdown {
    None => export_failure("markdown input must be valid UTF-8")
    Some(text) =>
      match @xmind.markdown_to_xmind_bytes(text) {
        Ok(out) => export_success(out)
        Err(message) => export_failure(message)
      }
  }
}

///|
#export_name("xmind_get_export_len")
pub fn xmind_get_export_len() -> Int32 {
  exported_package.val.length()
}

///|
#export_name("xmind_get_export_byte")
pub fn xmind_get_export_byte(index : Int32) -> Int32 {
  if index >= 0 && index < exported_package.val.length() {
    exported_package.val[index].to_int()
  } else {
    0
  }
}

///|
#export_name("xmind_get_error_len")
pub fn xmind_get_error_len() -> Int32 {
  export_error.val.length()
}

///|
#export_name("xmind_get_error_byte")
pub fn xmind_get_error_byte(index : Int32) -> Int32 {
  if index >= 0 && index < export_error.val.length() {
    export_error.val[index].to_int()
  } else {
    0
  }
}
