///|
let safari15 : @mooncssgate.Target = { browser: "safari", version: "15.6", }

///|
test "a parsed target retains its spelling and follows the same rules as check" {
  let target = @mooncssgate.Target::parse("safari:15.06.0")
  assert_eq(target.version, "15.06.0")
  let report = @mooncssgate.check(".a{grid-template-rows:subgrid}", [target])
  assert_eq(report.findings[0].target, target)
  for
    bad in ["chrome:", "chrome:x", "safari:0", "firefox:1.2.3.4.5", "edge:120"] {
    let rejected = try {
      ignore(@mooncssgate.Target::parse(bad[:]))
      false
    } catch {
      @mooncssgate.InvalidTarget(_) => true
      _ => false
    }
    assert_true(rejected)
  }
}

///|
test "custom tokens and asset URLs preserve following checks and baseline counts" {
  for
    prefix in [
      "--色:red", "--Theme🌙:夜", "--clock:12:30", "--tokens: [a:b] : var(--色, red)",
      "background:url(icons/user@2x.png)", "background:URL( https://cdn.test/a@2x.png )",
      "background:image-set(uRL(icon@2x.png) 2x, url('icon (1).png') 1x)", "background:url(data:image/svg+xml;charset=utf8,%3Csvg%3E)",
      "background:url(icons/*raw[@2x.png)", "background:url(  \"a ) b@2x.png\")",
    ] {
    let css = ".a{" + prefix + ";\r\n  grid-template-columns:subgrid}"
    let report = @mooncssgate.check(css, [safari15])
    assert_eq((report.declarations, report.covered_declarations), (2, 1))
    assert_eq(report.findings.length(), 1)
    let finding = report.findings[0]
    assert_eq((finding.line, finding.column), (2, 3))
    assert_eq(finding.property, "grid-template-columns")
    assert_false(report.passes())
    assert_true(@mooncssgate.check(css, [safari15], baseline=css).passes())
  }
}

///|
test "URL and custom property support stays bounded and local to values" {
  for
    bad in [
      "--:x", "--a b:12:30", "--clock:[12:30)", "color:red background:blue", "background:myurl(user@2x.png)",
      "background:url(a b)", "background:url(a(b))", "background:url(a'b)", "background:url(a\\b)",
      "background:url(unclosed", "background:url(x\u0001)", "background:url(x\u007f)",
      "color:@import",
    ] {
    assert_true(
      attempt(".a{" + bad + "}", [safari15])
      is Some(@mooncssgate.InvalidCss("candidate", _, _, _)),
    )
  }
  let nested = depth => {
    ".a{--img:" +
    "f(".repeat(depth) +
    "url(icon@2x.png)" +
    ")".repeat(depth) +
    "}"
  }
  assert_true(
    attempt("", [safari15], baseline=nested(64))
    is Some(@mooncssgate.InvalidCss("baseline", _, _, _)),
  )
  assert_true(@mooncssgate.check(nested(63), [safari15]).passes())
}

///|
test "selector comments cannot reuse a descendant baseline for a compound" {
  let rule = "{grid-template-columns:subgrid}"
  let descendant = ".a .b" + rule
  let compound = ".a.b" + rule
  for selector in [".a/**/.b", ".a/* note *//**/.b", ".a/*\n*/.b"] {
    let candidate = selector + rule
    let report = @mooncssgate.check(candidate, [safari15], baseline=descendant)
    assert_false(report.passes())
    assert_true(report.findings[0].new_in_candidate)
    assert_eq(report.findings[0].selector, ".a.b")
    assert_true(
      @mooncssgate.check(candidate, [safari15], baseline=compound).passes(),
    )
    assert_false(
      @mooncssgate.check(descendant, [safari15], baseline=candidate).passes(),
    )
  }
  for selector in [".a /**/.b", ".a/**/ .b", ".a /**/ .b"] {
    let candidate = selector + rule
    assert_true(
      @mooncssgate.check(candidate, [safari15], baseline=descendant).passes(),
    )
    assert_false(
      @mooncssgate.check(candidate, [safari15], baseline=compound).passes(),
    )
  }
}

