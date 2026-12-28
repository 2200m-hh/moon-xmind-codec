///|
test "no args means no command regardless of runtime prefix" {
  // JS backend: process.argv carries runtime + script path, no user args.
  let js_argv = ["node", "cmd.js"]
  assert_eq(@moon-xmind-codec.command_index(js_argv), -1)
  assert_eq(@moon-xmind-codec.has_operands(js_argv, -1, "inspect"), false)
  // wasm/native: no prefix, no user args.
  assert_eq(@moon-xmind-codec.command_index([]), -1)
  assert_eq(@moon-xmind-codec.has_operands([], -1, "inspect"), false)
}

///|
test "command with one operand across runtime prefixes" {
  let js_argv = ["node", "cmd.js", "inspect", "a.xmind"]
  let i = @moon-xmind-codec.command_index(js_argv)
  assert_eq(i, 2)
  assert_eq(@moon-xmind-codec.has_operands(js_argv, i, "inspect"), true)
  assert_eq(@moon-xmind-codec.operand_at(js_argv, i, 1), "a.xmind")

  let bare = ["inspect", "a.xmind"]
  let j = @moon-xmind-codec.command_index(bare)
  assert_eq(j, 0)
  assert_eq(@moon-xmind-codec.has_operands(bare, j, "inspect"), true)
  assert_eq(@moon-xmind-codec.operand_at(bare, j, 1), "a.xmind")
}

///|
test "command without its operand is rejected" {
  let argv = ["node", "cmd.js", "fingerprint"]
  let i = @moon-xmind-codec.command_index(argv)
  assert_eq(@moon-xmind-codec.has_operands(argv, i, "fingerprint"), false)
}

///|
test "diff needs two operands" {
  let one = ["node", "cmd.js", "diff", "a.xmind"]
  assert_eq(
    @moon-xmind-codec.has_operands(
      one,
      @moon-xmind-codec.command_index(one),
      "diff",
    ),
    false,
  )
  let two = ["node", "cmd.js", "diff", "a.xmind", "b.xmind"]
  let i = @moon-xmind-codec.command_index(two)
  assert_eq(@moon-xmind-codec.has_operands(two, i, "diff"), true)
  assert_eq(@moon-xmind-codec.operand_at(two, i, 1), "a.xmind")
  assert_eq(@moon-xmind-codec.operand_at(two, i, 2), "b.xmind")
}

///|
test "export needs two operands and resolves paths" {
  let missing = ["node", "cmd.js", "export", "in.md"]
  let mi = @moon-xmind-codec.command_index(missing)
  assert_eq(mi, 2)
  assert_eq(@moon-xmind-codec.is_command("export"), true)
  assert_eq(@moon-xmind-codec.has_operands(missing, mi, "export"), false)
  let full = ["node", "cmd.js", "export", "in.md", "out.xmind"]
  let fi = @moon-xmind-codec.command_index(full)
  assert_eq(@moon-xmind-codec.has_operands(full, fi, "export"), true)
  assert_eq(@moon-xmind-codec.operand_at(full, fi, 1), "in.md")
  assert_eq(@moon-xmind-codec.operand_at(full, fi, 2), "out.xmind")
}

///|
test "lint needs one operand" {
  let full = ["node", "cmd.js", "lint", "a.xmind"]
  let i = @moon-xmind-codec.command_index(full)
  assert_eq(i, 2)
  assert_eq(@moon-xmind-codec.is_command("lint"), true)
  assert_eq(@moon-xmind-codec.has_operands(full, i, "lint"), true)
  assert_eq(@moon-xmind-codec.operand_at(full, i, 1), "a.xmind")
  assert_eq(@moon-xmind-codec.has_operands(["lint"], 0, "lint"), false)
}

///|
test "flags are skipped when resolving operands" {
  let argv = ["node", "cmd.js", "diff", "--json", "a.xmind", "b.xmind"]
  let i = @moon-xmind-codec.command_index(argv)
  assert_eq(i, 2)
  assert_eq(@moon-xmind-codec.has_flag(argv, "--json"), true)
  assert_eq(@moon-xmind-codec.has_flag(argv, "--yaml"), false)
  assert_eq(@moon-xmind-codec.has_operands(argv, i, "diff"), true)
  assert_eq(@moon-xmind-codec.operand_at(argv, i, 1), "a.xmind")
  assert_eq(@moon-xmind-codec.operand_at(argv, i, 2), "b.xmind")
  let flag_only = ["node", "cmd.js", "diff", "--json"]
  let fi = @moon-xmind-codec.command_index(flag_only)
  assert_eq(@moon-xmind-codec.has_operands(flag_only, fi, "diff"), false)
  assert_eq(@moon-xmind-codec.operand_at(flag_only, fi, 1), "")
  let middle = ["lint", "a.xmind", "--json"]
  let mi = @moon-xmind-codec.command_index(middle)
  assert_eq(@moon-xmind-codec.has_operands(middle, mi, "lint"), true)
  assert_eq(@moon-xmind-codec.operand_at(middle, mi, 1), "a.xmind")
}
