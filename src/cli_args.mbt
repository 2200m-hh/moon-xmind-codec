/// CLI argument resolution that does not depend on runtime-injected prefixes.
///
/// `@env.args()` is not portable across backends: the JS backend returns
/// `process.argv` (runtime executable + script path before user arguments),
/// native includes the program name, and wasm depends on the host. Resolving
/// operands relative to the command token itself keeps behavior identical on
/// every backend.

///|
pub fn is_command(value : String) -> Bool {
  value == "inspect" ||
  value == "fingerprint" ||
  value == "check" ||
  value == "markdown" ||
  value == "diff" ||
  value == "export" ||
  value == "lint" ||
  value == "fix"
}

///|
/// Return the index of the first recognized command token, or -1 when the
/// invocation has no command at all.
pub fn command_index(args : Array[String]) -> Int32 {
  for i = 0; i < args.length(); i = i + 1 {
    if is_command(args[i]) {
      return i
    }
  }
  -1
}

///|
/// Flags start with `--` (currently `--json`). They are never counted as
/// operands, so `diff --json left.xmind right.xmind` works on every backend.
pub fn has_flag(args : Array[String], flag : String) -> Bool {
  args.contains(flag)
}

///|
/// Return true when `args` contains a usable command together with the
/// operands that command requires (`diff`/`export`/`fix` need two paths,
/// others need one). Flags such as `--json` are skipped.
pub fn has_operands(
  args : Array[String],
  index : Int32,
  command : String,
) -> Bool {
  if index < 0 {
    return false
  }
  let needed = if command == "diff" || command == "export" || command == "fix" {
    2
  } else {
    1
  }
  let mut count = 0
  for i = index + 1; i < args.length(); i = i + 1 {
    if !args[i].has_prefix("--") {
      count = count + 1
    }
  }
  count >= needed
}

///|
/// Resolve the `offset`-th non-flag operand past the command token. Returns
/// "" when no command was found or the operand is missing, in which case
/// callers must print usage instead of treating "" as a file path.
pub fn operand_at(
  args : Array[String],
  index : Int32,
  offset : Int32,
) -> String {
  if index < 0 {
    return ""
  }
  let mut seen = 0
  for i = index + 1; i < args.length(); i = i + 1 {
    if !args[i].has_prefix("--") {
      seen = seen + 1
      if seen == offset {
        return args[i]
      }
    }
  }
  ""
}
