///|
test "form sizing preserves spelling and distinguishes availability from thresholds" {
  let css = "textarea { FIELD-SIZING: Content !IMPORTANT; field-sizing: fixed }"
  let targets = [
    @mooncssgate.Target::parse("chrome:122"),
    @mooncssgate.Target::parse("chrome:123"),
    @mooncssgate.Target::parse("firefox:145"),
    @mooncssgate.Target::parse("safari:26.1"),
    @mooncssgate.Target::parse("safari:26.2"),
    @mooncssgate.Target::parse("safari:26.10"),
  ]
  let report = @mooncssgate.check(css, targets)
  assert_eq(report.covered_declarations, 2)
  assert_eq(report.findings.length(), 6)
  for index, keyword in ["content", "fixed"] {
    for
      i, (browser, minimum) in [
        ("chrome", "123"),
        ("firefox", "unavailable"),
        ("safari", "26.2"),
      ] {
      let f = report.findings[index * 3 + i]
      assert_eq(f.feature, "css.properties.field-sizing." + keyword)
      assert_eq((f.target.browser, f.supported_since), (browser, minimum))
    }
  }
  assert_eq(report.findings[0].value, "Content !IMPORTANT")
  assert_true(@mooncssgate.check(css, targets, baseline=css).passes())
}

///|
test "field sizing ignores unresolved or malformed values and detects a changed mode" {
  let css = "textarea{field-sizing:var(--mode);field-sizing:contents;field-sizing:fixed content;field-sizing:'content';field-sizing:fixed!important!;field-sizing:content}"
  let report = @mooncssgate.check(
    css,
    [@mooncssgate.Target::parse("safari:26")],
    baseline="textarea{field-sizing:fixed}",
  )
  assert_eq((report.declarations, report.covered_declarations), (6, 1))
  assert_false(report.passes())
  assert_eq(report.findings[0].value, "content")
}
