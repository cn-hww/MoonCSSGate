///|
#derive(Debug)
pub suberror GateError {
  InvalidTarget(String)
  InvalidCss(String, Int32, Int32, String)
}

///|
priv enum SiteKind {
  Property(Array[ValuePart], LayoutContext, Bool)
  Rule(String)
}

///|
priv struct CheckSite {
  guards : Array[String]
  selector : String
  property : String
  value : String
  kind : SiteKind
  line : Int32
  column : Int32
}

///|
priv struct Scanner {
  input : Array[Char]
  label : String
  mut index : Int32
  mut line : Int32
  mut column : Int32
  mut scope_units : Int32
  mut imports : Int32
}

///|
fn Scanner::at(self : Scanner) -> Char? {
  self.input.get(self.index)
}

///|
fn Scanner::reject(self : Scanner, reason : String) -> Unit raise GateError {
  raise InvalidCss(self.label, self.line, self.column, reason)
}

///|
fn Scanner::take(self : Scanner) -> Char raise GateError {
  guard self.at() is Some(c) else {
    raise InvalidCss(
      self.label,
      self.line,
      self.column,
      "Unexpected end of input",
    )
  }
  self.index += 1
  if c == '\n' {
    self.line += 1
    self.column = 1
  } else {
    self.column += 1
  }
  c
}

///|
fn is_space(c : Char) -> Bool {
  c == ' ' || c == '\t' || c == '\n' || c == '\r' || c == '\u000C'
}

///|
fn Scanner::comment_here(self : Scanner) -> Bool {
  self.at() == Some('/') && self.input.get(self.index + 1) == Some('*')
}

///|
fn Scanner::comment(self : Scanner) -> Unit raise GateError {
  ignore(self.take())
  ignore(self.take())
  while self.at() is Some(_) {
    if self.take() == '*' && self.at() == Some('/') {
      ignore(self.take())
      return
    }
  }
  self.reject("Unterminated comment")
}

///|
fn Scanner::skip_space(self : Scanner) -> Unit raise GateError {
  while self.at() is Some(c) {
    if is_space(c) {
      ignore(self.take())
    } else if self.comment_here() {
      self.comment()
    } else {
      break
    }
  }
}

///|
fn Scanner::quoted(
  self : Scanner,
  quote : Char,
  out : StringBuilder,
) -> Unit raise GateError {
  out.write_char(self.take())
  while self.at() is Some(_) {
    let c = self.take()
    out.write_char(c)
    if c == quote {
      return
    }
    if c == '\n' || c == '\r' || c == '\u000C' {
      self.reject("Unescaped newline in string")
    }
    if c == '\\' {
      out.write_char(self.take())
    }
  }
  self.reject("Unterminated string")
}

///|
/// A comment supplies no descendant combinator. Preserve a token boundary
/// when removing it could join names, numbers or function tokens.
fn Scanner::selector_comment(
  self : Scanner,
  out : StringBuilder,
  after_space : Bool,
) -> Unit raise GateError {
  if out.is_empty() || after_space {
    self.skip_space()
    return
  }
  while self.comment_here() {
    self.comment()
  }
  guard self.at() is Some(next) else { return }
  if is_space(next) {
    return
  }
  match next {
    '{' | '[' | ']' | ')' | ':' | ',' | '#' => ()
    '.' if !(self.input.get(self.index + 1) is Some(digit) &&
      digit >= '0' &&
      digit <= '9') => ()
    _ => out.write_string("/**/")
  }
}

///|
fn name_char(c : Char) -> Bool {
  ident_char(c) || c.to_int() >= 0x80
}

///|
/// Quoted URLs use the regular function scanner. In a raw URL, comment
/// markers, brackets, semicolons and at signs are part of the payload.
fn Scanner::raw_url(
  self : Scanner,
  out : StringBuilder,
) -> Bool raise GateError {
  let mut start = self.index + 1
  while self.input.get(start) is Some(c) && is_space(c) {
    start += 1
  }
  if self.input.get(start) is Some('"' | '\'') {
    return false
  }
  while self.index < start {
    out.write_char(self.take())
  }
  while self.at() is Some(c) {
    if c == ')' {
      out.write_char(self.take())
      return true
    }
    if is_space(c) {
      while self.at() is Some(space) && is_space(space) {
        out.write_char(self.take())
      }
      if self.at() != Some(')') {
        self.reject("Quote URLs containing whitespace or close url()")
      }
      continue
    }
    if c == '"' ||
      c == '\'' ||
      c == '(' ||
      c == '\\' ||
      c.to_int() < 0x20 ||
      c.to_int() == 0x7f {
      self.reject("Invalid or unsupported character in an unquoted URL")
    }
    out.write_char(self.take())
  }
  self.reject("Unclosed url()")
  false
}

