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
test "canonical number treats equivalent spellings as identical" {
  let digest = fn(text : String) -> String {
    @moon-xmind-codec.canonical_digest(text).unwrap()
  }
  // 1e21 written as an integer token must match exponent form.
  assert_eq(digest("{\"n\":1000000000000000000000}"), digest("{\"n\":1e21}"))
  assert_eq(digest("{\"n\":1e21}"), digest("{\"n\":1e+21}"))
  // -0 canonicalizes to 0.
  assert_eq(digest("{\"n\":-0}"), digest("{\"n\":0}"))
  // Integers beyond 2^53 are rounded to the double they actually represent.
  assert_eq(
    digest("{\"n\":9007199254740993}"),
    digest("{\"n\":9007199254740992}"),
  )
}

///|
test "canonical number matches ECMAScript rendering at boundaries" {
  let digest = fn(text : String) -> String {
    @moon-xmind-codec.canonical_digest(text).unwrap()
  }
  // JavaScript String(number) outputs used as fixed expected values.
  assert_eq(
    digest("{\"n\":1e21}"),
    "f1ee2b60ee95a3170fdc07a577e5f3514ced26867443d69da265acadead81007",
  )
  assert_eq(
    digest("{\"n\":1e-7}"),
    "747d6d23b64d1b2d579adb832b44de31c91c875bbef7a8e397f5d183a746b54b",
  )
}

///|
test "canonical digest rejects non-finite numbers instead of colliding" {
  let digest = fn(text : String) -> String {
    @moon-xmind-codec.canonical_digest(text).unwrap()
  }
  // Overflow to +Infinity must be an explicit error, never canonicalized.
  assert_true(@moon-xmind-codec.canonical_digest("{\"n\":1e309}") is Err(_))
  assert_true(@moon-xmind-codec.canonical_digest("{\"n\":1e400}") is Err(_))
  assert_true(@moon-xmind-codec.canonical_digest("{\"n\":1e999}") is Err(_))
  assert_true(@moon-xmind-codec.canonical_digest("{\"n\":-1e309}") is Err(_))
  // Nested at any depth: object values and array items are both checked.
  assert_true(
    @moon-xmind-codec.canonical_digest("{\"a\":{\"b\":[1,2,1e309]}}") is Err(_),
  )
  // Finite control keeps its exact digest (guards against over-rejection).
  assert_eq(
    digest("{\"n\":1e308}"),
    "593538662c13bb29cb5169dded49d25831f91bb1b21b3004024cc36e36f76005",
  )
  // Distinct finite values remain distinct.
  assert_true(digest("{\"n\":1e308}") != digest("{\"n\":1.5e308}"))
}

///|
test "canonical digest rejects duplicate keys" {
  assert_true(@moon-xmind-codec.canonical_digest("{\"a\":1,\"a\":2}") is Err(_))
}

///|
test "canonical_json rejects non-finite numbers" {
  let value = @json.parse("1e309", preserve_number_repr=true) catch {
    _ => return
  }
  let rejected = try {
    let _ = @moon-xmind-codec.canonical_json(value)
    false
  } catch {
    _ => true
  }
  assert_true(rejected)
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
