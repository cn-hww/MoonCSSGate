///|
test "overflow pair and clip have separate thresholds in stable target order" {
  let targets = [
    "chrome:67", "chrome:68", "chrome:90", "firefox:60", "firefox:61", "firefox:81",
    "safari:13", "safari:13.1", "safari:16",
  ].map(t => @mooncssgate.Target::parse(t[:]))
  let css = ".panel{overflow:CLIP/**/auto !important}"
  let report = @mooncssgate.check(css, targets)
  assert_eq(report.covered_declarations, 1)
  assert_eq(report.findings.map(f => (f.target.version, f.supported_since)), [
    ("67", "68"),
    ("67", "90"),
    ("68", "90"),
    ("60", "61"),
    ("60", "81"),
    ("61", "81"),
    ("13", "13.1"),
    ("13", "16"),
    ("13.1", "16"),
  ])
  assert_eq(
    report.findings[0].feature,
    "css.properties.overflow.multiple_keywords",
  )
  assert_eq(report.findings[1].feature, "css.properties.overflow.clip")
  let decoded : @mooncssgate.Report = @json.from_json(
    @json.parse(@json.to_json(report).stringify()),
  )
  assert_eq(decoded, report)
  assert_eq(@mooncssgate.check(css, targets), report)
}

///|
test "overflow checks only complete forms and never double counts clip" {
  let browser = @mooncssgate.Target::parse("safari:15.6")
  let css = ".p{overflow:clip clip;overflow-x:clip;overflow-y:clip;overflow:auto clip;overflow:hidden scroll}"
  let report = @mooncssgate.check(css, [browser])
  assert_eq(report.covered_declarations, 5)
  assert_eq(report.findings.map(f => f.feature), [
    "css.properties.overflow.clip", "css.properties.overflow-x.clip", "css.properties.overflow-y.clip",
    "css.properties.overflow.clip",
  ])
  let ignored = ".p{overflow:visible;overflow:var(--x) clip;overflow:clip bad;overflow-x:clip auto;overflow:clip auto hidden;overflow:clip!later;overflow-y:clipper}"
  assert_eq(@mooncssgate.check(ignored, [browser]).covered_declarations, 0)
}

///|
test "a repeated overflow pair consumes one baseline declaration for both risks" {
  let css = ".panel{overflow:clip visible}"
  let report = @mooncssgate.check(
    css + css,
    [@mooncssgate.Target::parse("chrome:67")],
    baseline=css,
  )
  assert_eq(report.findings.map(f => f.new_in_candidate), [
    false, false, true, true,
  ])
  assert_false(report.passes())
}
