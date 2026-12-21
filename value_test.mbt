///|
test "nested calls split only on their own commas and keep empty fallbacks" {
  let source = "clamp(1rem, calc(100% - var(--gap,)), 6e1px)\r\n!/**/IMPORTANT"
  let v = @mooncssgate.parse_value(source)
  assert_eq(v.source, source)
  assert_true(v.important)
  assert_true(
    v.parts
    is [
      Call(
        "clamp",
        [
          [Dimension("1", "rem")],
          [
            Call(
              "calc",
              [
                [
                  Percentage("100"),
                  Delim('-'),
                  Call("var", [[Ident("--gap")], []]),
                ],
              ],
            ),
          ],
          [Dimension("6e1", "px")],
        ],
      ),
    ],
  )
  assert_eq(@mooncssgate.parse_value(v.source), v)
}

///|
test "numeric tokens preserve signs, decimal digits, exponent boundaries and units" {
  let v = @mooncssgate.parse_value(
    "-.025e-2em 2em +0.5% 99999999999999999991 4\\70 x 3. #ff0",
  )
  assert_true(
    v.parts
    is [
      Dimension("-.025e-2", "em"),
      Dimension("2", "em"),
      Percentage("+0.5"),
      Number("99999999999999999991"),
      Dimension("4", "px"),
      Number("3"),
      Delim('.'),
      HashName("ff0"),
    ],
  )
  let raw = @mooncssgate.parse_value(
    "image-set(url(a,b@2x.png) 2x, 'a,b' 1x) var(--x,!important)",
  )
  assert_false(raw.important)
  assert_true(
    raw.parts
    is [
      Call(
        "image-set",
        [
          [Url("url(a,b@2x.png)"), Dimension("2", "x")],
          [Quoted("'a,b'"), Dimension("1", "x")],
        ],
      ),
      Call("var", [[Ident("--x")], [Delim('!'), Ident("important")]]),
    ],
  )
}

///|
test "keyword rules consume actual tokens instead of text fragments" {
  let t = @mooncssgate.Target::parse("safari:15")
  let css = ".x{grid-template-rows:sub\\67 rid [a] repeat(2, [b] [c])!\\69mportant;text-wrap:b\\61 lance;overflow:cl\\69 p}"
  let r = @mooncssgate.check(css, [t])
  assert_eq(r.covered_declarations, 3)
  assert_eq(r.findings[1].value, "b\\61 lance")
  assert_false(
    @mooncssgate.check(
      ".x{text-wrap:b\\61 lance}",
      [t],
      baseline=".x{text-wrap:b\\61/**/lance}",
    ).passes(),
  )
  for
    value in [
      "sub/**/grid", "subgrid!later", "subgrid 10px", "subgrid repeat(0, [a])", "subgrid repeat(2px,[a])",
      "var(--x,subgrid)", "'subgrid'", "subgrid\u00a0",
    ] {
    assert_eq(
      @mooncssgate.check(".x{grid-template-rows:" + value + "}", [t]).covered_declarations,
      0,
    )
  }
}

///|
test "a standalone value rejects structural errors without partial results" {
  for
    bad in [
      "foo;bar",
      "url(abc",
      "f([x))",
      "unclosed(",
      "'oops",
      "}",
      "a/*",
      "f(".repeat(65) + ")".repeat(65),
    ] {
    let rejected = try {
      ignore(@mooncssgate.parse_value(bad))
      false
    } catch {
      @mooncssgate.InvalidCss("value", _, _, _) => true
      _ => false
    }
    assert_true(rejected)
  }
  assert_true(
    @mooncssgate.parse_value("f(".repeat(64) + ")".repeat(64)).parts
    is [Call(_, _)],
  )
  assert_true(@mooncssgate.parse_value("42%").parts is [Percentage("42")])
}
