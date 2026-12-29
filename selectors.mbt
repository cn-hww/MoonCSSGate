///|
/// A second cursor shares the normalized source, not the rewritten selector.
/// This keeps locations exact even when a removed comment spans several lines.
fn Scanner::cursor(self : Scanner) -> Scanner {
  {
    input: self.input,
    label: self.label,
    index: self.index,
    line: self.line,
    column: self.column,
    scope_units: self.scope_units,
    imports: self.imports,
  }
}

///|
priv struct Pseudo {
  name : String
  line : Int32
  column : Int32
  mut feature : String?
}

///|
fn pseudo_feature(
  name : String,
  call : Bool,
  list : Bool,
  filtered : Bool,
) -> String? {
  let suffix = match name {
    "has" | "is" | "where" if call => name
    "not" if call && list => "not.selector_list"
    "nth-child" | "nth-last-child" if call && filtered => name + ".of_syntax"
    "focus-within" | "focus-visible" | "user-valid" | "user-invalid" if !call =>
      name
    _ => return None
  }
  Some("css.selectors." + suffix)
}

///|
/// The component scanner has already checked bracket pairing and depth.
/// Track commas and 'of' only at the current functional pseudo's own depth.
fn Scanner::pseudo_list(
  self : Scanner,
  hits : Array[Pseudo],
) -> (Bool, Bool) raise GateError {
  let mut list = false
  let mut filtered = false
  let mut attribute = 0
  while self.at() is Some(_) {
    // A comment can separate two tokens without producing whitespace.
    // Track the boundary here, before consuming the next identifier.
    let start = self.index
    self.skip_space()
    let separated = self.index != start
    guard self.at() is Some(c) else { break }
    if c == '"' || c == '\'' {
      self.quoted(c, StringBuilder())
      continue
    }
    if c == '[' {
      attribute += 1
    }
    if c == ']' {
      attribute -= 1
    }
    if attribute > 0 {
      if c == '\\' {
        ignore(self.escape())
      } else {
        ignore(self.take())
      }
      continue
    }
    if c == '{' {
      break
    }
    if c == ')' {
      ignore(self.take())
      break
    }
    if c == '(' {
      ignore(self.take())
      ignore(self.pseudo_list(hits))
      continue
    }
    if c == ':' {
      let line = self.line
      let column = self.column
      ignore(self.take())
      while self.comment_here() {
        self.comment()
      }
      if self.at() == Some(':') {
        ignore(self.take())
        continue
      }
      guard self.starts_name() else { continue }
      let name = self.name(fold=true)
      let hit : Pseudo = { name, line, column, feature: None, }
      hits.push(hit)
      if self.at() == Some('(') {
        ignore(self.take())
        let (comma, of_token) = self.pseudo_list(hits)
        hit.feature = pseudo_feature(name, true, comma, of_token)
      } else {
        hit.feature = pseudo_feature(name, false, false, false)
      }
      continue
    }
    if c == ',' {
      list = true
    }
    if self.starts_name() {
      let name = self.name(fold=true)
      if name == "of" && separated && self.at() != Some('(') {
        filtered = true
      }
    } else {
      ignore(self.take())
    }
  }
  (list, filtered)
}

///|
fn Scanner::selector_features(
  self : Scanner,
  scoped : String,
  result : Array[CheckSite],
  guards : Array[String],
) -> Unit raise GateError {
  let hits = []
  ignore(self.pseudo_list(hits))
  let seen = []
  for hit in hits {
    guard hit.feature is Some(id) && !seen.contains(id) else { continue }
    seen.push(id)
    result.push({
      selector: scoped,
      property: "@selector",
      value: ":" + hit.name,
      kind: Rule(id),
      guards,
      line: hit.line,
      column: hit.column,
    })
  }
}
