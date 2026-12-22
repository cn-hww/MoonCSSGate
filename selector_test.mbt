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
