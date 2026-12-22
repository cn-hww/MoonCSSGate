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
