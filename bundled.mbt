///|
/// Unprefixed desktop thresholds from the pinned BCD records in docs/provenance.md.
fn load_bundled() -> Catalog raise CatalogError {
  let entries = Map([])
  fn add(
    suffix : String,
    chrome : String,
    firefox : String,
    safari : String,
  ) -> Unit raise CatalogError {
    let id = if suffix.has_prefix("css.") {
      suffix
    } else {
      "css.properties." + suffix
    }
    if entries.contains(id) {
      raise InvalidCatalog(1, "Duplicate bundled rule " + id)
    }
    entries[id] = thresholds(chrome, firefox, safari, 1)
  }
  add("aspect-ratio", "88", "89", "15")
  for name in ["lab", "lch", "color"] {
    add("css.types.color." + name, "111", "113", "15")
  }
  for name in ["oklab", "oklch"] {
    add("css.types.color." + name, "111", "113", "15.4")
  }
  add("css.types.color.color-mix", "111", "113", "16.2")
  add("css.types.color.light-dark", "123", "120", "17.5")
  add("css.types.color.hwb", "101", "96", "15")
  for name in ["lab", "lch", "color", "oklab", "oklch", "rgb", "hsl", "hwb"] {
    let chrome = match name {
      "lab" | "lch" | "color" => "119"
      "hsl" | "hwb" => "125"
      _ => "122"
    }
    let safari = if name == "lab" || name == "oklab" { "16.4" } else { "18" }
    add("css.types.color." + name + ".relative_syntax", chrome, "128", safari)
  }
  for axis in ["columns", "rows"] {
    add("grid-template-" + axis + ".subgrid", "117", "71", "16")
  }
  for mode in ["size", "inline-size"] {
    add("container-type." + mode, "105", "110", "16")
  }
  add("container-type.scroll-state", "133", "unavailable", "unavailable")
  for mode in ["content", "fixed"] {
    add("field-sizing." + mode, "123", "unavailable", "26.2")
  }
  add("overflow.multiple_keywords", "68", "61", "13.1")
  for axis in ["overflow", "overflow-x", "overflow-y"] {
    add(axis + ".clip", "90", "81", "16")
  }
  add("text-wrap.balance", "114", "121", "17.5")
  add("text-wrap.pretty", "117", "unavailable", "26")
  add("text-wrap-style.balance", "130", "124", "17.5")
  add("text-wrap-style.pretty", "130", "unavailable", "26")
  add("white-space.break-spaces", "76", "69", "13.1")
  add("white-space.wrap", "114", "124", "18")
  add("white-space-collapse.break-spaces", "114", "124", "17.4")
  for prop in ["white-space", "white-space-collapse"] {
    let safari = if prop == "white-space" { "18" } else { "17.4" }
    for keyword in ["collapse", "preserve", "preserve-breaks"] {
      add(prop + "." + keyword, "114", "124", safari)
    }
    add(prop + ".preserve-spaces", "unavailable", "124", "unavailable")
  }
  { dataset: "mdn/browser-compat-data@v7.3.0", entries, changed: [], }
}

///|
/// Only compile-time constants enter this initializer.
let bundled : Catalog = try! load_bundled()

///|
/// Retrieve the read-only catalog used by the default check.
pub fn Catalog::bundled() -> Catalog {
  bundled
}
