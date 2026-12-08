///|
test "canonical digest ignores object member order" {
  let a = @moon-xmind-codec.canonical_digest("{\"b\":2,\"a\":1}").unwrap()
  let b = @moon-xmind-codec.canonical_digest("{\"a\":1,\"b\":2}").unwrap()
  assert_eq(a, b)
  assert_eq(
    a, "43258cff783fe7036d8a43033f830adfc60ec037382473548ac742b888292777",
  )
}

///|
test "canonical digest changes when a value changes" {
  let a = @moon-xmind-codec.canonical_digest("{\"title\":\"Roadmap\",\"n\":1}").unwrap()
  let b = @moon-xmind-codec.canonical_digest(
    "{\"title\":\"Roadmap Changed\",\"n\":1}",
  ).unwrap()
  assert_true(a != b)
}

///|
test "canonical number normalizes integer tokens" {
  assert_eq(
    @moon-xmind-codec.canonical_digest("{\"n\":1}").unwrap(),
    @moon-xmind-codec.canonical_digest("{\"n\":1.0}").unwrap(),
  )
}

///|
test "canonical digest rejects duplicate keys" {
  assert_true(@moon-xmind-codec.canonical_digest("{\"a\":1,\"a\":2}") is Err(_))
}

///|
test "canonical digest rejects malformed json" {
  assert_true(@moon-xmind-codec.canonical_digest("{") is Err(_))
}

///|
test "canonical string keeps unicode" {
  let d = @moon-xmind-codec.canonical_digest("{\"title\":\"中文 😀\"}").unwrap()
  assert_eq(
    d, "87ac30b70cbb82a45431de5aba71dca2e5d9daddacdc7b31796c7fea59e7b2b8",
  )
}
