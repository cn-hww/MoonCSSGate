///|
test "escaped names preserve raw selectors and actual declaration positions" {
  let t = @mooncssgate.Target::parse("safari:15.6")
  let css = "@m\\65 dia all{\r\n.\\31 2\\:col{col\\6fr:red;--\\1F319 :12:30;\r\n  \\000067 rid-template-columns:subgrid}}"
  let r = @mooncssgate.check(css, [t])
  assert_eq((r.declarations, r.covered_declarations), (3, 1))
  let f = r.findings[0]
  assert_eq(f.selector, "@media all { .\\31 2\\:col }")
  assert_eq(f.property, "grid-template-columns")
  assert_eq((f.line, f.column), (3, 3))
  assert_true(
    @mooncssgate.check(
      css,
      [t],
      baseline=css.replace_all(old="\\000067 ", new="g"),
    ).passes(),
  )
}

///|
test "escaped delimiters are not selectors, blocks, comments or declaration separators" {
  let t = @mooncssgate.Target::parse("safari:15")
  let rule = "{--token:a\\;b\\}c; background:u\\72 l(img@2x.png); grid-template-rows:subgrid}"
  for
    selector in [
      ".a\\:b", ".a\\{b", ".a\\ ", ".a\\,b", ".a\\00002Eb", ".a\u00a0",
    ] {
    let r = @mooncssgate.check(selector + rule, [t], baseline=".a" + rule)
    assert_eq(r.declarations, 3)
    assert_eq(r.findings[0].selector, selector)
    assert_false(r.passes())
  }
  assert_false(
    @mooncssgate.check(".a\\:b" + rule, [t], baseline=".a:b" + rule).passes(),
  )
}

///|
test "invalid escapes fail at the backslash and leave later scans independent" {
  let t = @mooncssgate.Target::parse("chrome:80")
  for tail in ["\\", "\\\r\n", "\\0 ", "\\D800", "\\110000"] {
    let rejected = try {
      ignore(
        @mooncssgate.check("", [t], baseline=".😀{\r\n  " + tail + ":1}"),
      )
      false
    } catch {
      @mooncssgate.InvalidCss("baseline", 2, 3, _) => true
      _ => false
    }
    assert_true(rejected)
  }
  let r = @mooncssgate.check(".😀{\\61 spect-ratio:1}", [t])
  assert_eq(r.findings[0].column, 4)
}
