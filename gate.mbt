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
  /// Count of @import rules in the candidate. Their files were not read.
  imports : Int32
  findings : Array[Finding]
}

///|
pub fn Report::passes(self : Report) -> Bool {
  !self.findings.iter().any(f => f.new_in_candidate)
}

///|
fn keyword_words(parts : Array[ValuePart]) -> Array[String] {
  let result = []
  for part in parts {
    guard part is Ident(name) else { return [] }
    result.push(ascii_lower(name))
  }
  result
}

///|
fn Catalog::covered(self : Catalog, site : CheckSite) -> Array[String] {
  match site.kind {
    Rule(id) => [id]
    Property(parts, layout, _) => {
      let ids = self.property_features(site.property, parts, layout)
      value_features(parts, ids)
      ids
    }
  }
}

///|
/// `container: NAME / TYPE` sets `container-type` after the slash.
fn container_type(parts : Array[ValuePart]) -> Array[ValuePart] {
  guard parts.search(Delim('/')) is Some(slash) else { return [] }
  parts[slash + 1:].to_owned()
}

///|
fn Catalog::property_features(
  self : Catalog,
  property : String,
  parts : Array[ValuePart],
  layout : LayoutContext,
) -> Array[String] {
  let base = "css.properties." + property
  match property {
    "aspect-ratio"
    | "margin-inline"
    | "margin-block"
    | "padding-inline"
    | "padding-block"
    | "inset-inline"
    | "inset-block"
    | "inline-size"
    | "block-size" => [base]
    "container" =>
      self.property_features("container-type", container_type(parts), layout)
    "display" => display_features(keyword_words(parts))
    "gap" | "row-gap" | "column-gap" =>
      match layout.mode {
        Some(mode) => [base + "." + mode + "_context"]
        None => []
      }
    "grid-template-columns" | "grid-template-rows" if is_subgrid(parts) =>
      [base + ".subgrid"]
    "overflow" | "overflow-x" | "overflow-y" =>
      overflow_features(property, keyword_words(parts))
    "container-type"
    | "field-sizing"
    | "white-space"
    | "white-space-collapse"
    | "text-wrap"
    | "text-wrap-style" =>
      match keyword_words(parts) {
        [keyword] => {
          let id = base + "." + keyword
          if self.entries.contains(id) {
            [id]
          } else {
            []
          }
        }
        [size, "scroll-state"] | ["scroll-state", size] if property ==
          "container-type" &&
          (size == "size" || size == "inline-size") =>
          [base + "." + size, base + ".scroll-state"]
        _ => []
      }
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
fn witness(
  decl : CheckSite,
  feature : String,
  detailed : Bool,
) -> (String, String, String, String) {
  let value = if detailed { comparison_value(decl) } else { decl.value }
  (decl.selector, decl.property, value, feature)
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
  bundled.check(candidate, targets, baseline?)
}

///|
/// Apply the same data snapshot to both sides of the comparison.
pub fn Catalog::check(
  self : Catalog,
  candidate : String,
  targets : Array[Target],
  baseline? : String,
) -> Report raise GateError {
  self.run(candidate, targets, baseline, false).report
}

///|
/// Evaluate known feature queries per target. Unknown conditions remain active.
///
/// ```mbt check
/// test {
///   let c = @mooncssgate.Catalog::bundled()
///   let t = @mooncssgate.Target::parse("chrome:100")
///   let a = c.analyze("@supports (text-wrap:balance){p{text-wrap:balance}}", [t])
///   assert_eq(a.excluded.length(), 1)
/// }
/// ```
pub fn Catalog::analyze(
  self : Catalog,
  candidate : String,
  targets : Array[Target],
  baseline? : String,
) -> Analysis raise GateError {
  self.run(candidate, targets, baseline, true)
}

///|
fn Catalog::run(
  self : Catalog,
  candidate : String,
  targets : Array[Target],
  baseline : String?,
  detailed : Bool,
) -> Analysis raise GateError {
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
  let previous : Map[(String, String, String, String), Int32] = Map([])
  let old = if baseline is Some(css) {
    check_sites(css, "baseline").0
  } else {
    []
  }
  for decl in old {
    for feature in self.covered(decl) {
      let key = witness(decl, feature, detailed)
      previous[key] = previous.get(key).unwrap_or(0) + 1
    }
  }
  let (current, imports) = check_sites(candidate, "candidate")
  let findings = []
  let excluded = []
  let uncertain = []
  let fallbacks = []
  let earlier = Map([])
  let cache = Map([])
  let mut count = 0
  let mut scanned = 0
  for decl in current {
    let features = self.covered(decl)
    if decl.kind is Property(_, _, _) {
      scanned += 1
      if !features.is_empty() {
        count += 1
      }
    }
    if detailed {
      self.remember_fallback(decl, features, targets, versions, earlier)
    }
    guard !features.is_empty() else { continue }
    let fresh = features.map(feature => {
      let key = witness(decl, feature, detailed)
      let remaining = previous.get(key).unwrap_or(0)
      if remaining > 0 {
        previous[key] = remaining - 1
      }
      remaining == 0
    })
    for index, target in targets {
      for i, feature in features {
        guard self.finding(decl, feature, target, versions[index], fresh[i])
          is Some(finding) else {
          continue
        }
        let state = if detailed {
          guard_state(
            decl.guards,
            target.browser,
            versions[index],
            index,
            cache,
          )
        } else {
          Some(true)
        }
        if state == Some(false) {
          excluded.push(finding)
        } else {
          if state == None {
            uncertain.push(finding)
          }
          findings.push(finding)
          if detailed &&
            decl.kind is Property(_, layout, important) &&
            earlier.get((layout.block, decl.property, index)) is Some(prior) &&
            prior.important == important &&
            prior.line <= decl.line {
            fallbacks.push({
              finding,
              line: prior.line,
              column: prior.column,
              value: prior.value,
            })
          }
        }
      }
    }
  }
  let report : Report = {
    schema: "mooncssgate/report-1",
    dataset: self.dataset,
    targets: targets.copy(),
    declarations: scanned,
    covered_declarations: count,
    imports,
    findings,
  }
  let resolved = if detailed {
    self.removed(old, previous, targets, versions, cache)
  } else {
    []
  }
  { report, excluded, uncertain, fallbacks, resolved, }
}

///|
fn Catalog::finding(
  self : Catalog,
  decl : CheckSite,
  feature : String,
  target : Target,
  version : Array[Int32],
  fresh : Bool,
) -> Finding? raise GateError {
  let minimum = match self.entries[feature].status(target.browser, version) {
    Supported(_) => return None
    Requires(s) => s
    Unavailable => "unavailable"
    Unknown => raise InvalidTarget("Unknown browser " + target.browser)
  }
  Some({
    feature,
    target,
    supported_since: minimum,
    selector: decl.selector,
    property: decl.property,
    value: decl.value,
    line: decl.line,
    column: decl.column,
    new_in_candidate: fresh,
  })
}
