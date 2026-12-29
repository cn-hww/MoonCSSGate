///|
/// A missing entry differs from a browser with explicitly unavailable support.
#derive(Eq, Debug)
pub(all) enum Support {
  Supported(String)
  Requires(String)
  Unavailable
  Unknown
}

///|
#derive(Debug)
pub suberror CatalogError {
  InvalidCatalog(Int32, String)
}

///|
priv struct Minimum {
  spelling : String
  version : Array[Int32]
}

///|
priv struct Thresholds {
  chrome : Minimum?
  firefox : Minimum?
  safari : Minimum?
}

///|
/// An immutable snapshot. Overrides replace whole rows of the bundled data.
pub struct Catalog {
  dataset : String
  priv entries : Map[String, Thresholds]
  priv changed : Array[String]
}

///|
fn minimum(
  raw : String,
  browser : String,
  line : Int32,
) -> Minimum? raise CatalogError {
  if raw == "unavailable" {
    return None
  }
  let version = parse_version(raw) catch {
    _ =>
      raise InvalidCatalog(
        line,
        "Expected a positive dotted version or unavailable for " + browser,
      )
  }
  Some({ spelling: raw, version, })
}

///|
fn thresholds(
  chrome : String,
  firefox : String,
  safari : String,
  line : Int32,
) -> Thresholds raise CatalogError {
  {
    chrome: minimum(chrome, "chrome", line),
    firefox: minimum(firefox, "firefox", line),
    safari: minimum(safari, "safari", line),
  }
}

///|
fn Minimum::status(self : Minimum, actual : Array[Int32]) -> Support {
  for index, required in self.version {
    let n = actual.get(index).unwrap_or(0)
    if n < required {
      return Requires(self.spelling)
    }
    if n > required {
      break
    }
  }
  Supported(self.spelling)
}

///|
fn Thresholds::status(
  self : Thresholds,
  browser : String,
  version : Array[Int32],
) -> Support {
  let threshold = match browser {
    "chrome" => self.chrome
    "firefox" => self.firefox
    "safari" => self.safari
    _ => return Unknown
  }
  match threshold {
    None => Unavailable
    Some(v) => v.status(version)
  }
}

///|
/// Look up a rule independently of a stylesheet. Validate the browser even
/// when the feature ID is unknown.
///
/// ```mbt check
/// test {
///   let t = @mooncssgate.Target::parse("chrome:89")
///   let c = @mooncssgate.Catalog::bundled()
///   assert_true(c.support("css.properties.overflow.clip", t) is Requires("90"))
/// }
/// ```
pub fn Catalog::support(
  self : Catalog,
  feature : String,
  target : Target,
) -> Support raise GateError {
  let version = target.checked_version()
  guard self.entries.get(feature) is Some(row) else { return Unknown }
  row.status(target.browser, version)
}

///|
/// Return a fresh list of all supported feature IDs in lexical order.
pub fn Catalog::features(self : Catalog) -> Array[String] {
  let ids = self.entries.keys().collect()
  ids.sort()
  ids
}

///|
fn fields(line : StringView) -> Array[String] {
  line
  .to_owned()
  .replace_all(old="\t", new=" ")
  .split(" ")
  .filter(s => !s.is_empty())
  .map(s => s.to_owned())
  .collect()
}

///|
/// Load a named override file. Each row contains an existing feature ID and
/// all three thresholds in Chrome, Firefox, Safari order. Errors use one-based
/// line numbers and never change the active data.
///
/// ```mbt check
/// test {
///   let c = @mooncssgate.Catalog::parse(
///     "dataset example\ncss.properties.aspect-ratio 90 89 15",
///   )
///   assert_eq(c.dataset, "example")
///   assert_eq(@mooncssgate.Catalog::parse(c.to_text()).to_text(), c.to_text())
/// }
/// ```
pub fn Catalog::parse(source : String) -> Catalog raise CatalogError {
  let source = without_mark(source)
  guard source.length() <= 65536 else {
    raise InvalidCatalog(1, "Catalog exceeds 65,536 UTF-16 code units")
  }
  let entries = bundled.entries.copy()
  let changed = []
  let mut dataset = ""
  for i, raw in source.split("\n") {
    let line = raw.trim(chars=" \t\r")
    if line.is_empty() || line.has_prefix("#") {
      continue
    }
    let row = fields(line)
    if dataset.is_empty() {
      guard row is ["dataset", id] &&
        id.length() <= 128 &&
        id.iter().all(c => ident_char(c) || c == '.' || c == '/' || c == '@') else {
        raise InvalidCatalog(
          i + 1,
          "Expected dataset NAME with a short ASCII identifier",
        )
      }
      dataset = id
      continue
    }
    if dataset == bundled.dataset {
      raise InvalidCatalog(i + 1, "Use a distinct dataset name for overrides")
    }
    guard row is [feature, chrome, firefox, safari] else {
      raise InvalidCatalog(i + 1, "Expected FEATURE CHROME FIREFOX SAFARI")
    }
    guard entries.contains(feature) else {
      raise InvalidCatalog(i + 1, "Unknown feature " + feature)
    }
    guard !changed.contains(feature) else {
      raise InvalidCatalog(i + 1, "Duplicate feature " + feature)
    }
    entries[feature] = thresholds(chrome, firefox, safari, i + 1)
    changed.push(feature)
  }
  guard !dataset.is_empty() else {
    raise InvalidCatalog(1, "Missing dataset NAME")
  }
  guard !changed.is_empty() || dataset == bundled.dataset else {
    raise InvalidCatalog(
      1, "A custom dataset must override at least one feature",
    )
  }
  changed.sort()
  { dataset, entries, changed, }
}

///|
fn spelling(v : Minimum?) -> String {
  match v {
    Some(m) => m.spelling
    None => "unavailable"
  }
}

///|
/// Write the dataset name and overrides in sorted order. Comments and
/// whitespace are formatting and are not retained.
pub fn Catalog::to_text(self : Catalog) -> String {
  let out = StringBuilder()
  out.write_string("dataset " + self.dataset + "\n")
  for feature in self.changed {
    let row = self.entries[feature]
    out.write_string(
      feature +
      " " +
      spelling(row.chrome) +
      " " +
      spelling(row.firefox) +
      " " +
      spelling(row.safari) +
      "\n",
    )
  }
  out.to_string()
}
