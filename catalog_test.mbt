///|
let grid_id = "css.properties.grid-template-columns.subgrid"

///|
test "lookups separate unsupported values, unknown IDs and exact version boundaries" {
  let c = @mooncssgate.Catalog::bundled()
  let t = @mooncssgate.Target::parse("safari:17.10")
  assert_true(
    c.support("css.properties.text-wrap.balance", t) is Supported("17.5"),
  )
  assert_true(
    c.support("css.properties.container-type.scroll-state", t) is Unavailable,
  )
  assert_true(c.support("css.properties.unknown", t) is Unknown)
  let old = @mooncssgate.Target::parse("safari:15.99999")
  assert_true(c.support(grid_id, old) is Requires("16"))
  let exact = @mooncssgate.Target::parse("safari:16.0.0.0")
  assert_true(c.support(grid_id, exact) is Supported("16"))
  let restored = @mooncssgate.Catalog::parse(c.to_text())
  assert_eq(restored.features(), c.features())
  assert_eq(restored.to_text(), c.to_text())
}

///|
test "custom thresholds govern both sides without changing the bundled rules" {
  let policy = "# test policy\r\ndataset patch-v2\r\n" +
    grid_id +
    "\t117 71 16.0.0.1\ncss.properties.aspect-ratio unavailable 89 15\n"
  let c = @mooncssgate.Catalog::parse(policy)
  let text = c.to_text()
  assert_eq(
    text,
    "dataset patch-v2\ncss.properties.aspect-ratio unavailable 89 15\n" +
    grid_id +
    " 117 71 16.0.0.1\n",
  )
  let restored = @mooncssgate.Catalog::parse(text)
  let targets = [
    @mooncssgate.Target::parse("safari:16"),
    @mooncssgate.Target::parse("safari:16.0.0.1"),
    @mooncssgate.Target::parse("chrome:117"),
  ]
  let css = ".x{grid-template-columns:subgrid;aspect-ratio:2}"
  let before = @mooncssgate.check(css, targets)
  let r = c.check(css, targets)
  assert_eq(r.dataset, "patch-v2")
  assert_eq(r.findings.map(f => f.supported_since), ["16.0.0.1", "unavailable"])
  assert_eq(restored.check(css, targets), r)
  assert_true(c.check(css, targets, baseline=css).passes())
  assert_eq(@mooncssgate.check(css, targets), before)
  assert_true(before.passes())
  let json : @mooncssgate.Report = @json.from_json(
    @json.parse(@json.to_json(r).stringify()),
  )
  assert_eq(json, r)
}

///|
fn invalid_line(s : String) -> Int32 {
  try {
    ignore(@mooncssgate.Catalog::parse(s))
    0
  } catch {
    @mooncssgate.InvalidCatalog(line, _) => line
  }
}

///|
test "bad catalog rows fail atomically with physical locations" {
  let header = "dataset example\n"
  let row = grid_id + " 117 71 16"
  for
    bad in [
      "css.properties.unknown 1 2 3",
      grid_id + " 1 2",
      row + " extra",
      grid_id + " 1 2 null",
      grid_id + " 1 2 3.4.5.6.7",
      grid_id + " 1 0 3",
      grid_id + " 100000 1 3",
      grid_id + " 1 2 3..1",
      "dataset other",
    ] {
    assert_eq(invalid_line(header + "\n# comment\n" + bad), 4)
  }
  assert_eq(invalid_line(header + row + "\n" + row), 3)
  assert_eq(invalid_line("dataset mdn/browser-compat-data@v7.3.0\n" + row), 2)
  for bad in ["", header, row, "dataset invalid name\n" + row] {
    assert_eq(invalid_line(bad), 1)
  }
  let bounded = header + row
  let padded = bounded + " ".repeat(65536 - bounded.length())
  assert_eq(invalid_line(padded + " "), 1)
  assert_eq(invalid_line(padded), 0)
}

///|
test "every bundled threshold row is reachable from CSS and the returned list is isolated" {
  let catalog = @mooncssgate.Catalog::bundled()
  let ids = catalog.features()
  let targets = [@mooncssgate.Target::parse("chrome:1")]
  assert_eq(ids.length(), 89)
  for feature in ids {
    if feature.has_prefix("css.selectors.nesting") {
      let css = if feature == "css.selectors.nesting" {
        ".x{a{}}"
      } else {
        ".x{&:hover{}}"
      }
      assert_eq(catalog.check(css, targets).findings.map(f => f.feature), [
        feature,
      ])
      continue
    }
    if feature.split(".").collect() is ["css", "selectors", pseudo, ..] {
      let arg = match pseudo {
        "has" | "where" | "is" => "(.x)"
        "not" => "(.x,.y)"
        "nth-child" | "nth-last-child" => "(2n of .x)"
        _ => ""
      }
      let r = catalog.check(":" + pseudo.to_owned() + arg + "{}", targets)
      assert_eq(r.findings.map(f => f.feature), [feature])
      continue
    }
    let decl = match feature.split(".").collect() {
      [_, "types", "length", unit] =>
        "width:10" +
        (match unit {
          "viewport_percentage_units_dynamic" => "dvh"
          "viewport_percentage_units_large" => "lvb"
          "viewport_percentage_units_small" => "svmin"
          "container_query_length_units" => "cqi"
          _ => unit.to_owned()
        })
      [_, _, "display", "multi-keyword_values"] => "display:inline grid"
      [_, _, prop, "grid_context"] => "display:grid;" + prop.to_owned() + ":1px"
      [_, _, prop, "flex_context"] => "display:flex;" + prop.to_owned() + ":1px"
      [_, "types", "color", name, "relative_syntax"] =>
        "color:" + name.to_owned() + "(from red 0 0 0)"
      [_, "types", "color", "color-mix"] =>
        "color:color-mix(in srgb, red, blue)"
      [_, "types", "color", "light-dark"] => "color:light-dark(red, blue)"
      [_, "types", "color", "color"] => "color:color(srgb 1 0 0)"
      [_, "types", "color", name] => "color:" + name.to_owned() + "(0 0 0)"
      [_, _, "aspect-ratio"] => "aspect-ratio:1"
      [_, "properties", prop] => prop.to_owned() + ":1px"
      [_, _, "overflow", "multiple_keywords"] => "overflow:auto hidden"
      [_, _, property, value] => property.to_owned() + ":" + value.to_owned()
      _ => fail("Unexpected rule ID")
    }
    let r = catalog.check(".x{" + decl + "}", targets)
    assert_eq(r.findings.filter(f => f.feature == feature).length(), 1)
  }
  ids.clear()
  assert_eq(catalog.features().length(), 89)
}

///|
test "a catalog may start with a byte order mark" {
  let text = "dataset patch-v3\r\n" + grid_id + " 200 200 200\r\n"
  assert_eq(
    @mooncssgate.Catalog::parse("\u{FEFF}" + text).to_text(),
    @mooncssgate.Catalog::parse(text).to_text(),
  )
}
