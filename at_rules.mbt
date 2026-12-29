///|
priv enum AtRule {
  /// Ends at a semicolon and holds no declarations.
  Statement
  Keyframes
  /// Holds real properties. Only a page adds nested margin boxes.
  Properties(Bool)
  /// Descriptors, or a block that none of the checked browsers applies.
  Opaque
  /// Conditional groups and layers. Also reports unsupported names.
  Group
}

///|
fn at_rule(name : String) -> AtRule {
  match name {
    "charset" | "import" | "namespace" => Statement
    "keyframes" | "-webkit-keyframes" | "-moz-keyframes" => Keyframes
    "page" => Properties(true)
    "position-try" => Properties(false)
    "font-face"
    | "font-feature-values"
    | "font-palette-values"
    | "property"
    | "counter-style"
    | "color-profile"
    | "view-transition"
    | "viewport"
    | "-ms-viewport"
    | "-ms-keyframes"
    | "-o-keyframes"
    | "-moz-document" => Opaque
    _ => Group
  }
}

///|
/// Read past text without checking it. Strings, URLs, escapes and nested
/// blocks stay whole, so a delimiter inside them cannot end the text early.
fn Scanner::skim(self : Scanner, stops : Array[Char]) -> Unit raise GateError {
  let closers : Array[Char] = []
  let sink = StringBuilder()
  while self.at() is Some(c) {
    if closers.is_empty() && stops.contains(c) {
      return
    }
    if self.comment_here() {
      self.comment()
      continue
    }
    if self.starts_name() {
      if self.name(fold=true) == "url" && self.at() == Some('(') {
        ignore(self.raw_url(sink))
      }
      continue
    }
    match c {
      '\'' | '"' => {
        self.quoted(c, sink)
        continue
      }
      '(' => closers.push(')')
      '[' => closers.push(']')
      '{' => closers.push('}')
      ')' | ']' | '}' =>
        if closers.pop() != Some(c) {
          self.reject("Unbalanced parentheses, brackets or braces")
        }
      _ => ()
    }
    if closers.length() > 64 {
      self.reject("CSS nesting limit exceeded (64)")
    }
    ignore(self.take())
  }
  if !closers.is_empty() {
    self.reject("Unclosed parentheses, brackets or braces")
  }
}

///|
/// An import names a stylesheet that this scan never reads. Count it so that a
/// passing report cannot be mistaken for a check of the imported rules.
fn Scanner::statement(
  self : Scanner,
  name : String,
  top_level : Bool,
) -> Unit raise GateError {
  let line = self.line
  let column = self.column
  guard top_level else {
    self.reject("@" + name + " is only valid at the top level of a stylesheet")
  }
  ignore(self.take())
  ignore(self.name())
  self.skip_space()
  let probe = self.cursor()
  let operand = match self.at() {
    Some('"' | '\'') => true
    _ if name == "charset" => false
    _ if name == "namespace" => self.starts_name()
    _ => probe.name(fold=true) == "url" && probe.at() == Some('(')
  }
  guard operand else {
    raise InvalidCss(
      self.label,
      line,
      column,
      if name == "charset" {
        "Expected a quoted encoding after @charset"
      } else {
        "Expected a URL after @" + name
      },
    )
  }
  self.skim([';', '{', '}'])
  // The end of the file also closes a statement.
  match self.at() {
    Some(';') => ignore(self.take())
    None => ()
    _ =>
      raise InvalidCss(
        self.label,
        line,
        column,
        "Expected a semicolon after @" + name,
      )
  }
  if name == "import" {
    self.imports += 1
  }
}

///|
fn Scanner::opaque_block(self : Scanner, name : String) -> Unit raise GateError {
  let line = self.line
  let column = self.column
  ignore(self.take())
  ignore(self.name())
  self.skim(['{', ';', '}'])
  guard self.at() == Some('{') else {
    raise InvalidCss(
      self.label,
      line,
      column,
      "Expected an opening brace after @" + name,
    )
  }
  ignore(self.take())
  self.skim(['}'])
  ignore(self.take())
}

///|
/// Keyframe steps and page boxes accept declarations but no nested rules.
fn Scanner::property_block(
  self : Scanner,
  path : Array[String],
  margins : Bool,
  result : Array[CheckSite],
) -> Unit raise GateError {
  let selector = self.scoped_selector(path)
  let guards = guard_path(path)
  let layout : LayoutContext = {
    block: self.index,
    mode: None,
    important: false,
  }
  self.skip_space()
  while self.at() != Some('}') {
    if self.at() == Some(';') {
      ignore(self.take())
    } else if margins && self.at() == Some('@') {
      ignore(self.take())
      let name = self.name(fold=true)
      self.skip_space()
      guard ["top-", "bottom-", "left-", "right-"]
        .iter()
        .any(side => name.has_prefix(side)) &&
        self.at() == Some('{') else {
        self.reject("Expected a page margin box such as @top-center")
      }
      ignore(self.take())
      path.push("@" + name)
      self.property_block(path, false, result)
      ignore(path.pop())
    } else {
      self.declaration(selector, guards, layout, result)
    }
    self.skip_space()
  }
  ignore(self.take())
}

///|
/// Animated values are real property values. Each step keeps its own path, so
/// a baseline can tell the same declaration in two animations apart.
fn Scanner::declaring_rule(
  self : Scanner,
  name : String,
  kind : AtRule,
  groups : Array[String],
  result : Array[CheckSite],
) -> Unit raise GateError {
  let line = self.line
  let column = self.column
  ignore(self.take())
  ignore(self.name())
  let prelude = self.component(['{', ';', '}'], selector_context=true)
  guard (!prelude.is_empty() || name == "page") && self.at() == Some('{') else {
    raise InvalidCss(
      self.label,
      line,
      column,
      if name == "page" {
        "Expected an opening brace after @page"
      } else {
        "Expected a name and an opening brace after @" + name
      },
    )
  }
  ignore(self.take())
  if groups.length() >= 32 {
    self.reject("CSS group nesting limit exceeded (32)")
  }
  groups.push(
    if prelude.is_empty() {
      "@" + name
    } else {
      "@\{name} \{prelude}"
    },
  )
  if kind is Properties(margins) {
    self.property_block(groups, margins, result)
  } else {
    self.skip_space()
    while self.at() != Some('}') {
      let step = self.component(['{', ';', '}'], selector_context=true)
      if step.is_empty() || self.at() != Some('{') {
        self.reject("Expected a keyframe selector followed by an opening brace")
      }
      ignore(self.take())
      groups.push(step)
      self.property_block(groups, false, result)
      ignore(groups.pop())
      self.skip_space()
    }
    ignore(self.take())
  }
  ignore(groups.pop())
}
