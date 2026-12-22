///|
test "keyword spelling can change without hiding priority changes" {
  let c = @mooncssgate.Catalog::bundled()
  let ts = [@mooncssgate.Target::parse("chrome:100")]
  let old = ".a{text-wrap:BALANCE !important}"
  let css = ".a{text-wrap:b\\61 lance!important}"
  assert_false(c.check(css, ts, baseline=old).passes())
  let r = c.analyze(css, ts, baseline=old)
  assert_true(r.report.passes())
  assert_eq(r.retained().length(), 1)
  assert_eq(r.resolved, [])
  for changed in [".a{text-wrap:balance}", ".b{text-wrap:balance!important}"] {
    let diff = c.analyze(changed, ts, baseline=old)
    assert_eq(diff.introduced().length(), 1)
    assert_eq(diff.resolved.length(), 1)
    assert_false(diff.report.passes())
  }
}

///|
test "duplicate matches consume baseline positions in source order per feature" {
  let c = @mooncssgate.Catalog::bundled()
  let ts = [
    @mooncssgate.Target::parse("chrome:100"),
    @mooncssgate.Target::parse("safari:15.6"),
  ]
  let one = ".a{text-wrap:balance}"
  let two = one + "\n" + one
  let r = c.analyze(one, ts, baseline=two)
  assert_eq(r.resolved.map(f => (f.line, f.target, f.new_in_candidate)), [
    (2, ts[0], false),
    (2, ts[1], false),
  ])
  assert_eq(r.retained().length(), 2)
  assert_eq(r, c.analyze(one, ts, baseline=two))
  let copy : @mooncssgate.Analysis = @json.from_json(
    @json.parse(@json.to_json(r).stringify()),
  )
  assert_eq(copy, r)
  let extra = c.analyze(two, ts, baseline=one)
  assert_eq(extra.introduced().map(f => f.line), [2, 2])
  assert_eq(extra.resolved, [])
}

///|
test "case-sensitive names and inactive baseline branches" {
  let c = @mooncssgate.Catalog::bundled()
  let ts = [@mooncssgate.Target::parse("safari:15.6")]
  let old = ".a{grid-template-columns:subgrid [Col]}"
  let r = c.analyze(".a{grid-template-columns:subgrid [col]}", ts, baseline=old)
  assert_eq(r.introduced().length(), 1)
  assert_eq(r.resolved.length(), 1)
  let hidden = "@supports (grid-template-columns: subgrid) {" + old + "}"
  assert_eq(c.analyze(".a{color:red}", ts, baseline=hidden).resolved, [])
}