///|
/// Read one selector or group prelude without treating quoted or
/// parenthesized separators as structural CSS delimiters.
fn Scanner::component(
  self : Scanner,
  stops : Array[Char],
  selector_context~ : Bool = false,
) -> String raise GateError {
  let out = StringBuilder()
  let closers : Array[Char] = []
  let mut after_space = false
  while self.at() is Some(c) {
    if closers.is_empty() && stops.contains(c) {
      break
    }
    if self.comment_here() {
      if selector_context {
        self.selector_comment(out, after_space)
      } else {
        self.comment()
        out.write_char(' ')
      }
      continue
    }
    after_space = is_space(c)
    match c {
      '\'' | '"' => {
        self.quoted(c, out)
        continue
      }
      '(' => closers.push(')')
      '[' => closers.push(']')
      ')' | ']' =>
        if closers.pop() != Some(c) {
          self.reject("Unbalanced parentheses or brackets")
        }
      '{' | '}' => self.reject("Unexpected brace inside a CSS component")
      '@' => self.reject("Unexpected at-rule inside a CSS component")
      '\\' => {
        let start = self.index
        ignore(self.escape())
        out.write_string(String::from_array(self.input[start:self.index]))
        continue
      }
      _ => ()
    }
    if closers.length() > 64 {
      self.reject("CSS nesting limit exceeded (64)")
    }
    out.write_char(self.take())
  }
  if !closers.is_empty() {
    self.reject("Unclosed parentheses or brackets")
  }
  trim_component(out.to_string())
}

///|
fn Scanner::declaration_block(
  self : Scanner,
  path : Array[String],
  selector : String,
  result : Array[CheckSite],
) -> Unit raise GateError {
  let layout : LayoutContext = {
    block: self.index,
    mode: None,
    important: false,
  }
  let guards = guard_path(path)
  self.skip_space()
  while self.at() != Some('}') {
    if self.at() == Some(';') {
      ignore(self.take())
      self.skip_space()
      continue
    }
    let line = self.line
    let column = self.column
    if self.at() == Some('@') {
      guard self.group_header() is Some(header) else {
        raise InvalidCss(
          self.label,
          line,
          column,
          "Expected a nested group block",
        )
      }
      if path.length() > 32 {
        self.reject("CSS nesting path exceeds 32 ancestors")
      }
      path.push(header)
      let scoped = self.scoped_selector(path)
      record_nesting(
        scoped,
        header,
        false,
        line,
        column,
        result,
        guard_path(path),
      )
      self.declaration_block(path, scoped, result)
      ignore(path.pop())
      self.skip_space()
      continue
    }
    if self.at() == Some('*') &&
      self.input.get(self.index + 1) is Some(next) &&
      name_start(next) {
      // *zoom: 1 targets Internet Explorer 7. No selector starts this way, and
      // browsers drop the declaration, so read it into a discarded list.
      ignore(self.take())
      self.declaration(
        selector,
        guards,
        { block: layout.block, mode: None, important: false, },
        [],
      )
      self.skip_space()
      continue
    }
    if self.nested_ahead() {
      self.style_rule(path, true, result)
      self.skip_space()
      continue
    }
    self.declaration(selector, guards, layout, result)
    self.skip_space()
  }
  ignore(self.take())
}

///|
fn Scanner::declaration(
  self : Scanner,
  selector : String,
  guards : Array[String],
  layout : LayoutContext,
  result : Array[CheckSite],
) -> Unit raise GateError {
  let line = self.line
  let column = self.column
  let property = self.property()
  let custom = property.has_prefix("--")
  let out = StringBuilder()
  let colons = custom ||
    (property is ("filter" | "-ms-filter") && self.legacy_filter())
  let parts = self.parts(out, 0, None, colons)
  let important = take_priority(parts)
  if property == "display" && (important || !layout.important) {
    layout.mode = display_mode(keyword_words(parts))
    layout.important = important
  }
  let value = trim_component(out.to_string())
  guard !value.is_empty() || custom else {
    raise InvalidCss(self.label, line, column, "Expected a declaration value")
  }
  result.push({
    selector,
    property,
    value,
    kind: Property(parts, layout, important),
    guards,
    line,
    column,
  })
  if self.at() == Some(';') {
    ignore(self.take())
  }
}

///|
/// Old Internet Explorer filters such as progid:DXImageTransform.Microsoft
/// hold a top-level colon, which otherwise signals a missing semicolon.
fn Scanner::legacy_filter(self : Scanner) -> Bool raise GateError {
  let probe = self.cursor()
  probe.skip_space()
  probe.starts_name() &&
  probe.name(fold=true) == "progid" &&
  probe.at() == Some(':')
}

