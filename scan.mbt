///|
#derive(Debug)
pub suberror GateError {
  InvalidTarget(String)
  InvalidCss(String, Int32, Int32, String)
}

///|
priv struct Declaration {
  selector : String
  property : String
  value : String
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
) -> Unit raise GateError {
  if out.is_empty() || is_space(self.input[self.index - 1]) {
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
/// Only a complete url function name starts a URL token.
fn Scanner::url_open(self : Scanner) -> Bool {
  let i = self.index
  i >= 3 &&
  (self.input[i - 3] == 'u' || self.input[i - 3] == 'U') &&
  (self.input[i - 2] == 'r' || self.input[i - 2] == 'R') &&
  (self.input[i - 1] == 'l' || self.input[i - 1] == 'L') &&
  (i == 3 || (!name_char(self.input[i - 4]) && self.input[i - 4] != '#'))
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
/// Read one selector or declaration component without treating quoted or
/// parenthesized separators as structural CSS delimiters.
fn Scanner::component(
  self : Scanner,
  stops : Array[Char],
  selector_context~ : Bool = false,
  value_context~ : Bool = false,
) -> String raise GateError {
  let out = StringBuilder()
  let closers : Array[Char] = []
  while self.at() is Some(c) {
    if closers.is_empty() && stops.contains(c) {
      break
    }
    if self.comment_here() {
      if selector_context {
        self.selector_comment(out)
      } else {
        self.comment()
        out.write_char(' ')
      }
      continue
    }
    match c {
      '\'' | '"' => {
        self.quoted(c, out)
        continue
      }
      '(' => {
        if value_context && self.url_open() {
          if closers.length() >= 64 {
            self.reject("CSS nesting limit exceeded (64)")
          }
          if self.raw_url(out) {
            continue
          }
        }
        closers.push(')')
      }
      '[' => closers.push(']')
      ')' | ']' =>
        if closers.pop() != Some(c) {
          self.reject("Unbalanced parentheses or brackets")
        }
      '{' | '}' => self.reject("Unexpected brace inside a CSS component")
      '@' => self.reject("Unexpected at-rule inside a CSS component")
      '\\' => self.reject("Escaped identifiers outside strings are outside v1")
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
  out.to_string().trim().to_owned()
}

///|
fn property_char(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_'
}

///|
fn Scanner::declaration_block(
  self : Scanner,
  selector : String,
  result : Array[Declaration],
) -> Unit raise GateError {
  self.skip_space()
  while self.at() != Some('}') {
    if self.at() == Some(';') {
      ignore(self.take())
      self.skip_space()
      continue
    }
    let line = self.line
    let column = self.column
    let raw = self.component([':', ';', '{', '}'])
    let custom = raw.has_prefix("--")
    let property = if custom { raw } else { raw.to_lower() }
    let valid = if custom {
      property.length() > 2 && property.iter().all(name_char)
    } else {
      !property.is_empty() &&
      property.iter().all(property_char) &&
      !(property[0] >= '0' && property[0] <= '9')
    }
    guard valid && self.at() == Some(':') else {
      raise InvalidCss(
        self.label,
        line,
        column,
        "Expected a property name followed by ':'",
      )
    }
    ignore(self.take())
    let stops = if custom { [';', '}'] } else { [';', '}', ':'] }
    let value = self.component(stops, value_context=true)
    if self.at() == Some(':') {
      self.reject(
        "Unexpected ':' in declaration value; check for a missing semicolon",
      )
    }
    guard !value.is_empty() || custom else {
      raise InvalidCss(self.label, line, column, "Expected a declaration value")
    }
    result.push({ selector, property, value, line, column, })
    if self.at() == Some(';') {
      ignore(self.take())
    }
    self.skip_space()
  }
  ignore(self.take())
}

///|
fn ident_start(c : Char) -> Bool {
  (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c == '_'
}

///|
fn ident_char(c : Char) -> Bool {
  ident_start(c) || c == '-' || (c >= '0' && c <= '9')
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
  let keyword = StringBuilder()
  while self.at() is Some(c) && ident_char(c) {
    keyword.write_char(self.take())
  }
  let name = keyword.to_string().to_lower()
  guard name == "media" ||
    name == "layer" ||
    name == "supports" ||
    name == "container" else {
    raise InvalidCss(
      self.label,
      line,
      column,
      "Unsupported at-rule; use @media, @supports, @container, or named @layer",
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
  result : Array[Declaration],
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
      if self.group_header() is Some(header) {
        if groups.length() >= 32 {
          self.reject("CSS group nesting limit exceeded (32)")
        }
        groups.push(header)
        self.rules(groups, result)
        ignore(groups.pop())
      }
    } else {
      let selector = self.component(['{', ';', '}'], selector_context=true)
      if selector.is_empty() || self.at() != Some('{') {
        self.reject("Expected a selector followed by an opening brace")
      }
      ignore(self.take())
      // Keep the existing selector string for top-level rules. A scoped
      // witness cannot collide with a top-level selector, which cannot start
      // with an at-keyword in this grammar.
      let scoped = if groups.is_empty() {
        selector
      } else {
        groups.join(" { ") + " { " + selector + " }".repeat(groups.length())
      }
      self.declaration_block(scoped, result)
    }
    self.skip_space()
  }
  if !groups.is_empty() {
    self.reject("Unclosed CSS group block")
  }
}

///|
fn declarations(
  css : String,
  label : String,
) -> Array[Declaration] raise GateError {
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
  let scan : Scanner = {
    input: normalized.to_array(),
    label,
    index: 0,
    line: 1,
    column: 1,
  }
  let result : Array[Declaration] = []
  scan.rules([], result)
  result
}