///|
test "comment normalization respects quoted text, scopes and token boundaries" {
  let rule = "{text-wrap:balance}"
  let css = "@supports selector(.a/**/.b) { :is(.a/*\n*/.b)[title='/**/']" +
    rule +
    "}"
  let old = css.replace_all(old=".a/**/.b", new=".a .b")
  let report = @mooncssgate.check(css, [safari15], baseline=old)
  assert_false(report.passes())
  assert_eq(
    report.findings[0].selector,
    "@supports selector(.a.b) { :is(.a.b)[title='/**/'] }",
  )
  assert_eq(report.findings[0].line, 2)
  let separated = "[data-x=a/**/i]" + rule
  let joined = "[data-x=ai]" + rule
  assert_false(
    @mooncssgate.check(separated, [safari15], baseline=joined).passes(),
  )
  let mixed = ".a/**/.b" + rule + ".a .b" + rule + ".a.b" + rule
  let duplicates = @mooncssgate.check(
    mixed,
    [safari15],
    baseline=".a .b" + rule + ".a.b" + rule,
  )
  assert_eq(duplicates.findings.map(f => f.new_in_candidate), [
    false, false, true,
  ])
  assert_true(
    attempt(".a/* unfinished", [safari15])
    is Some(@mooncssgate.InvalidCss("candidate", _, _, _)),
  )
}

///|
test "container query paths distinguish otherwise identical declarations" {
  let css = "@layer cards {\n@CONTAINER Catalog (inline-size >= 36rem) {\n@container style(--wide: true) {\n  .title { text-wrap: balance }\n}}}"
  let report = @mooncssgate.check(css, [safari15], baseline="\n" + css)
  assert_true(report.passes())
  assert_eq(report.declarations, 1)
  assert_eq((report.findings[0].line, report.findings[0].column), (4, 12))
  assert_eq(
    report.findings[0].selector,
    "@layer cards { @container Catalog (inline-size >= 36rem) { @container style(--wide: true) { .title } } }",
  )
  let renamed = css.replace_all(old="Catalog", new="catalog")
  assert_false(@mooncssgate.check(renamed, [safari15], baseline=css).passes())
}

///|
test "container query structure follows the shared group depth limit" {
  for
    css in [
      "@container /* empty */ {}", "@container (width > 2em);", "@container (width > 2em { .card {} }",
      "@container Card { .card {}",
    ] {
    assert_true(
      attempt(".card {}", [safari15], baseline=css)
      is Some(@mooncssgate.InvalidCss("baseline", _, _, _)),
    )
  }
  let start = "@media screen { @container (width > 2em) {".repeat(16)
  let end = "}".repeat(32)
  assert_true(@mooncssgate.check(start + end, [safari15]).passes())
  assert_true(
    attempt(start + "@container Card {}" + end, [safari15])
    is Some(@mooncssgate.InvalidCss("candidate", _, _, _)),
  )
}

///|
test "whitespace shorthand and longhand use separate browser thresholds" {
  let css = ".transcript { white-space: pre-line; white-space-collapse: preserve-breaks; white-space: PRESERVE-BREAKS /* comment */ ! important; }"
  let targets : Array[@mooncssgate.Target] = [
    { browser: "safari", version: "17.4", },
    { browser: "firefox", version: "123", },
    { browser: "chrome", version: "114", },
  ]
  let report = @mooncssgate.check(css, targets)
  assert_eq(report.declarations, 3)
  assert_eq(report.covered_declarations, 2)
  assert_eq(
    report.findings.map(f => (f.feature, f.target.browser, f.supported_since)),
    [
      ("css.properties.white-space-collapse.preserve-breaks", "firefox", "124"),
      ("css.properties.white-space.preserve-breaks", "safari", "18"),
      ("css.properties.white-space.preserve-breaks", "firefox", "124"),
    ],
  )
  assert_true(@mooncssgate.check(css, targets, baseline=css).passes())
  let duplicated = css + css
  assert_eq(
    @mooncssgate.check(duplicated, targets, baseline=css).findings
    .filter(f => f.new_in_candidate)
    .length(),
    3,
  )
}

///|
test "whitespace availability and untracked value shapes" {
  let css = ".code { white-space: break-spaces; white-space-collapse: break-spaces; white-space-collapse: preserve-spaces; white-space: preserve wrap; white-space-collapse: wrap; white-space: var(--mode); }"
  let report = @mooncssgate.check(css, [
    { browser: "safari", version: "13.1", },
    { browser: "firefox", version: "124", },
  ])
  assert_eq(report.declarations, 6)
  assert_eq(report.covered_declarations, 3)
  assert_eq(report.findings.map(f => (f.feature, f.supported_since)), [
    ("css.properties.white-space-collapse.break-spaces", "17.4"),
    ("css.properties.white-space-collapse.preserve-spaces", "unavailable"),
  ])
}

