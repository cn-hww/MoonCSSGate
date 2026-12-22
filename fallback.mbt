///|
/// Source evidence only. A fallback does not make a finding pass.
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Fallback {
  finding : Finding
  line : Int32
  column : Int32
  value : String
}

///|
priv struct Prior {
  line : Int32
  column : Int32
  value : String
  important : Bool
}

///|
fn fallback_literal(property : String, parts : Array[ValuePart]) -> Bool {
  let keyword = match parts {
    [Ident(raw)] => ascii_lower(raw)
    _ => ""
  }
  match property {
    "color"
    | "background"
    | "background-color"
    | "border-color"
    | "outline-color"
    | "fill"
    | "stroke" => {
      if parts is [HashName(hex)] {
        return (hex.length() == 3 || hex.length() == 6) &&
          hex.iter().all(c => hex_value(c) >= 0)
      }
      match keyword {
        "black" | "white" | "blue" | "green" | "red" | "transparent" => true
        _ => false
      }
    }
    "display" =>
      match keyword {
        "block"
        | "inline"
        | "inline-block"
        | "flex"
        | "inline-flex"
        | "grid"
        | "inline-grid"
        | "flow-root" => true
        _ => false
      }
    "overflow" | "overflow-x" | "overflow-y" => overflow_keyword(keyword)
    _ => false
  }
}

///|
fn Catalog::remember_fallback(
  self : Catalog,
  site : CheckSite,
  features : Array[String],
  targets : Array[Target],
  versions : Array[Array[Int32]],
  earlier : Map[(Int32, String, Int32), Prior],
) -> Unit {
  guard site.kind is Property(parts, layout, important) else { return }
  guard fallback_literal(site.property, parts) else { return }
  let prior : Prior = {
    line: site.line,
    column: site.column,
    value: site.value,
    important,
  }
  for i, target in targets {
    let key = (layout.block, site.property, i)
    if !important && earlier.get(key) is Some(old) && old.important {
      continue
    }
    if features
      .iter()
      .all(id => {
        self.entries[id].status(target.browser, versions[i]) is Supported(_)
      }) {
      earlier[key] = prior
    }
  }
}
