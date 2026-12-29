///|
test "changing the layout creates only the new gap witness" {
  let t = @mooncssgate.Target::parse("safari:13")
  let css = ".x{gap:2cqi;display:flex}"
  let r = @mooncssgate.check(css, [t], baseline=".x{display:grid;gap:2cqi}")
  assert_eq(r.findings.map(f => (f.feature, f.new_in_candidate)), [
    ("css.properties.gap.flex_context", true),
    ("css.types.length.container_query_length_units", false),
  ])
  assert_true(@mooncssgate.check(css, [t], baseline=css).passes())
}

///|
test "display priority and rule boundaries constrain gap detection" {
  let css = ".x{row-gap:2px;display:grid!important;display:flex}.x{gap:1rem}.x{display:flex;column-gap:1rem;display:var(--mode)}.y{display:flex inline;gap:1px}"
  let r = @mooncssgate.check(css, [@mooncssgate.Target::parse("chrome:83")])
  assert_eq(r.findings.map(f => f.feature), [
    "css.properties.display.multi-keyword_values", "css.properties.gap.flex_context",
  ])
  assert_eq(r.covered_declarations, 6)
}

///|
test "nested length tokens group axes without reading string or URL content" {
  let css = ".x{inline-size:clamp(1dvh,calc(2DVW + 1\\63 qi),var(--v,2svmin));--fake:'1dvh';background:url(2cqi);width:1dvhx}"
  let r = @mooncssgate.check(css, [@mooncssgate.Target::parse("safari:15")])
  assert_eq(r.covered_declarations, 1)
  assert_eq(r.findings.map(f => f.supported_since), ["15.4", "16", "15.4"])
  assert_true(
    @mooncssgate.check(css, [@mooncssgate.Target::parse("safari:16")]).passes(),
  )
}

///|
test "the container shorthand is checked like container-type" {
  let t = @mooncssgate.Target::parse("chrome:104")
  let ids = value => {
    @mooncssgate.check(".a{container:" + value + "}", [t]).findings.map(f => {
      f.feature
    })
  }
  let base = "css.properties.container-type."
  assert_eq(ids("card/inline-size"), [base + "inline-size"])
  assert_eq(ids("a b / SIZE !important"), [base + "size"])
  assert_eq(ids("card / scroll-state size"), [
    base + "size",
    base + "scroll-state",
  ])
  for value in ["none", "inline-size", "card / normal", "card / var(--type)"] {
    assert_eq(ids(value), [])
  }
  let r = @mooncssgate.check(".a{container:card/size}", [
    @mooncssgate.Target::parse("chrome:105"),
  ])
  assert_true(r.passes())
  assert_eq((r.declarations, r.covered_declarations), (1, 1))
}
