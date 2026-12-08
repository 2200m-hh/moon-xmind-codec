///|
fn main {
  let args = @env.args()
  if args.length() < 2 {
    println("usage: moon-xmind-codec <file.xmind>")
    @env.exit(2)
    return
  }
  let path = args[args.length() - 1]
  let bytes = @fs.read_file_to_bytes(path)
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
