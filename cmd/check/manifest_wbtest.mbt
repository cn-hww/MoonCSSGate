///|
test "manifest preserves spaces, reads CRLF and rejects ambiguous rows" {
  assert_eq(manifest("# assets\r\nsite a.css\told.css\r\nnew.css\n"), [
    ("site a.css", Some("old.css")),
    ("new.css", None),
  ])
  for bad in ["", "a\ta\tb", "a\t", "a\na", "\tb"] {
    let rejected = try {
      ignore(manifest(bad))
      false
    } catch {
      _ => true
    }
    assert_true(rejected)
  }
}

///|
test "a byte order mark is not part of the first path or comment" {
  assert_eq(manifest("\u{FEFF}new.css\told.css\r\n"), [
    ("new.css", Some("old.css")),
  ])
  assert_eq(manifest("\u{FEFF}# assets\nnew.css\n"), [("new.css", None)])
}

///|
test "a file that cannot be read is named in the error" {
  let message = try {
    ignore(read_input("examples/no-such-file.css"))
    ""
  } catch {
    CliError(message) => message
  }
  assert_true(
    message.has_prefix("Cannot read 'examples/no-such-file.css' as UTF-8: "),
  )
}
