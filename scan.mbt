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
/// Read one selector or declaration component without treating quoted or
/// parenthesized separators as structural CSS delimiters.
fn Scanner::component(
  self : Scanner,
  stops : Array[Char],
) -> String raise GateError {
  let out = StringBuilder()
  let closers : Array[Char] = []
  while self.at() is Some(c) {
    if closers.is_empty() && stops.contains(c) {
      break
    }
    if self.comment_here() {
      self.comment()
      out.write_char(' ')
      continue
    }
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
      '{' | '}' =>
        self.reject(
          "Nested rules and brace-valued declarations are outside v1; supply flat CSS",
        )
      '@' =>
        self.reject(
          "At-rules are outside v1; supply flat CSS with imports resolved",
        )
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
  scan.skip_space()
  while scan.at() is Some(_) {
    let selector = scan.component(['{', ';', '}'])
    guard !selector.is_empty() && scan.at() == Some('{') else {
      raise InvalidCss(
        label,
        scan.line,
        scan.column,
        "Expected a selector followed by an opening brace",
      )
    }
    ignore(scan.take())
    scan.skip_space()
    while scan.at() != Some('}') {
      if scan.at() == Some(';') {
        ignore(scan.take())
        scan.skip_space()
        continue
      }
      let line = scan.line
      let column = scan.column
      let property = scan.component([':', ';', '{', '}']).to_lower()
      guard !property.is_empty() &&
        property.iter().all(property_char) &&
        !(property[0] >= '0' && property[0] <= '9') &&
        scan.at() == Some(':') else {
        raise InvalidCss(
          label, line, column, "Expected a property name followed by ':'",
        )
      }
      ignore(scan.take())
      let value = scan.component([';', '}', ':'])
      if scan.at() == Some(':') {
        scan.reject(
          "Unexpected ':' in declaration value; check for a missing semicolon",
        )
      }
      guard !value.is_empty() || property.has_prefix("--") else {
        raise InvalidCss(label, line, column, "Expected a declaration value")
      }
      result.push({ selector, property, value, line, column, })
      if scan.at() == Some(';') {
        ignore(scan.take())
      }
      scan.skip_space()
    }
    ignore(scan.take())
    scan.skip_space()
  }
  result
}