///|
test "feature queries retain their condition, nesting, and source location" {
  let css = "@layer components {\n@SUPPORTS (display: grid) and selector(.card:has(img)) {\n.card { grid-template-rows: subgrid }\n}}"
  let report = @mooncssgate.check(css, [safari15], baseline="\n" + css)
  assert_true(report.passes())
  assert_eq(report.declarations, 1)
  assert_eq(report.findings[0].line, 3)
  assert_eq(
    report.findings[0].selector,
    "@layer components { @supports (display: grid) and selector(.card:has(img)) { .card } }",
  )
  let changed = css.replace_all(old="display: grid", new="display: flex")
  assert_false(@mooncssgate.check(changed, [safari15], baseline=css).passes())
}

///|
test "feature query structure errors identify the affected input" {
  for
    css in [
      "@supports {}", "@supports /* empty */ {}", "@supports (display: grid);", "@supports (display: grid) { .card {}",
      "@supports (display: grid { .card {} }",
    ] {
    assert_true(
      attempt(css, [safari15])
      is Some(@mooncssgate.InvalidCss("candidate", _, _, _)),
    )
  }
  let css = "@supports (display: grid) { .card { aspect-ratio: 1 } }"
  assert_eq(@mooncssgate.check(css, [safari15]).covered_declarations, 1)
}

///|
test "named layer context remains visible within media scopes" {
  let css = "@layer reset, app.cards;\n@LAYER app.cards {\n@media (min-width: 48em) {\n.card { grid-template-rows: subgrid }\n}}"
  let report = @mooncssgate.check(css, [safari15], baseline="\n" + css)
  assert_true(report.passes())
  assert_eq(report.declarations, 1)
  assert_eq(
    report.findings[0].selector,
    "@layer app.cards { @media (min-width: 48em) { .card } }",
  )
  assert_eq(report.findings[0].line, 4)
  let changed = css.replace_all(old="app.cards", new="app.Cards")
  assert_false(@mooncssgate.check(changed, [safari15], baseline=css).passes())
  let nested = @mooncssgate.check(
    "@layer app { @layer components { .card { grid-template-rows: subgrid } } }",
    [safari15],
  )
  assert_eq(
    nested.findings[0].selector,
    "@layer app { @layer components { .card } }",
  )
}

///|
test "layer statements and group boundaries are validated" {
  for
    css in [
      "@layer { .card {} }", "@layer app, { .card {} }", "@layer app..cards;", "@layer -9bad;",
      "@layer app.INHERIT { .card {} }", "@layer base, revert-layer;", "@layer app,;",
      "@layer app { .card {}", "@layer app { @import 'x.css'; }", "@ layer app {}",
    ] {
    assert_true(
      attempt(css, [safari15])
      is Some(@mooncssgate.InvalidCss("candidate", _, _, _)),
    )
  }
  assert_true(
    @mooncssgate.check("@layer reset, app.cards; @layer app.cards {}", [
      safari15,
    ]).passes(),
  )
}

///|
test "text wrapping distinguishes minor versions, property spellings and missing support" {
  let css = ".title { text-wrap: BALANCE /* heading */ ! important; } .copy { text-wrap-style: pretty; }"
  let report = @mooncssgate.check(css, [
    { browser: "safari", version: "17.4.9", },
    { browser: "safari", version: "17.5.0", },
    { browser: "safari", version: "17.10", },
    { browser: "chrome", version: "117", },
    { browser: "firefox", version: "124", },
  ])
  assert_eq(report.covered_declarations, 2)
  assert_eq(report.findings.map(f => (f.target.version, f.supported_since)), [
    ("17.4.9", "17.5"),
    ("17.4.9", "26"),
    ("17.5.0", "26"),
    ("17.10", "26"),
    ("117", "130"),
    ("124", "unavailable"),
  ])
  let longhand = @mooncssgate.check(".title{text-wrap-style:balance}", [
    { browser: "chrome", version: "114", },
  ])
  assert_eq(longhand.findings[0].supported_since, "130")
  let pretty = @mooncssgate.check(".copy{text-wrap:pretty}", [
    { browser: "chrome", version: "117", },
  ])
  assert_true(pretty.passes())
  assert_eq(pretty.covered_declarations, 1)
  let other = @mooncssgate.check(".title{text-wrap:var(--balance)}", [safari15])
  assert_eq(other.covered_declarations, 0)
}

