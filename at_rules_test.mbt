///|
fn at_rule_check(css : String) -> @mooncssgate.Report raise {
  @mooncssgate.check(css, [@mooncssgate.Target::parse("safari:15")])
}

///|
test "rules without checked properties are read past without hiding later findings" {
  for
    rule in [
      "@charset \"utf-8\";", "@CHARSET 'utf-8';", "@namespace svg url(http://www.w3.org/2000/svg);",
      "@namespace \"http://www.w3.org/1999/xhtml\";", "@font-face{font-family:A;src:url(data:font/woff2;base64,d09GMg==) format(\"woff2\");unicode-range:U+0025-00FF,U+4??}",
      "@font-face /* } */ {src:url(\"a}.eot?#iefix\"),url(a@2x.woff)}", "@property --turn{syntax:\"<angle>\";inherits:false;initial-value:0deg}",
      "@counter-style dots{system:cyclic;symbols:\"\\25CF\" \"}\";suffix:\" \"}",
      "@font-feature-values Fira{@styleset{alt:1 2}}", "@-ms-viewport{width:device-width}",
      "@-moz-document url-prefix(){a{display:grid}}", "@-o-keyframes x{from{color:oklch(1 0 0)}}",
    ] {
    let report = at_rule_check(rule + "\n.a{grid-template-rows:subgrid}")
    assert_eq((report.declarations, report.imports), (1, 0))
    assert_eq(report.findings.map(f => (f.line, f.column)), [(2, 4)])
  }
}

///|
test "imports pass but stay visible because their files were not read" {
  let css =
    #|@charset "utf-8";
    #|@import"reset.css";
    #|@import url(https://fonts.test/css2?family=Inter:wght@400;700&display=swap);
    #|@import url("theme.css") layer(theme) supports(display: grid) screen;
    #|@layer base;
    #|.a { color: red }
    #|@import 'last.css'
  let targets = [@mooncssgate.Target::parse("safari:15")]
  let analysis = @mooncssgate.Catalog::bundled().analyze(
    css,
    targets,
    baseline="@import 'old.css';",
  )
  assert_true(analysis.report.passes())
  assert_eq((analysis.report.declarations, analysis.report.imports), (1, 4))
  assert_eq(analysis.summary().imports, 4)
  let batch = @mooncssgate.Catalog::bundled().analyze_files(
    [
      { path: "a.css", candidate: css, baseline: None, },
      { path: "b.css", candidate: "@import 'c.css';", baseline: None, },
    ],
    targets,
  )
  assert_eq(batch.summary.imports, 5)
  let decoded : @mooncssgate.Report = @json.from_json(
    @json.parse(@json.to_json(analysis.report).stringify()),
  )
  assert_eq(decoded, analysis.report)
}

///|
test "keyframe steps are checked and matched by animation and step" {
  let css =
    #|@media screen {
    #|  @keyframes open {
    #|    from { height: 0 }
    #|    50%, /* late */ to { height: 100dvh; filter: none }
    #|  }
    #|}
    #|@-webkit-keyframes "open" { to { color: oklch(1 0 0) } }
  let report = at_rule_check(css)
  assert_eq((report.declarations, report.covered_declarations), (4, 2))
  assert_eq(report.findings.map(f => (f.selector, f.property, f.line)), [
    ("@media screen { @keyframes open { 50%, to } }", "height", 4),
    ("@-webkit-keyframes \"open\" { to }", "color", 7),
  ])
  let target = @mooncssgate.Target::parse("safari:15")
  assert_true(@mooncssgate.check(css, [target], baseline=css).passes())
  let renamed = css.replace_all(old="keyframes open", new="keyframes shut")
  assert_false(@mooncssgate.check(renamed, [target], baseline=css).passes())
}

///|
test "conditions around keyframes still decide whether a finding is active" {
  let css = "@supports (text-wrap:balance){@keyframes a{to{width:1dvw}}}"
  let analysis = @mooncssgate.Catalog::bundled().analyze(css, [
    @mooncssgate.Target::parse("chrome:100"),
  ])
  assert_true(analysis.report.passes())
  assert_eq(analysis.excluded.length(), 1)
}

