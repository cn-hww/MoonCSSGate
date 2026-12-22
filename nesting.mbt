///|
/// Preserve each ancestor as its own scope. Avoid expanding selector lists:
/// cartesian expansion would also lose the specificity of nesting.
fn Scanner::scoped_selector(
  self : Scanner,
  path : Array[String],
) -> String raise GateError {
  // A long parent repeated for many children can dwarf the input.
  self.scope_units += 5 * (path.length() - 1)
  for segment in path {
    self.scope_units += segment.length()
  }
  if self.scope_units > 8_000_000 {
    self.reject("Combined selector paths exceed 8,000,000 UTF-16 units")
  }
  if path.length() == 1 {
    return path[0]
  }
  path.join(" { ") + " }".repeat(path.length() - 1)
}

///|
/// Most declaration heads end at a colon. A type selector with a pseudo
/// class can look the same until the opening brace, e.g. a:hover { ... }.
/// Look ahead on a separate cursor and leave diagnostics to the real reader.
fn Scanner::nested_ahead(self : Scanner) -> Bool raise GateError {
  if !self.starts_name() {
    return self.at()
      is Some('&' | '.' | '#' | '[' | ':' | '>' | '+' | '~' | '*' | '|')
  }
  let probe = self.cursor()
  let name = probe.name()
  probe.skip_space()
  if probe.at() != Some(':') {
    return probe.at() is Some(c) && c != ';' && c != '}'
  }
  if name.has_prefix("--") {
    return false
  }
  ignore(probe.take())
  while probe.comment_here() {
    probe.comment()
  }
  if !probe.starts_name() && probe.at() != Some(':') {
    return false
  }
  try {
    ignore(probe.component(['{', ';', '}'], selector_context=true))
    probe.at() == Some('{')
  } catch {
    _ => false
  }
}

///|
fn record_nesting(
  scoped : String,
  header : String,
  type_start : Bool,
  line : Int32,
  column : Int32,
  result : Array[CheckSite],
  guards : Array[String],
) -> Unit {
  let feature = if type_start {
    "css.selectors.nesting"
  } else {
    "css.selectors.nesting.basic"
  }
  result.push({
    selector: scoped,
    property: "@nesting",
    value: header,
    kind: Rule(feature),
    guards,
    line,
    column,
  })
}

///|
fn Scanner::style_rule(
  self : Scanner,
  path : Array[String],
  nested : Bool,
  result : Array[CheckSite],
) -> Unit raise GateError {
  if path.length() > 32 {
    self.reject("CSS nesting path exceeds 32 ancestors")
  }
  let cursor = self.cursor()
  let type_start = self.starts_name()
  let selector = self.component(['{', ';', '}'], selector_context=true)
  if selector.is_empty() || self.at() != Some('{') {
    self.reject("Expected a selector followed by an opening brace")
  }
  ignore(self.take())
  path.push(selector)
  let scoped = self.scoped_selector(path)
  let guards = guard_path(path)
  if nested {
    record_nesting(
      scoped,
      selector,
      type_start,
      cursor.line,
      cursor.column,
      result,
      guards,
    )
  }
  cursor.selector_features(scoped, result, guards)
  self.declaration_block(path, scoped, result)
  ignore(path.pop())
}