///|
test "row subgrid and combined container modes retain independent evidence" {
  let css = ".catalog { container-type: SCROLL-STATE /* note */ size ! important; }\n.card { grid-template-rows: subgrid [top]; }"
  let targets : Array[@mooncssgate.Target] = [
    { browser: "chrome", version: "132", },
    { browser: "firefox", version: "109", },
    { browser: "safari", version: "15.6", },
  ]
  let report = @mooncssgate.check(css, targets)
  assert_eq(report.covered_declarations, 2)
  assert_eq(report.findings.map(f => (f.feature, f.supported_since)), [
    ("css.properties.container-type.scroll-state", "133"),
    ("css.properties.container-type.size", "110"),
    ("css.properties.container-type.scroll-state", "unavailable"),
    ("css.properties.container-type.size", "16"),
    ("css.properties.container-type.scroll-state", "unavailable"),
    ("css.properties.grid-template-rows.subgrid", "16"),
  ])
  let retained = @mooncssgate.check(css, targets, baseline=css)
  assert_true(retained.passes())
  assert_eq(retained.findings.length(), 6)
  assert_true(
    @mooncssgate.check(css, [{ browser: "chrome", version: "133", }]).passes(),
  )
  assert_eq(
    @mooncssgate.check(
      ".a{container-type:size;container-type:inline-size scroll-state}",
      [safari15],
    ).findings.length(),
    3,
  )
  assert_eq(
    @mooncssgate.check(
      ".a{container-type:var(--mode);grid-template-rows:subgridder}",
      [safari15],
    ).covered_declarations,
    0,
  )
}

///|
fn attempt(
  css : String,
  targets : Array[@mooncssgate.Target],
  baseline? : String,
) -> @mooncssgate.GateError? {
  try {
    ignore(@mooncssgate.check(css, targets, baseline?))
    None
  } catch {
    error => Some(error)
  }
}

///|
test "added subgrid breaks Safari 15 but not Chrome 117" {
  let candidate = ".cards {\r\n  grid-template-columns: SUBGRID [start];\r\n}"
  let report = @mooncssgate.check(
    candidate,
    [safari15, { browser: "chrome", version: "117", }],
    baseline=".cards { grid-template-columns: 1fr; }",
  )
  assert_false(report.passes())
  assert_eq(report.findings.length(), 1)
  let issue = report.findings[0]
  assert_eq(issue.feature, "css.properties.grid-template-columns.subgrid")
  assert_eq(issue.supported_since, "16")
  assert_eq((issue.line, issue.column), (2, 3))
  assert_true(
    @mooncssgate.check(candidate, [{ browser: "safari", version: "16.0", }]).passes(),
  )
}

///|
test "baseline matches occurrences one to one and exposes retained evidence" {
  let old = ".a { aspect-ratio: 1; }"
  let report = @mooncssgate.check(
    old + "\n" + old,
    [{ browser: "firefox", version: "88", }],
    baseline=old,
  )
  assert_eq(report.findings.map(f => f.new_in_candidate), [false, true])
  assert_false(report.passes())
  let unchanged = @mooncssgate.check(old, report.targets, baseline=old)
  assert_true(unchanged.passes())
  assert_eq(unchanged.findings.length(), 1)
  assert_true(
    @mooncssgate.check("", report.targets, baseline=old).findings.is_empty(),
  )
}

///|
test "quotes, comments and function separators do not fabricate declarations" {
  let css = ".a[data-data='}'] { content: 'aspect-ratio: 1; }'; /* container-type: inline-size; */ background: url(\"a;b\"); container-type: INLINE-SIZE /* trailing */ !important; }"
  let report = @mooncssgate.check(css, [safari15])
  assert_eq(report.declarations, 3)
  assert_eq(report.covered_declarations, 1)
  assert_eq(report.findings[0].property, "container-type")
  let unrelated = @mooncssgate.check(
    ".a { grid-template-columns: subgridder; }",
    [safari15],
  )
  assert_eq(unrelated.covered_declarations, 0)
}

