///|
test "conditions use target-specific three-valued logic and preserve all findings" {
  let c = @mooncssgate.Catalog::bundled()
  let targets = [
    @mooncssgate.Target::parse("chrome:100"),
    @mooncssgate.Target::parse("chrome:115"),
  ]
  let css = "@supports (text-wrap:balance){.x{grid-template-rows:subgrid}}"
  let r = c.analyze(css, targets)
  assert_eq(r.excluded.map(f => f.target.version), ["100"])
  assert_eq(r.report.findings.map(f => f.target.version), ["115"])
  assert_eq(c.check(css, targets).findings.length(), 2)
  let decoded : @mooncssgate.Analysis = @json.from_json(
    @json.parse(@json.to_json(r).stringify()),
  )
  assert_eq(decoded, r)
}

///|
test "unknown guards never excuse a risk without a decisive false operand" {
  let c = @mooncssgate.Catalog::bundled()
  let t = @mooncssgate.Target::parse("chrome:100")
  let tail = "{.x{grid-template-columns:subgrid}}"
  for
    (expr, skip, unknown) in [
      ("(text-wrap:balance) and selector(.a)", true, false),
      ("(text-wrap:balance) or selector(.a)", false, true),
      ("not (text-wrap:balance)", false, false),
      ("not ((text-wrap:balance) or (display:grid))", true, false),
      ("(display:grid) and (display:flex) or (text-wrap:balance)", false, true),
      ("(display:grid){@supports (text-wrap:balance)", true, false),
    ] {
    let css = "@supports " +
      expr +
      tail +
      (if expr.contains("{") { "}" } else { "" })
    let r = c.analyze(css, [t])
    assert_eq(r.report.passes(), skip)
    assert_eq(!r.uncertain.is_empty(), unknown)
  }
}
