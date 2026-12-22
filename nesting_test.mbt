///|
test "type-first nesting has a different support boundary from an explicit parent" {
  let css = ".story, .post {\n  & > a:hover {color:red}\n  a:hover {color:blue}\n}"
  let targets = [
    "chrome:112", "chrome:120", "safari:16.5", "safari:17.2", "firefox:117",
  ].map(s => @mooncssgate.Target::parse(s[:]))
  let r = @mooncssgate.check(css, targets)
  assert_eq((r.declarations, r.covered_declarations), (2, 0))
  assert_eq(r.findings.map(f => (f.line, f.column, f.supported_since)), [
    (3, 3, "120"),
    (3, 3, "17.2"),
  ])
  assert_eq(r.findings[0].selector, ".story, .post { a:hover }")
  let old = @mooncssgate.check(css, [@mooncssgate.Target::parse("chrome:111")])
  assert_eq(old.findings.map(f => f.feature), [
    "css.selectors.nesting.basic", "css.selectors.nesting",
  ])
}

///|
test "nested groups isolate layout, declaration and pseudo-class findings" {
  let css = ".panel{display:flex; @media screen{ .child:has(> img){display:grid;gap:1rem;grid-template-rows:subgrid} } gap:1rem}"
  let t = @mooncssgate.Target::parse("safari:13")
  let r = @mooncssgate.check(css, [t])
  assert_eq((r.declarations, r.covered_declarations), (5, 5))
  assert_eq(r.findings.map(f => f.property), [
    "@nesting", "@nesting", "@selector", "grid-template-rows", "gap",
  ])
  assert_eq(
    r.findings[3].selector,
    ".panel { @media screen { .child:has(> img) } }",
  )
  assert_eq(r.findings[4].selector, ".panel")
  assert_true(@mooncssgate.check(css, [t], baseline=css).passes())
  let moved = @mooncssgate.check(
    css,
    [t],
    baseline=css.replace_all(old=".panel", new=".other"),
  )
  assert_true(moved.findings.iter().all(f => f.new_in_candidate))
  let decoded : @mooncssgate.Report = @json.from_json(
    @json.parse(@json.to_json(moved).stringify()),
  )
  assert_eq(decoded, moved)
}

///|
test "declaration lookahead leaves strings, escaped braces, raw URLs and custom values intact" {
  let css = ".x{--clock:12:30;--name:a\\{b;content:'a:hover{}';background:url(img@2x.png);:focus{color:blue} > .item{color:red} @supports (display:grid){display:grid}}"
  let r = @mooncssgate.check(css, [@mooncssgate.Target::parse("safari:16")])
  assert_eq(r.declarations, 7)
  assert_eq(r.findings.map(f => f.value), [
    ":focus", "> .item", "@supports (display:grid)",
  ])
}

///|
test "malformed and excessive nested structures reject the whole input" {
  let t = @mooncssgate.Target::parse("chrome:120")
  let prefix = "@media all{".repeat(16) + ".x{".repeat(16)
  let valid = prefix + "&:hover{color:red}" + "}".repeat(32)
  for
    bad in [
      ".x{&:hover;}",
      ".x{.child{color:red}",
      ".x{--token:{color:red}}",
      ".x{@import 'a';}",
      ".x{@layer a,b;}",
      ".x{color:;}",
      "@media all{" + valid + "}",
    ] {
    let failed = try {
      ignore(@mooncssgate.check(valid, [t], baseline=bad))
      false
    } catch {
      @mooncssgate.InvalidCss("baseline", _, _, _) => true
      _ => false
    }
    assert_true(failed)
  }
  assert_true(@mooncssgate.check(valid, [t]).passes())
}

///|
test "a shared parent cannot produce unbounded expanded paths" {
  let css = "." + "x".repeat(10000) + "{" + "&{}".repeat(801) + "}"
  let rejected = try {
    ignore(@mooncssgate.check(css, [@mooncssgate.Target::parse("chrome:120")]))
    false
  } catch {
    @mooncssgate.InvalidCss(_, _, _, msg) => msg.contains("8,000,000")
    _ => false
  }
  assert_true(rejected)
}
