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

///|
test "zero and out-of-range escapes are replacement characters outside names" {
  let t = @mooncssgate.Target::parse("chrome:80")
  let css = "@media \\0screen{.\\0 a{width:7ch\\0;color:red\\0/;height:1dvh\\D800;top:1dvh}}\n@media (min-width:0\\0 ){b{top:1dvh\\110000 }}"
  let r = @mooncssgate.check(css, [t])
  assert_eq(r.declarations, 5)
  assert_eq(r.findings.map(f => (f.selector, f.property, f.column)), [
    ("@media \\0screen { .\\0 a }", "top", 65),
  ])
  assert_true(@mooncssgate.check(css, [t], baseline=css).passes())
  assert_false(
    @mooncssgate.check(
      css,
      [t],
      baseline=css.replace_all(old=".\\0 a", new=".a"),
    ).passes(),
  )
  let v = @mooncssgate.parse_value("7ch\\0")
  assert_true(v.parts is [Dimension("7", "ch\u{FFFD}")])
}

///|
test "a byte order mark never reaches rules, selectors or positions" {
  let t = @mooncssgate.Target::parse("chrome:80")
  let mark = "\u{FEFF}"
  for
    css in [
      ".a{height:1dvh}", "@charset \"utf-8\";.a{height:1dvh}", "@import \"a.css\";.a{height:1dvh}",
      "@media print{.a{height:1dvh}}", "",
    ] {
    let plain = @mooncssgate.check(css, [t])
    assert_eq(@mooncssgate.check(mark + css, [t]), plain)
    assert_true(@mooncssgate.check(mark + css, [t], baseline=css).passes())
    assert_true(@mooncssgate.check(css, [t], baseline=mark + css).passes())
  }
  let full = ".a{color:red}" + " ".repeat(1_000_000 - 13)
  assert_true(@mooncssgate.check(mark + full, [t]).passes())
  let r = @mooncssgate.check(".a{height:1dvh}" + mark + ".b{height:1dvh}", [t])
  assert_eq(r.findings[1].selector, mark + ".b")
}
