///|
test "diagnostics protect command boundaries and distinguish retained notices" {
  let css = ".a{\n text-wrap:balance}"
  let ts = [@gate.Target::parse("chrome:100")]
  let r = @gate.Catalog::bundled().analyze(css + css, ts, baseline=css).report
  let file = "C:\\site,100%.css\r\n::error::"
  assert_eq(
    annotation(file, r.findings[0]),
    "::notice file=C%3A\\site%2C100%25.css%0D%0A%3A%3Aerror%3A%3A,line=2,col=2::css.properties.text-wrap.balance on chrome 100 (requires 114)",
  )
  assert_true(
    annotation("site.css", r.findings[1]).has_prefix(
      "::error file=site.css,line=3,col=2::",
    ),
  )
  assert_eq(escape_command("%0A\n::error::a,b\r"), "%250A%0A::error::a,b%0D")
}

///|
test "totals mention imported stylesheets only when some were left unread" {
  let ts = [@gate.Target::parse("chrome:100")]
  let catalog = @gate.Catalog::bundled()
  assert_eq(
    totals(catalog.analyze(".a{color:red}", ts).summary()),
    "CSS risks: 0 new, 0 retained, 0 resolved, 0 excluded",
  )
  assert_eq(
    totals(catalog.analyze("@import 'a.css';", ts).summary()),
    "CSS risks: 0 new, 0 retained, 0 resolved, 0 excluded\n::notice::Imported stylesheets not checked: 1",
  )
}
