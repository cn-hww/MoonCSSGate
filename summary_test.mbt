///|
test "summary separates evidence from active risks and preserves target order" {
  let c = @mooncssgate.Catalog::bundled()
  let ts = [
    @mooncssgate.Target::parse("safari:14"),
    @mooncssgate.Target::parse("chrome:100"),
  ]
  let css = "@supports selector(:has(a)){.a{color:red;color:oklch(60% .1 30)}}"
  let a = c.analyze(css + css, ts, baseline=css)
  let s = a.summary()
  assert_eq(s.total.introduced, 2)
  assert_eq(s.total.retained, 2)
  assert_eq(s.total.uncertain, 4)
  assert_eq(s.total.fallbacks, 4)
  assert_eq(s.groups.map(g => g.target), ts)
  assert_eq(s.groups[0].counts.retained, 1)
  assert_eq(s.declarations, 4)
  let copy : @mooncssgate.RiskSummary = @json.from_json(
    @json.parse(@json.to_json(s).stringify()),
  )
  assert_eq(copy, s)
}

///|
test "summary keeps inactive and removed groups even on a pass" {
  let c = @mooncssgate.Catalog::bundled()
  let ts = [@mooncssgate.Target::parse("chrome:100")]
  let r = c.analyze(
    "@supports (grid-template-columns:subgrid){.a{grid-template-columns:subgrid}}",
    ts,
    baseline=".a{text-wrap:balance}",
  )
  assert_eq(r.summary().total.excluded, 1)
  assert_eq(r.summary().total.resolved, 1)
  assert_eq(r.summary().total.introduced, 0)
  assert_eq(c.analyze(".a{color:red}", ts).summary().groups, [])
}
