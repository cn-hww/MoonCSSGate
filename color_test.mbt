///|
test "nested color calls are deduplicated in source order across a gradient" {
  let css = ".x{background:linear-gradient(COLOR-MIX(in srgb, oklch(60% .2 20), red),var(--x,oklch(30% .1 90)))}"
  let t = @mooncssgate.Target::parse("safari:15")
  let r = @mooncssgate.check(css, [t])
  assert_eq(r.covered_declarations, 1)
  assert_eq(r.findings.map(f => (f.feature, f.supported_since)), [
    ("css.types.color.color-mix", "16.2"),
    ("css.types.color.oklch", "15.4"),
  ])
  assert_true(@mooncssgate.check(css, [t], baseline=css).passes())
  assert_true(
    @mooncssgate.check(css, [@mooncssgate.Target::parse("safari:16.2")]).passes(),
  )
}

///|
test "relative syntax, escaped function names and opaque payloads" {
  let t = @mooncssgate.Target::parse("chrome:121")
  let css = ".a{color:o\\6b lch(FROM var(--base) l c h);--a:light-dark(white,black);color:rgb(0 0 0)}"
  let r = @mooncssgate.check(css, [t])
  assert_eq(r.findings.map(f => f.supported_since), ["122", "123"])
  assert_eq(r.findings[0].feature, "css.types.color.oklch.relative_syntax")
  let noise = ".a{content:'lab(1 2 3)';--x:myoklab(1 2 3);--y:color-mix(red,blue);--z:light-dark(,);background:url('light-dark(white,black)');color:oklch()}"
  assert_eq(@mooncssgate.check(noise, [t]).covered_declarations, 0)
}

///|
test "relative rgba and hsla use the rgb and hsl thresholds" {
  let t = @mooncssgate.Target::parse("chrome:121")
  let css = ".a{color:rgba(from red r g b/50%);fill:HSLA(from var(--c) h s l);stroke:rgba(0,0,0,.5);--a:hsla(1 2% 3%/.4)}"
  let r = @mooncssgate.check(css, [t])
  assert_eq(r.findings.map(f => (f.property, f.feature, f.supported_since)), [
    ("color", "css.types.color.rgb.relative_syntax", "122"),
    ("fill", "css.types.color.hsl.relative_syntax", "125"),
  ])
  assert_eq(r.covered_declarations, 2)
}
