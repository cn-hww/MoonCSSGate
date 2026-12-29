///|
fn decimal(c : Char) -> Bool {
  c >= '0' && c <= '9'
}

///|
fn hex_value(c : Char) -> Int32 {
  match c {
    '0'..<='9' => c.to_int() - '0'.to_int()
    'a'..<='f' => c.to_int() - 'a'.to_int() + 10
    'A'..<='F' => c.to_int() - 'A'.to_int() + 10
    _ => -1
  }
}

///|
/// A leading byte order mark belongs to the encoding, not to the text.
fn without_mark(source : String) -> String {
  source.strip_prefix("\u{FEFF}").map(s => s.to_owned()).unwrap_or(source)
}

///|
fn name_start(c : Char) -> Bool {
  ident_start(c) || c.to_int() >= 0x80 || c == '\\'
}

///|
fn Scanner::starts_name(self : Scanner) -> Bool {
  match self.at() {
    Some('-') =>
      self.input.get(self.index + 1) is Some(c) && (c == '-' || name_start(c))
    Some(c) => name_start(c)
    None => false
  }
}

///|
/// Consume one escape and advance through its optional hex terminator.
/// CSS maps zero, surrogates and out-of-range numbers to U+FFFD. `strict`
/// rejects them in property names, which baseline keys store decoded.
fn Scanner::escape(
  self : Scanner,
  strict~ : Bool = false,
) -> Char raise GateError {
  let line = self.line
  let column = self.column
  ignore(self.take())
  guard self.at() is Some(c) && c != '\n' else {
    raise InvalidCss(
      self.label,
      line,
      column,
      "Expected a character after the CSS escape",
    )
  }
  if hex_value(c) < 0 {
    return self.take()
  }
  let mut n = 0
  for _ in 0..<6 {
    guard self.at() is Some(next) && hex_value(next) >= 0 else { break }
    n = n * 16 + hex_value(self.take())
  }
  if self.at() is Some(space) && is_space(space) {
    ignore(self.take())
  }
  guard n != 0 && n.to_char() is Some(scalar) else {
    guard strict else { return '\u{FFFD}' }
    raise InvalidCss(
      self.label,
      line,
      column,
      "CSS escape must encode a nonzero Unicode scalar",
    )
  }
  scalar
}

///|
/// The original spelling remains available through the scanner indices.
fn Scanner::name(
  self : Scanner,
  fold~ : Bool = false,
  strict~ : Bool = false,
) -> String raise GateError {
  let out = StringBuilder()
  while self.at() is Some(c) {
    let ch = if c == '\\' {
      self.escape(strict~)
    } else if name_char(c) {
      self.take()
    } else {
      break
    }
    out.write_char(if fold { ch.to_ascii_lowercase() } else { ch })
  }
  out.to_string()
}

///|
fn Scanner::property(self : Scanner) -> String raise GateError {
  let line = self.line
  let column = self.column
  guard self.starts_name() else {
    raise InvalidCss(self.label, line, column, "Expected a CSS property name")
  }
  let name = self.name(strict=true)
  self.skip_space()
  guard name != "--" && self.at() == Some(':') else {
    raise InvalidCss(
      self.label,
      line,
      column,
      "Expected a property name followed by ':'",
    )
  }
  ignore(self.take())
  if name.has_prefix("--") {
    return name
  }
  ascii_lower(name)
}

///|
/// A backslash can protect the final space in a selector or value.
/// CSS whitespace excludes Unicode name characters such as NBSP.
fn trim_component(raw : String) -> String {
  let body = raw.trim(chars=" \n\t")
  if body.is_empty() {
    return ""
  }
  let mut count = 0
  while count < body.length() && body[body.length() - 1 - count] == '\\' {
    count += 1
  }
  if count % 2 == 1 {
    let start = raw.trim_start(chars=" \n\t")
    if start.length() > body.length() {
      return start[:body.length() + 1].to_owned()
    }
  }
  body.to_owned()
}
