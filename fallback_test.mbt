///|
test "prior literals retain exact evidence without clearing a new risk" {
  let c = @mooncssgate.Catalog::bundled()
  let t = @mooncssgate.Target::parse("chrome:100")
  let css = ".a{color:red;\n color:#abcdff; color:oklch(60% .1 30)}"
  let r = c.analyze(css, [t])
  assert_false(r.report.passes())
  assert_eq(r.fallbacks.map(f => (f.line, f.column, f.value)), [
    (2, 2, "#abcdff"),
  ])
  assert_eq(r.fallbacks[0].finding, r.report.findings[0])
  let copy : @mooncssgate.Analysis = @json.from_json(
    @json.parse(@json.to_json(r).stringify()),
  )
  assert_eq(copy, r)
}

///|
test "fallbacks respect physical block, priority, order and target availability" {
  let c = @mooncssgate.Catalog::bundled()
  let ts = [
    @mooncssgate.Target::parse("chrome:28"),
    @mooncssgate.Target::parse("chrome:55"),
  ]
  let r = c.analyze(".x{display:block;display:flex;display:grid}", ts)
  assert_eq(r.fallbacks.map(f => f.value), ["block", "block", "flex"])
  for
    css in [
      ".a{color:red}.a{color:lab(1 2 3)}", ".a{color:lab(1 2 3);color:red}", ".a{color:red!important;color:lab(1 2 3)}",
      ".a{color:var(--x);color:lab(1 2 3)}", ".a{color:#ggg;color:lab(1 2 3)}", ".a{color:red;&{color:lab(1 2 3)}}",
    ] {
    assert_true(c.analyze(css, ts).fallbacks.is_empty())
  }
}