///|
fn ident_start(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn ident_char(c : Char) -> Bool {
  ident_start(c) || c == '-' || decimal(c)
}

///|
fn layer_name(name : StringView) -> Bool {
  name
  .split(".")
  .all(part => {
    match part.to_owned().to_lower() {
      "initial" | "inherit" | "unset" | "revert" | "revert-layer" =>
        return false
      _ => ()
    }
    let start = if part.has_prefix("-") { 1 } else { 0 }
    part.length() > start &&
    (
      ident_start(part[start].to_char().unwrap_or('\u0000')) ||
      (start == 1 && part[start] == '-')
    ) &&
    part.iter().all(ident_char)
  })
}

///|
fn Scanner::group_header(self : Scanner) -> String? raise GateError {
  let line = self.line
  let column = self.column
  ignore(self.take())
  let name = self.name(fold=true)
  guard name == "media" ||
    name == "layer" ||
    name == "supports" ||
    name == "container" ||
    name == "starting-style" else {
    raise InvalidCss(
      self.label,
      line,
      column,
      if name.is_empty() {
        "Expected an at-rule name after @"
      } else {
        "@" + name + " is not supported here"
      },
    )
  }
  // Reject a non-ASCII identifier tail or a missing token boundary.
  if self.at() is Some(c) &&
    !is_space(c) &&
    !self.comment_here() &&
    c != '{' &&
    c != ';' &&
    !(name != "layer" && c == '(') {
    self.reject("Expected a separator after @" + name)
  }
  let prelude = self.component(
    ['{', ';', '}'],
    selector_context=name != "layer",
  )
  if (name == "supports" || name == "container") && prelude.is_empty() {
    raise InvalidCss(
      self.label,
      line,
      column,
      "Expected a condition after @" + name,
    )
  }
  if name == "starting-style" && !prelude.is_empty() {
    raise InvalidCss(
      self.label,
      line,
      column,
      "Expected an opening brace after @starting-style",
    )
  }
  if name == "layer" {
    if self.at() == Some(';') {
      guard prelude.split(",").all(part => layer_name(part.trim())) else {
        raise InvalidCss(
          self.label,
          line,
          column,
          "Expected a comma-separated list of named layers",
        )
      }
      ignore(self.take())
      return None
    }
    guard layer_name(prelude[:]) else {
      raise InvalidCss(
        self.label,
        line,
        column,
        "Expected one named layer; anonymous layers are outside the scan scope",
      )
    }
  }
  guard self.at() == Some('{') else {
    raise InvalidCss(
      self.label,
      line,
      column,
      "Expected an opening brace after @" + name,
    )
  }
  ignore(self.take())
  Some(if prelude.is_empty() { "@" + name } else { "@" + name + " " + prelude })
}

///|
fn Scanner::rules(
  self : Scanner,
  groups : Array[String],
  result : Array[CheckSite],
) -> Unit raise GateError {
  self.skip_space()
  while self.at() is Some(c) {
    if c == '}' {
      if groups.is_empty() {
        self.reject("Unexpected closing brace")
      }
      ignore(self.take())
      return
    }
    if c == '@' {
      let probe = self.cursor()
      ignore(probe.take())
      let name = probe.name(fold=true)
      match at_rule(name) {
        Statement => self.statement(name, groups.is_empty())
        Opaque => self.opaque_block(name)
        Group =>
          if self.group_header() is Some(header) {
            if groups.length() >= 32 {
              self.reject("CSS group nesting limit exceeded (32)")
            }
            groups.push(header)
            self.rules(groups, result)
            ignore(groups.pop())
          }
        kind => self.declaring_rule(name, kind, groups, result)
      }
    } else {
      self.style_rule(groups, false, result)
    }
    self.skip_space()
  }
  if !groups.is_empty() {
    self.reject("Unclosed CSS group block")
  }
}

///|
fn scanner(source : String, label : String) -> Scanner raise GateError {
  let css = without_mark(source)
  guard css.length() <= 1_000_000 else {
    raise InvalidCss(
      label, 1, 1, "Stylesheet exceeds 1,000,000 UTF-16 code units",
    )
  }
  guard !css.contains("\u0000") else {
    raise InvalidCss(label, 1, 1, "NUL characters are outside v1")
  }
  let normalized = css
    .replace_all(old="\r\n", new="\n")
    .replace_all(old="\r", new="\n")
    .replace_all(old="\u000C", new="\n")
  {
    input: normalized.to_array(),
    label,
    index: 0,
    line: 1,
    column: 1,
    scope_units: 0,
    imports: 0,
  }
}

///|
/// Return the check sites and the number of imports left unread.
fn check_sites(
  css : String,
  label : String,
) -> (Array[CheckSite], Int32) raise GateError {
  let scan = scanner(css, label)
  let result : Array[CheckSite] = []
  scan.rules([], result)
  (result, scan.imports)
}
