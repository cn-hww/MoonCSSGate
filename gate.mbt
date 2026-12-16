///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Target {
  browser : String
  version : String
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Finding {
  feature : String
  target : Target
  supported_since : String
  selector : String
  property : String
  value : String
  line : Int32
  column : Int32
  new_in_candidate : Bool
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Report {
  schema : String
  dataset : String
  targets : Array[Target]
  declarations : Int32
  covered_declarations : Int32
  findings : Array[Finding]
}

///|
pub fn Report::passes(self : Report) -> Bool {
  !self.findings.iter().any(f => f.new_in_candidate)
}

///|
// None represents BCD version_added: false.
priv struct Feature {
  id : String
  chrome : String?
  firefox : String?
  safari : String?
}

///|
fn starts_keyword(value : String, keyword : String) -> Bool {
  value.has_prefix(keyword) &&
  (
    value.length() == keyword.length() ||
    is_space(value[keyword.length()].to_char().unwrap_or('\u0000')) ||
    value[keyword.length()] == '[' ||
    value[keyword.length()] == '!'
  )
}

///|
fn keyword_words(value : String) -> Array[StringView] {
  let body = match value.split("!").collect() {
    [body] => body
    [body, suffix] if suffix.trim() == "important" => body
    _ => return []
  }
  body
  .trim()
  .to_owned()
  .replace_all(old="\t", new=" ")
  .replace_all(old="\n", new=" ")
  .split(" ")
  .filter(word => !word.is_empty())
  .collect()
}

///|
fn container_features(value : String) -> Array[Feature] {
  let words = keyword_words(value)
  let inline : Feature = {
    id: "css.properties.container-type.inline-size",
    chrome: Some("105"),
    firefox: Some("110"),
    safari: Some("16"),
  }
  let size : Feature = {
    id: "css.properties.container-type.size",
    chrome: Some("105"),
    firefox: Some("110"),
    safari: Some("16"),
  }
  let scroll : Feature = {
    id: "css.properties.container-type.scroll-state",
    chrome: Some("133"),
    firefox: None,
    safari: None,
  }
  match words {
    ["inline-size"] => [inline]
    ["size"] => [size]
    ["scroll-state"] => [scroll]
    ["inline-size", "scroll-state"] | ["scroll-state", "inline-size"] =>
      [inline, scroll]
    ["size", "scroll-state"] | ["scroll-state", "size"] => [size, scroll]
    _ => []
  }
}

///|
fn covered(decl : Declaration) -> Array[Feature] {
  let value = decl.value.to_lower()
  match decl.property {
    "aspect-ratio" =>
      [
        {
          id: "css.properties.aspect-ratio",
          chrome: Some("88"),
          firefox: Some("89"),
          safari: Some("15"),
        },
      ]
    "container-type" => container_features(value)
    "overflow" | "overflow-x" | "overflow-y" =>
      overflow_features(decl.property, value)
    "field-sizing" => {
      guard keyword_words(value) is [keyword] &&
        (keyword == "content" || keyword == "fixed") else {
        return []
      }
      [
        {
          id: "css.properties.field-sizing." + keyword.to_owned(),
          chrome: Some("123"),
          firefox: None,
          safari: Some("26.2"),
        },
      ]
    }
    "white-space" | "white-space-collapse" =>
      whitespace_features(decl.property, value)
    "text-wrap" | "text-wrap-style" => {
      let longhand = decl.property == "text-wrap-style"
      let feature = match keyword_words(value) {
        ["balance"] =>
          {
            id: "css.properties." + decl.property + ".balance",
            chrome: Some(if longhand { "130" } else { "114" }),
            firefox: Some(if longhand { "124" } else { "121" }),
            safari: Some("17.5"),
          }
        ["pretty"] =>
          {
            id: "css.properties." + decl.property + ".pretty",
            chrome: Some(if longhand { "130" } else { "117" }),
            firefox: None,
            safari: Some("26"),
          }
        _ => return []
      }
      [feature]
    }
    "grid-template-columns" | "grid-template-rows" if starts_keyword(
        value, "subgrid",
      ) =>
      [
        {
          id: "css.properties." + decl.property + ".subgrid",
          chrome: Some("117"),
          firefox: Some("71"),
          safari: Some("16"),
        },
      ]
    _ => []
  }
}

///|
/// Parse a bounded dotted decimal version without floating-point conversion.
fn parse_version(raw : String) -> Array[Int32] raise GateError {
  let parts = raw.split(".").collect()
  guard parts.length() <= 4 &&
    parts
    .iter()
    .all(part => {
      part.length() >= 1 &&
      part.length() <= 5 &&
      part.iter().all(c => c >= '0' && c <= '9')
    }) else {
    raise InvalidTarget("Expected a numeric browser version such as 15.6")
  }
  let version = parts.map(decimal_component)
  guard version[0] > 0 else {
    raise InvalidTarget("Browser major version must be positive")
  }
  version
}

///|
fn decimal_component(part : StringView) -> Int32 {
  let mut value = 0
  for digit in part {
    value = value * 10 + digit.to_int() - '0'.to_int()
  }
  value
}

///|
fn Target::checked_version(self : Target) -> Array[Int32] raise GateError {
  guard self.browser == "chrome" ||
    self.browser == "firefox" ||
    self.browser == "safari" else {
    raise InvalidTarget(
      "Supported browser identifiers are chrome, firefox, and safari",
    )
  }
  parse_version(self.version)
}

///|
/// Parse one exact browser:version pair, preserving the version spelling.
pub fn Target::parse(text : StringView) -> Target raise GateError {
  guard text.split(":").collect() is [browser, version] &&
    !browser.is_empty() &&
    !version.is_empty() else {
    raise InvalidTarget("expected a target such as safari:15.6")
  }
  let target : Target = {
    browser: browser.to_owned(),
    version: version.to_owned(),
  }
  ignore(target.checked_version())
  target
}

///|
/// Thresholds in the bundled catalog are trusted digit-only constants.
fn below_minimum(version : Array[Int32], minimum : String?) -> Bool {
  guard minimum is Some(raw) else { return true }
  let parts = raw.split(".").collect()
  for index in 0..<parts.length() {
    let actual = version.get(index).unwrap_or(0)
    let required = decimal_component(parts[index])
    if actual != required {
      return actual < required
    }
  }
  false
}

///|
fn witness(decl : Declaration) -> (String, String, String) {
  (decl.selector, decl.property, decl.value)
}

///|
/// Check a stylesheet against exact desktop Chrome, Firefox and Safari
/// versions. When a baseline is supplied, consume exact declaration witnesses
/// one by one to distinguish newly introduced matches from existing ones.
pub fn check(
  candidate : String,
  targets : Array[Target],
  baseline? : String,
) -> Report raise GateError {
  guard !targets.is_empty() && targets.length() <= 16 else {
    raise InvalidTarget("Supply between 1 and 16 distinct browser targets")
  }
  let versions : Array[Array[Int32]] = []
  let seen : Map[(String, String), Bool] = Map([])
  for target in targets {
    let key = (target.browser, target.version)
    guard !seen.contains(key) else {
      raise InvalidTarget("Duplicate browser target")
    }
    seen[key] = true
    versions.push(target.checked_version())
  }
  let previous : Map[(String, String, String), Int32] = Map([])
  if baseline is Some(css) {
    for decl in declarations(css, "baseline") {
      let key = witness(decl)
      previous[key] = previous.get(key).unwrap_or(0) + 1
    }
  }
  let current = declarations(candidate, "candidate")
  let findings = []
  let mut count = 0
  for decl in current {
    let features = covered(decl)
    guard !features.is_empty() else { continue }
    count += 1
    let key = witness(decl)
    let remaining = previous.get(key).unwrap_or(0)
    if remaining > 0 {
      previous[key] = remaining - 1
    }
    for index, target in targets {
      for feature in features {
        let minimum = match target.browser {
          "chrome" => feature.chrome
          "firefox" => feature.firefox
          _ => feature.safari
        }
        if below_minimum(versions[index], minimum) {
          findings.push({
            feature: feature.id,
            target,
            supported_since: minimum.unwrap_or("unavailable"),
            selector: decl.selector,
            property: decl.property,
            value: decl.value,
            line: decl.line,
            column: decl.column,
            new_in_candidate: remaining == 0,
          })
        }
      }
    }
  }
  {
    schema: "mooncssgate/report-1",
    dataset: "mdn/browser-compat-data@v7.3.0",
    targets: targets.copy(),
    declarations: current.length(),
    covered_declarations: count,
    findings,
  }
}
