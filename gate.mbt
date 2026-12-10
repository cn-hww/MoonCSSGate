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
// A zero minimum represents BCD version_added: false.
priv struct Feature {
  id : String
  chrome : Int32
  firefox : Int32
  safari : Int32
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
fn container_features(value : String) -> Array[Feature] {
  let body = match value.split("!").collect() {
    [body] => body
    [body, suffix] if suffix.trim() == "important" => body
    _ => return []
  }
  let words = body
    .to_owned()
    .replace_all(old="\t", new=" ")
    .replace_all(old="\n", new=" ")
    .split(" ")
    .filter(word => !word.is_empty())
    .collect()
  let inline : Feature = {
    id: "css.properties.container-type.inline-size",
    chrome: 105,
    firefox: 110,
    safari: 16,
  }
  let size : Feature = {
    id: "css.properties.container-type.size",
    chrome: 105,
    firefox: 110,
    safari: 16,
  }
  let scroll : Feature = {
    id: "css.properties.container-type.scroll-state",
    chrome: 133,
    firefox: 0,
    safari: 0,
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
          chrome: 88,
          firefox: 89,
          safari: 15,
        },
      ]
    "container-type" => container_features(value)
    "grid-template-columns" | "grid-template-rows" if starts_keyword(
        value, "subgrid",
      ) =>
      [
        {
          id: "css.properties." + decl.property + ".subgrid",
          chrome: 117,
          firefox: 71,
          safari: 16,
        },
      ]
    _ => []
  }
}

///|
/// Parse a bounded dotted decimal version without floating-point conversion.
fn major_version(raw : String) -> Int32 raise GateError {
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
  let mut value = 0
  for digit in parts[0] {
    value = value * 10 + digit.to_int() - '0'.to_int()
  }
  guard value > 0 else {
    raise InvalidTarget("Browser major version must be positive")
  }
  value
}

///|
fn witness(decl : Declaration) -> (String, String, String) {
  (decl.selector, decl.property, decl.value)
}

///|
/// Check a flat stylesheet against exact desktop Chrome, Firefox and Safari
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
  let versions : Array[Int32] = []
  let seen : Map[(String, String), Bool] = Map([])
  for target in targets {
    guard target.browser == "chrome" ||
      target.browser == "firefox" ||
      target.browser == "safari" else {
      raise InvalidTarget(
        "Supported browser identifiers are chrome, firefox, and safari",
      )
    }
    let key = (target.browser, target.version)
    guard !seen.contains(key) else {
      raise InvalidTarget("Duplicate browser target")
    }
    seen[key] = true
    versions.push(major_version(target.version))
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
        if minimum == 0 || versions[index] < minimum {
          findings.push({
            feature: feature.id,
            target,
            supported_since: if minimum == 0 {
              "unavailable"
            } else {
              minimum.to_string()
            },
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
