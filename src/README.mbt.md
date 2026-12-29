# moon-xmind-codec

A MoonBit `.xmind` codec, canonical fingerprint, semantic linter, and deterministic repair toolkit for modern `content.json` and legacy `content.xml` XMind packages.

- **GitHub Repository**: https://github.com/2200m-hh/moon-xmind-codec
- **Package Registry**: https://mooncakes.io/docs/2200m-hh/moon-xmind-codec

## Installation

Add to an existing MoonBit module:

```bash
moon add 2200m-hh/moon-xmind-codec
```

In `moon.pkg` you can give the package a short import alias (for example `@xmind`):

```text
import {
  "2200m-hh/moon-xmind-codec" @xmind,
}
```

External consumers using only `moon add` without a custom alias can reference `@moon-xmind-codec`.

## Library Examples (checked by `moon test`)

The examples below are real blackbox tests compiled and executed by `moon test` on wasm, wasm-gc, js, and native:

```mbt check
///|
test "builder constructs a rich xmind package that round-trips with zero diff" {
  let child = @moon-xmind-codec.new_topic("Child A", id="a")
    .with_labels(["demo", "moonbit"])
    .with_notes("built with the immutable builder")
  let root = @moon-xmind-codec.new_topic("Root", id="root")
    .add_child(child)
    .add_boundary("(0,0)", "Group A", id="b1")
  let sheet = @moon-xmind-codec.new_sheet("Demo", root, id="sheet-1").add_relationship(
    "root",
    "a",
    "Root -> A",
    id="rel-1",
  )
  let document = @moon-xmind-codec.new_document([sheet])
  let bytes = @moon-xmind-codec.to_xmind_bytes(document)
  let loaded = @moon-xmind-codec.load_document(bytes).unwrap()
  assert_eq(loaded.sheets().length(), 1)
  assert_eq(loaded.topic_count(), 2)
  assert_eq(@moon-xmind-codec.diff_documents(document, loaded).count(), 0)
}
```

```mbt check
///|
test "semantic lint flags duplicate ids and fix_document repairs them deterministically" {
  let a = @moon-xmind-codec.new_topic("Plan", id="dup").with_labels(["x", "x"])
  let b = @moon-xmind-codec.new_topic("Ship", id="dup")
  let root = @moon-xmind-codec.new_topic("Root", id="root")
    .add_child(a)
    .add_child(b)
  let document = @moon-xmind-codec.new_document([
    @moon-xmind-codec.new_sheet("S", root, id="s1"),
  ])
  let before = @moon-xmind-codec.lint_document(document)
  assert_true(before.error_count() >= 1)
  let (fixed, report) = @moon-xmind-codec.fix_document(document)
  assert_true(report.applied_count() >= 2)
  assert_eq(@moon-xmind-codec.lint_document(fixed).error_count(), 0)
}
```

```mbt check
///|
test "markdown converts to modern xmind and passes structural check" {
  let bytes = @moon-xmind-codec.markdown_to_xmind_bytes(
    "# Demo\n- Root\n  - Child\n",
  ).unwrap()
  let message = @moon-xmind-codec.check_bytes(bytes).unwrap()
  assert_true(message.contains("format=content.json"))
  let loaded = @moon-xmind-codec.load_document(bytes).unwrap()
  assert_eq(loaded.topic_count(), 2)
}
```

## CLI Overview

Build and run the CLI from a source checkout (`moon run src/cmd --target js -- <args>`), or build a native binary with `moon build --target native --release src/cmd`:

- `inspect` / `fingerprint` / `check` / `markdown` `<file.xmind>`
- `lint [--json]` `<file.xmind>` (exits 1 on errors, 0 on clean)
- `diff [--json]` `<left.xmind> <right.xmind>` (exits 1 on differences)
- `export` `<input.xmind|input.md> <output.xmind>` (legacy XML or Markdown to modern `.xmind`)
- `fix` `<input.xmind> <output.xmind>` (deterministic semantic repair; warnings such as `empty-title` are left for humans)
