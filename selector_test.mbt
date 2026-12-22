///|
test "rule findings keep the original colon location and do not inflate declaration coverage" {
  let css = "@media screen { .😀/*a\r\nb*/:is(a, :h\\61 s(.x)):has(.y){color:red} }"
  let r = @mooncssgate.check(css, [@mooncssgate.Target::parse("chrome:80")])
  assert_eq((r.declarations, r.covered_declarations), (1, 0))
  assert_eq(r.findings.map(f => (f.value, f.line, f.column)), [
    (":is", 2, 4),
    (":has", 2, 11),
  ])
  assert_eq(r.findings[0].property, "@selector")
  assert_true(r.findings[1].selector.has_prefix("@media screen { .😀:is"))
  let decoded : @mooncssgate.Report = @json.from_json(
    @json.parse(@json.to_json(r).stringify()),
  )
  assert_eq(decoded, r)
}

///|
test "false pseudo tokens and nested commas cannot start selector checks" {
  let css = "@supports selector(:has(p)){.a\\:has[data-s=':is(a,b)']:not([title=','])::where(.x){content:':focus-visible'}}"
  let t = @mooncssgate.Target::parse("chrome:60")
  assert_true(@mooncssgate.check(css, [t]).passes())
  let r = @mooncssgate.check(
    ":not(:is(.x,.y)):nth-child(2n of .x):focus-visible{}",
    [t],
  )
  assert_eq(r.findings.map(f => f.value), [
    ":is", ":nth-child", ":focus-visible",
  ])
  assert_eq(r.declarations, 0)
  assert_false(r.passes())
}

///|
test "selector occurrences match full scope once regardless of declaration edits" {
  let t = @mooncssgate.Target::parse("firefox:120")
  let css = ".card:has(img){color:red}"
  let r = @mooncssgate.check(
    css + css,
    [t],
    baseline=".card:has(img){color:green}",
  )
  assert_eq(r.findings.map(f => f.new_in_candidate), [false, true])
  assert_false(
    @mooncssgate.check("@media all{" + css + "}", [t], baseline=css).passes(),
  )
  assert_true(
    @mooncssgate.check(css, [@mooncssgate.Target::parse("firefox:121")]).passes(),
  )
}

///|
test "filtered child selectors recognize of after whitespace or comments" {
  let chrome = @mooncssgate.Target::parse("chrome:100")
  let supported = @mooncssgate.Target::parse("chrome:111")
  for pseudo in ["nth-child", "nth-last-child"] {
    for sep in [" ", " /**/", "/**/", "/**/ ", " /*a*//*b*/", "\r\n/*c*/"] {
      let css = "li:" + pseudo + "(2n" + sep + "of .item){color:red}"
      let r = @mooncssgate.check(css, [chrome, supported])
      assert_false(r.passes(), msg=css)
      assert_eq(r.findings.map(f => (f.feature, f.target, f.line, f.column)), [
        ("css.selectors." + pseudo + ".of_syntax", chrome, 1, 3),
      ])
    }
  }
}

///|
test "filter detection stays inside the correct function and preserves locations" {
  let t = @mooncssgate.Target::parse("chrome:100")
  let css = "li:nth-child(odd /* of .ignored */)[title=' of ']:is(:nth-last-child(2n /*\n*/\\6f F .item)){}"
  let r = @mooncssgate.check(css, [t])
  assert_eq(r.findings.map(f => (f.value, f.line, f.column)), [
    (":nth-last-child", 1, 54),
  ])
  assert_true(
    @mooncssgate.check("li:nth-child(2n /*of .x*/){color:red}", [t]).passes(),
  )
}

///|
test "commented filters survive baseline matching and batch summaries" {
  let t = @mooncssgate.Target::parse("chrome:100")
  let c = @mooncssgate.Catalog::bundled()
  let css = "li:nth-child(2n /**/of .item){color:red}"
  let old = "li:nth-child(2n of .item){color:red}"
  let batch = c.analyze_files(
    [
      { path: "a.css", candidate: css, baseline: Some(old), },
      { path: "b.css", candidate: css, baseline: None, },
    ],
    [t],
  )
  assert_false(batch.passes())
  assert_eq(batch.summary.total.retained, 1)
  assert_eq(batch.summary.total.introduced, 1)
  assert_eq(batch.summary.total.resolved, 0)
}