///|
test "page boxes, position fallbacks and starting styles hold real declarations" {
  let css =
    #|@page { margin: 1cm }
    #|@page :first { margin-top: 1lh; @top-right { content: counter(page); color: lab(1 0 0) } size: A4 }
    #|@position-try --below { inset-block: 1px; width: 1cqw }
    #|@starting-style { .a { height: 1dvh } }
  let report = @mooncssgate.check(css, [
    @mooncssgate.Target::parse("chrome:100"),
  ])
  assert_eq(report.declarations, 8)
  assert_eq(report.findings.map(f => (f.selector, f.property)), [
    ("@page :first", "margin-top"),
    ("@page :first { @top-right }", "color"),
    ("@position-try --below", "width"),
    ("@starting-style { .a }", "height"),
  ])
  let nested = @mooncssgate.check(".a{@starting-style{height:1dvh}}", [
    @mooncssgate.Target::parse("chrome:112"),
  ])
  assert_true(nested.passes())
  assert_eq(nested.declarations, 1)
}

///|
test "Internet Explorer hacks neither fail nor count as supported declarations" {
  let css =
    #|.a {
    #|  *display: grid;
    #|  *zoom:1;
    #|  filter: ProgID:DXImageTransform.Microsoft.gradient(startColorstr='#80000000', endColorstr='#80000000');
    #|  gap: 1px;
    #|  height: 1dvh
    #|}
    #|.b{*cursor:hand}
  let report = at_rule_check(css)
  assert_eq(report.declarations, 3)
  assert_eq(report.findings.map(f => (f.property, f.line)), [("height", 6)])
  // A universal selector is still a nested rule, and other colons still fail.
  assert_eq(at_rule_check(".a{* a:hover{color:red}}").findings.length(), 1)
  for bad in [".a{filter:blur(1px) color:red}", ".a{background:progid:x}"] {
    assert_true(
      attempt(bad, [safari15])
      is Some(@mooncssgate.InvalidCss("candidate", 1, _, _)),
    )
  }
}

///|
test "an unquoted -ms-filter is read like filter" {
  let css =
    #|.toast {
    #|  -ms-filter: progid:DXImageTransform.Microsoft.Alpha(Opacity=80);
    #|  -MS-FILTER:progid:DXImageTransform.Microsoft.Alpha(Opacity=80);
    #|  -ms-filter: "progid:DXImageTransform.Microsoft.Alpha(Opacity=80)";
    #|  height: 1dvh
    #|}
  let report = at_rule_check(css)
  assert_eq(report.declarations, 4)
  assert_eq(report.findings.map(f => (f.property, f.line)), [("height", 5)])
  for
    bad in [
      ".a{-ms-filter:alpha(opacity=80) color:red}", ".a{-ms-transform:progid:x}",
    ] {
    assert_true(
      attempt(bad, [safari15])
      is Some(@mooncssgate.InvalidCss("candidate", 1, _, _)),
    )
  }
}

///|
test "malformed or misplaced at-rules still refuse the stylesheet" {
  for
    bad in [
      "@import;",
      "@import screen;",
      "@import 'a.css' {}",
      "@import url(a b);",
      "@import 'a.css",
      "@charset utf-8;",
      "@namespace;",
      "@font-face;",
      "@font-face{src:url(a)",
      "@font-face{src:(a}}",
      "@keyframes{to{color:red}}",
      "@keyframes a;",
      "@keyframes a{color:red}",
      "@keyframes a{to{color:red}",
      "@keyframes a{to{.b{color:red}}}",
      "@page{",
      "@page{@media print{margin:0}}",
      "@page{@top-left;}",
      "@starting-style x{.a{color:red}}",
      ".a{@font-face{src:url(a)}}",
      ".a{@keyframes b{to{color:red}}}",
      "@media all{@charset 'utf-8';}",
      "@unknown{.a{color:red}}",
      "@media all{".repeat(32) + "@keyframes a{}" + "}".repeat(32),
    ] {
    assert_true(
      attempt(bad, [safari15])
      is Some(@mooncssgate.InvalidCss("candidate", 1, _, _)),
    )
  }
  let deep = depth => {
    "@font-face{x:" + "(".repeat(depth) + ")".repeat(depth) + "}"
  }
  assert_true(attempt(deep(64), [safari15]) is None)
  assert_true(attempt(deep(65), [safari15]) is Some(_))
}
