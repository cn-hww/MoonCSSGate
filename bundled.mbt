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
  add("css.selectors.has", "105", "121", "15.4")
  add("css.selectors.nesting.basic", "112", "117", "16.5")
  add("css.selectors.nesting", "120", "117", "17.2")
  for pseudo in ["is", "where"] {
    add("css.selectors." + pseudo, "88", "78", "14")
  }
  add("css.selectors.not.selector_list", "88", "84", "9")
  for pseudo in ["nth-child", "nth-last-child"] {
    add("css.selectors." + pseudo + ".of_syntax", "111", "113", "9")
  }
  add("css.selectors.focus-visible", "86", "85", "15.4")
  add("css.selectors.focus-within", "60", "52", "10.1")
  for pseudo in ["user-valid", "user-invalid"] {
    add("css.selectors." + pseudo, "119", "88", "16.5")
  }
  for name in ["grid", "inline-grid"] {
    add("display." + name, "57", "52", "10.1")
  }
  for name in ["flex", "inline-flex"] {
    add("display." + name, "29", "20", "9")
  }
  add("display.flow-root", "58", "53", "13")
  add("display.multi-keyword_values", "115", "70", "15")
  for prop in ["gap", "row-gap", "column-gap"] {
    add(prop + ".flex_context", "84", "63", "14.1")
    add(prop + ".grid_context", "66", "61", "12")
  }
  for axis in ["inline", "block"] {
    add("margin-" + axis, "87", "66", "14.1")
    add("padding-" + axis, "87", "66", "14.1")
    add("inset-" + axis, "87", "63", "14.1")
    add(axis + "-size", "57", "41", "12.1")
  }
  for
    unit in [
      "vi", "vb", "viewport_percentage_units_dynamic", "viewport_percentage_units_small",
      "viewport_percentage_units_large",
    ] {
    add("css.types.length." + unit, "108", "101", "15.4")
  }
  add("css.types.length.container_query_length_units", "105", "110", "16")
  add("css.types.length.lh", "109", "120", "16.4")
  add("css.types.length.rlh", "111", "120", "16.4")
  add("css.types.length.ic", "106", "97", "15.4")
  add("css.types.length.cap", "118", "97", "17.2")
  add("css.types.length.rcap", "118", "147", "17.2")
  for unit in ["rch", "rex", "ric"] {
    add("css.types.length." + unit, "111", "147", "17.2")
  }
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
