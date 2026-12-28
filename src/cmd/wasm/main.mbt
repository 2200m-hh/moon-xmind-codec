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
