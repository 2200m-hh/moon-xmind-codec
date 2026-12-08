///|
fn usage_and_exit() -> Unit {
  println(
    "usage: moon-xmind-codec <inspect|fingerprint|check|markdown> <file.xmind>",
  )
  @env.exit(2)
}

///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    usage_and_exit()
    return
  }
  let path = args[args.length() - 1]
  let command = if args.length() >= 3 {
    args[args.length() - 2]
  } else {
    "inspect"
  }
  let bytes = @fs.read_file_to_bytes(path)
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
