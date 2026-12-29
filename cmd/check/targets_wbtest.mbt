///|
test "target files preserve order and accept blank lines and comments" {
  let targets = parse_target_file(
    "targets.txt", "  # supported desktop browsers\r\n\r\n  safari:17.5 \r\nfirefox:124\nchrome:117",
  )
  assert_eq(targets.map(t => (t.browser, t.version)), [
    ("safari", "17.5"),
    ("firefox", "124"),
    ("chrome", "117"),
  ])
}

///|
test "target files reject invalid syntax with the physical line number" {
  for line in ["safari", "safari:", ":17", "safari:17:5"] {
    assert_eq(
      target_file_error("# policy\n\n" + line),
      "targets.txt:3: expected a target such as safari:15.6",
    )
  }
  assert_eq(
    target_file_error("# policy\n  "),
    "Target file 'targets.txt' has no browser targets",
  )
  let result = parse_target_file("targets.txt", "safari:17.5")
  assert_eq(result.length(), 1)
}

///|
test "semantic target errors include physical lines even after comments" {
  for
    (bad, reason) in [
      ("chrome:x", "Expected a numeric browser version such as 15.6"),
      ("safari:0", "Browser major version must be positive"),
      (
        "edge:120", "Supported browser identifiers are chrome, firefox, and safari",
      ),
      ("safari:16", "Duplicate browser target safari:16"),
    ] {
    assert_eq(
      target_file_error(
        "safari:16\r\n# shared\r\n\r\n " + bad + " \r\nchrome:120",
      ),
      "targets.txt:4: " + reason,
    )
  }
}

///|
test "target files enforce the entry limit and decoded size limit" {
  let at_limit = Array::makei(16, i => "safari:17.\{i}\n").join("")
  assert_eq(parse_target_file("targets.txt", at_limit).length(), 16)
  assert_eq(
    target_file_error(at_limit + "chrome:117"),
    "targets.txt:17: supply at most 16 browser targets",
  )
  let max_size = "safari:17.5\n#" + " ".repeat(16371)
  assert_eq(max_size.length(), 16384)
  assert_eq(parse_target_file("targets.txt", max_size).length(), 1)
  assert_eq(
    target_file_error(max_size + " "),
    "Target file 'targets.txt' exceeds 16,384 UTF-16 code units",
  )
}

///|
fn target_file_error(contents : String) -> String {
  try {
    ignore(parse_target_file("targets.txt", contents))
    ""
  } catch {
    CliError(message) => message
  }
}

///|
test "a target file may start with a byte order mark" {
  for text in ["safari:17.5\r\n", "# desktop\nsafari:17.5"] {
    assert_eq(
      parse_target_file("targets.txt", "\u{FEFF}" + text),
      parse_target_file("targets.txt", text),
    )
  }
}