///|
test "report round trip and deterministic output" {
  let report = @mooncssgate.check(".x {aspect-ratio: 16/9}", [
    { browser: "chrome", version: "87", },
  ])
  let serialized = @json.to_json(report).stringify()
  let decoded : @mooncssgate.Report = @json.from_json(@json.parse(serialized))
  assert_eq(decoded, report)
  assert_eq(
    @json.to_json(@mooncssgate.check(".x {aspect-ratio: 16/9}", report.targets)).stringify(),
    serialized,
  )
}

///|
test "unsupported structure and malformed input refuse without poisoning later calls" {
  for
    css in [
      "@import 'other.css';", "@scope (.a) { .b { aspect-ratio: 1; } }", ".a { .b { aspect-ratio: 1; } }",
      ".a { aspect-ratio: 1", ".a { background: url(\"open\"); /*", ".a { color: rgb(1, 2] }",
      ".a { col\\\nr: red; }", ".a { color: red aspect-ratio: 1 }",
    ] {
    let attempted = attempt(css, [safari15])
    assert_true(
      attempted is Some(@mooncssgate.InvalidCss("candidate", _, _, _)),
    )
  }
  let attempted = attempt(".a {}", [safari15], baseline="@import 'older.css';")
  assert_true(attempted is Some(@mooncssgate.InvalidCss("baseline", 1, 1, _)))
  assert_true(@mooncssgate.check(".a { color: red }", [safari15]).passes())
}

///|
test "nested media scopes are visible and matched independently of source lines" {
  let css = "@MEDIA screen {\r\n@media(min-width: 48em) {\r\n  .card { grid-template-rows: subgrid }\r\n}}"
  let report = @mooncssgate.check(css, [safari15], baseline="\n" + css)
  assert_true(report.passes())
  let finding = report.findings[0]
  assert_eq(
    finding.selector,
    "@media screen { @media (min-width: 48em) { .card } }",
  )
  assert_eq((finding.line, finding.column), (3, 11))
  assert_eq(report.covered_declarations, 1)
  let decoded : @mooncssgate.Report = @json.from_json(
    @json.parse(@json.to_json(report).stringify()),
  )
  assert_eq(decoded, report)
  for
    other in [
      ".card { grid-template-rows: subgrid }", "@media print { @media (min-width: 48em) { .card { grid-template-rows: subgrid } } }",
      "@media (min-width: 48em) { @media screen { .card { grid-template-rows: subgrid } } }",
    ] {
    assert_false(@mooncssgate.check(css, [safari15], baseline=other).passes())
  }
}

///|
test "media groups reject incomplete blocks, other at-rules and excess depth" {
  let open_group = "@media all {"
  for
    css in [
      "@media (width > 2px);",
      "@mediator all { .card { aspect-ratio: 1 } }",
      "@media all { @import 'other.css'; }",
      "@media all { .card { aspect-ratio: 1 }",
      "@media all { .card { @media screen { aspect-ratio: 1 } } }",
      "@media all { .card {} }}",
      open_group.repeat(33) + "}".repeat(33),
    ] {
    assert_true(
      attempt(css, [safari15])
      is Some(@mooncssgate.InvalidCss("candidate", _, _, _)),
    )
  }
  let bounded = open_group.repeat(32) + ".card {}" + "}".repeat(32)
  assert_true(@mooncssgate.check(bounded, [safari15]).passes())
}

///|
test "bounded versions, nonempty matrix and stylesheet limits" {
  for version in ["", "0", "15.", "15.6-beta", "123456", "15.1.2.3.4"] {
    let actual = attempt("", [{ browser: "safari", version, }])
    assert_true(actual is Some(@mooncssgate.InvalidTarget(_)))
  }
  assert_true(attempt("", []) is Some(@mooncssgate.InvalidTarget(_)))
  assert_true(
    attempt("", [safari15, safari15]) is Some(@mooncssgate.InvalidTarget(_)),
  )
  assert_true(@mooncssgate.check(" ".repeat(1_000_000), [safari15]).passes())
  assert_true(
    attempt(" ".repeat(1_000_001), [safari15])
    is Some(@mooncssgate.InvalidCss(_, 1, 1, _)),
  )
}
