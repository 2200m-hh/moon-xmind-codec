///|
fn print_usage() -> Unit {
  println(
    "usage: moon-xmind-codec <inspect|fingerprint|check|markdown> <file.xmind>",
  )
  println("       moon-xmind-codec lint [--json] <file.xmind>")
  println("       moon-xmind-codec diff [--json] <left.xmind> <right.xmind>")
  println(
    "       moon-xmind-codec export <input.xmind|input.md> <output.xmind>",
  )
  println("       moon-xmind-codec fix <input.xmind> <output.xmind>")
  println("       moon-xmind-codec --help")
}

///|
fn usage_and_exit() -> Unit {
  print_usage()
  @env.exit(2)
}

///|
/// Read an input file, reporting an unreadable path as a normal CLI error
/// instead of letting the underlying IOError escape as a runtime stack trace.
fn read_input(path : String) -> Bytes {
  let bytes = @fs.read_file_to_bytes(path) catch {
    _ => {
      println(
        "error: \{path}: cannot read file (missing or not a regular file)",
      )
      @env.exit(1)
      b""
    }
  }
  bytes
}

///|
fn looks_like_markdown(path : String) -> Bool {
  let lower = path.to_lower()
  lower.has_suffix(".md") || lower.has_suffix(".markdown")
}

///|
/// Encode `input` into a modern `content.json` `.xmind` written to `output`.
/// Markdown inputs (`.md` / `.markdown`) are imported with `from_markdown`;
/// `.xmind` inputs (modern or legacy) are re-emitted as modern packages.
/// Success output is path-independent so offline demos stay deterministic.
fn run_export(input_path : String, output_path : String) -> Unit {
  let bytes = read_input(input_path)
  let result = if looks_like_markdown(input_path) {
    let text = @utf8.decode(bytes) catch {
      _ => {
        println("error: \{input_path}: input is not valid UTF-8 Markdown")
        @env.exit(1)
        return
      }
    }
    @xmind.markdown_to_xmind_bytes(text)
  } else {
    @xmind.convert_xmind_bytes(bytes)
  }
  let out_bytes = match result {
    Ok(value) => value
    Err(message) => {
      println("error: \{input_path}: " + message)
      @env.exit(1)
      return
    }
  }
  @fs.write_bytes_to_file(output_path, out_bytes) catch {
    _ => {
      println("error: \{output_path}: cannot write output file")
      @env.exit(1)
      return
    }
  }
  let info = @xmind.load_bytes(out_bytes) catch {
    error => {
      println("error: internal write verification failed: \{error}")
      @env.exit(1)
      return
    }
  }
  let digest = @xmind.fingerprint(info) catch { _ => "error" }
  match @xmind.load_document(out_bytes) {
    Ok(document) =>
      println(
        "export: PASS format=content.json bytes=\{out_bytes.length()} members=\{info.member_count()} sheets=\{document.sheets().length()} topics=\{document.topic_count()} digest=\{digest}",
      )
    Err(message) => {
      println("error: internal write verification failed: " + message)
      @env.exit(1)
    }
  }
}

///|
/// Auto-fix semantic lint errors in an `.xmind` package and write the repaired
/// package to `output`, printing a deterministic repair report.
fn run_fix(input_path : String, output_path : String) -> Unit {
  let bytes = read_input(input_path)
  let result = @xmind.fix_xmind_bytes(bytes)
  let (out_bytes, report) = match result {
    Ok(value) => value
    Err(message) => {
      println("error: \{input_path}: " + message)
      @env.exit(1)
      return
    }
  }
  @fs.write_bytes_to_file(output_path, out_bytes) catch {
    _ => {
      println("error: \{output_path}: cannot write output file")
      @env.exit(1)
      return
    }
  }
  println(report.to_string())
  if !report.is_clean() {
    @env.exit(1)
  }
}

///|
fn main {
  let args = @env.args()
  if args.contains("--help") || args.contains("-h") {
    print_usage()
    return
  }
  let index = @xmind.command_index(args)
  if index < 0 {
    usage_and_exit()
    return
  }
  let command = args[index]
  let json_output = @xmind.has_flag(args, "--json")
  if command == "diff" {
    if !@xmind.has_operands(args, index, command) {
      usage_and_exit()
      return
    }
    let left_path = @xmind.operand_at(args, index, 1)
    let right_path = @xmind.operand_at(args, index, 2)
    let left = match @xmind.load_document(read_input(left_path)) {
      Ok(document) => document
      Err(message) => {
        println("error: " + left_path + ": " + message)
        @env.exit(1)
        return
      }
    }
    let right = match @xmind.load_document(read_input(right_path)) {
      Ok(document) => document
      Err(message) => {
        println("error: " + right_path + ": " + message)
        @env.exit(1)
        return
      }
    }
    let report = @xmind.diff_documents(left, right)
    if json_output {
      println(report.to_json_string())
    } else {
      println(report.to_string())
    }
    if report.count() > 0 {
      @env.exit(1)
    }
    return
  }
  if !@xmind.has_operands(args, index, command) {
    usage_and_exit()
    return
  }
  if command == "export" {
    run_export(
      @xmind.operand_at(args, index, 1),
      @xmind.operand_at(args, index, 2),
    )
    return
  }
  if command == "fix" {
    run_fix(
      @xmind.operand_at(args, index, 1),
      @xmind.operand_at(args, index, 2),
    )
    return
  }
  let path = @xmind.operand_at(args, index, 1)
  let bytes = read_input(path)
  match command {
    "inspect" => {
      let info = @xmind.load_bytes(bytes) catch {
        error => {
          println("error: \{error}")
          @env.exit(1)
          return
        }
      }
      let text = @xmind.summary(path, info) catch {
        error => {
          println("error: \{error}")
          @env.exit(1)
          return
        }
      }
      println(text)
    }
    "fingerprint" => {
      let info = @xmind.load_bytes(bytes) catch {
        error => {
          println("error: \{error}")
          @env.exit(1)
          return
        }
      }
      let digest = @xmind.fingerprint(info) catch {
        error => {
          println("error: \{error}")
          @env.exit(1)
          return
        }
      }
      println(digest)
    }
    "check" =>
      match @xmind.check_bytes(bytes) {
        Ok(message) => println(message)
        Err(message) => {
          println(message)
          @env.exit(1)
        }
      }
    "lint" =>
      match @xmind.lint_bytes(bytes) {
        Ok(report) => {
          if json_output {
            println(report.to_json().stringify())
          } else {
            println(report.to_string())
          }
          if !report.is_clean() {
            @env.exit(1)
          }
        }
        Err(message) => {
          if json_output {
            println(@xmind.lint_json(bytes))
          } else {
            println("error: " + message)
          }
          @env.exit(1)
        }
      }
    "markdown" =>
      match @xmind.load_document(bytes) {
        Ok(document) => {
          let report = @xmind.to_markdown(document)
          println(report.markdown())
          for loss in report.losses() {
            println("# LOSS: " + loss)
          }
        }
        Err(message) => {
          println("error: " + message)
          @env.exit(1)
        }
      }
    _ => usage_and_exit()
  }
}
