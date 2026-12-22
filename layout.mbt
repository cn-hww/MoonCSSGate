///|
/// Declarations in one block share the last display value of highest
/// priority. No display is inferred across rules or from a variable.
priv struct LayoutContext {
  block : Int32
  mut mode : String?
  mut important : Bool
}

///|
fn display_inside(words : Array[String]) -> String? {
  let inner = match words {
    ["block", x] | ["inline", x] | [x, "block"] | [x, "inline"] => x
    _ => return None
  }
  match inner {
    "grid" | "flex" | "flow" | "flow-root" | "table" | "ruby" => Some(inner)
    _ => None
  }
}

///|
fn display_mode(words : Array[String]) -> String? {
  match words {
    ["inline-grid"] | ["grid"] => Some("grid")
    ["inline-flex"] | ["flex"] => Some("flex")
    _ =>
      match display_inside(words) {
        Some("grid") => Some("grid")
        Some("flex") => Some("flex")
        _ => None
      }
  }
}

///|
fn display_features(words : Array[String]) -> Array[String] {
  match words {
    ["grid"] | ["inline-grid"] | ["flex"] | ["inline-flex"] | ["flow-root"] =>
      ["css.properties.display." + words[0]]
    _ if display_inside(words) is Some(_) =>
      ["css.properties.display.multi-keyword_values"]
    _ => []
  }
}

///|
fn length_feature(unit : String) -> String? {
  let suffix = match unit {
    "dvh" | "dvw" | "dvb" | "dvi" | "dvmin" | "dvmax" =>
      "viewport_percentage_units_dynamic"
    "lvh" | "lvw" | "lvb" | "lvi" | "lvmin" | "lvmax" =>
      "viewport_percentage_units_large"
    "svh" | "svw" | "svb" | "svi" | "svmin" | "svmax" =>
      "viewport_percentage_units_small"
    "cqh" | "cqw" | "cqb" | "cqi" | "cqmin" | "cqmax" =>
      "container_query_length_units"
    "vi"
    | "vb"
    | "lh"
    | "rlh"
    | "ic"
    | "cap"
    | "rcap"
    | "rch"
    | "rex"
    | "ric" => unit
    _ => return None
  }
  Some("css.types.length." + suffix)
}
