///|
/// Decoded names and exact decimal spellings. Calls contain comma-separated
/// argument lists, including any empty argument. Raw URLs stay opaque.
#derive(Eq, Debug)
pub(all) enum ValuePart {
  Ident(String)
  HashName(String)
  Number(String)
  Dimension(String, String)
  Percentage(String)
  Quoted(String)
  Url(String)
  Call(String, Array[Array[ValuePart]])
  Group(Array[ValuePart])
  Bracket(Array[ValuePart])
  Delim(Char)
}

///|
/// Keep the input intact for consumers that need whitespace or escape spelling.
#derive(Eq, Debug)
pub(all) struct CssValue {
  source : String
  parts : Array[ValuePart]
  important : Bool
}

///|
fn ascii_lower(text : String) -> String {
  let out = StringBuilder()
  for c in text {
    out.write_char(c.to_ascii_lowercase())
  }
  out.to_string()
}

///|
fn Scanner::digit_at(self : Scanner, i : Int32) -> Bool {
  self.input.get(i) is Some(c) && decimal(c)
}

///|
fn Scanner::starts_number(self : Scanner) -> Bool {
  let i = if self.at() is Some('+' | '-') { self.index + 1 } else { self.index }
  self.digit_at(i) || (self.input.get(i) == Some('.') && self.digit_at(i + 1))
}

///|
fn Scanner::digits(self : Scanner) -> Unit raise GateError {
  while self.at() is Some(c) && decimal(c) {
    ignore(self.take())
  }
}

///|
/// Keep exponents lexical. In 2em the e belongs to the unit, in 2e3em
/// it introduces an exponent. No floating point conversion is needed.
fn Scanner::numeric(self : Scanner) -> ValuePart raise GateError {
  let start = self.index
  if self.at() is Some('+' | '-') {
    ignore(self.take())
  }
  self.digits()
  if self.at() == Some('.') && self.digit_at(self.index + 1) {
    ignore(self.take())
    self.digits()
  }
  if self.at() is Some('e' | 'E') {
    let next = self.index + 1
    let sign = self.input.get(next) is Some('+' | '-')
    if self.digit_at(if sign { next + 1 } else { next }) {
      ignore(self.take())
      if sign {
        ignore(self.take())
      }
      self.digits()
    }
  }
  let number = String::from_array(self.input[start:self.index])
  if self.starts_name() {
    Dimension(number, self.name())
  } else if self.at() == Some('%') {
    ignore(self.take())
    Percentage(number)
  } else {
    Number(number)
  }
}

///|
fn arguments_of(parts : Array[ValuePart]) -> Array[Array[ValuePart]] {
  let args = []
  let mut current = []
  for part in parts {
    if part is Delim(',') {
      args.push(current)
      current = []
    } else {
      current.push(part)
    }
  }
  if !args.is_empty() || !current.is_empty() {
    args.push(current)
  }
  args
}

///|
fn Scanner::parts(
  self : Scanner,
  out : StringBuilder,
  depth : Int32,
  close : Char?,
  custom : Bool,
) -> Array[ValuePart] raise GateError {
  let parts = []
  while self.at() is Some(c) {
    if close == Some(c) {
      out.write_char(self.take())
      return parts
    }
    if depth == 0 {
      if c == ';' || c == '}' {
        break
      }
      if !custom && c == ':' {
        self.reject(
          "Unexpected ':' in declaration value; check for a missing semicolon",
        )
      }
    }
    if is_space(c) {
      out.write_char(self.take())
      continue
    }
    if self.comment_here() {
      self.comment()
      out.write_char(' ')
      continue
    }
    let start = self.index
    if c == '#' &&
      self.input.get(start + 1) is Some(next) &&
      (name_char(next) || next == '\\') {
      ignore(self.take())
      parts.push(HashName(self.name()))
      out.write_string(String::from_array(self.input[start:self.index]))
      continue
    }
    if self.starts_number() {
      parts.push(self.numeric())
      out.write_string(String::from_array(self.input[start:self.index]))
      continue
    }
    if self.starts_name() {
      let name = self.name()
      out.write_string(String::from_array(self.input[start:self.index]))
      if self.at() != Some('(') {
        parts.push(Ident(name))
        continue
      }
      if depth >= 64 {
        self.reject("CSS nesting limit exceeded (64)")
      }
      if ascii_lower(name) == "url" && self.raw_url(out) {
        parts.push(Url(String::from_array(self.input[start:self.index])))
        continue
      }
      out.write_char(self.take())
      let body = self.parts(out, depth + 1, Some(')'), custom)
      parts.push(Call(name, arguments_of(body)))
      continue
    }
    match c {
      '\'' | '"' => {
        self.quoted(c, out)
        parts.push(Quoted(String::from_array(self.input[start:self.index])))
      }
      '(' | '[' => {
        if depth >= 64 {
          self.reject("CSS nesting limit exceeded (64)")
        }
        out.write_char(self.take())
        let end = if c == '(' { ')' } else { ']' }
        let body = self.parts(out, depth + 1, Some(end), custom)
        parts.push(if c == '(' { Group(body) } else { Bracket(body) })
      }
      ')' | ']' => self.reject("Unbalanced parentheses or brackets")
      '{' | '}' => self.reject("Unexpected brace inside a CSS component")
      '@' => self.reject("Unexpected at-rule inside a CSS component")
      _ => {
        out.write_char(self.take())
        parts.push(Delim(c))
      }
    }
  }
  if depth != 0 {
    self.reject("Unclosed parentheses or brackets")
  }
  parts
}

///|
fn take_priority(parts : Array[ValuePart]) -> Bool {
  let n = parts.length()
  if n >= 2 &&
    parts[n - 2] is Delim('!') &&
    parts[n - 1] is Ident(keyword) &&
    ascii_lower(keyword) == "important" {
    ignore(parts.pop())
    ignore(parts.pop())
    return true
  }
  false
}

///|
/// Parse one declaration value with no trailing semicolon. This describes
/// component structure without evaluating variables or checking property types.
///
/// ```mbt check
/// test {
///   let v = @mooncssgate.parse_value("1.25rem !important")
///   assert_true(v.important)
///   assert_true(v.parts is [Dimension("1.25", "rem")])
/// }
/// ```
pub fn parse_value(source : String) -> CssValue raise GateError {
  let scan = scanner(source, "value")
  let parts = scan.parts(StringBuilder(), 0, None, true)
  if scan.at() != None {
    scan.reject("Expected one value without a declaration terminator")
  }
  let important = take_priority(parts)
  { source, parts, important, }
}
