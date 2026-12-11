///|
fn usage_and_exit() -> Unit {
  println(
    "usage: moon-xmind-codec <inspect|fingerprint|check|markdown> <file.xmind>",
  )
  println("       moon-xmind-codec diff <left.xmind> <right.xmind>")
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
fn is_command(value : String) -> Bool {
  if value == "inspect" {
    true
  } else if value == "fingerprint" {
    true
  } else if value == "check" {
    true
  } else if value == "markdown" {
    true
  } else if value == "diff" {
    true
  } else {
    false
  }
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    usage_and_exit()
    return
  }
  let mut command = "inspect"
  let mut command_index = -1
  for i = 0; i < args.length(); i = i + 1 {
    if is_command(args[i]) {
      command = args[i]
      command_index = i
      break
    }
  }
  if command == "diff" {
    if command_index < 0 || args.length() < command_index + 3 {
      usage_and_exit()
      return
    }
    let left_path = args[command_index + 1]
    let right_path = args[command_index + 2]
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
    println(report.to_string())
    if report.count() > 0 {
      @env.exit(1)
    }
    return
  }
  let path = if command_index >= 0 && args.length() > command_index + 1 {
    args[command_index + 1]
  } else {
    args[args.length() - 1]
  }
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
