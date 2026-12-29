///|
fn add_once(ids : Array[String], feature : String) -> Unit {
  if !ids.contains(feature) {
    ids.push(feature)
  }
}

///|
/// Require the outer argument layout without attempting channel math.
/// A var() can supply multiple components at computed-value time.
/// `rgba()` and `hsla()` are aliases of `rgb()` and `hsl()`.
fn color_feature(raw : String, args : Array[Array[ValuePart]]) -> String? {
  let name = match raw {
    "rgba" => "rgb"
    "hsla" => "hsl"
    _ => raw
  }
  let base = "css.types.color." + name
  match name {
    "color-mix" => {
      guard args is [space, left, right] &&
        space.get(0) is Some(Ident(prefix)) &&
        ascii_lower(prefix) == "in" &&
        space.length() >= 2 &&
        !left.is_empty() &&
        !right.is_empty() else {
        return None
      }
      Some(base)
    }
    "light-dark" => {
      guard args is [light, dark] && !light.is_empty() && !dark.is_empty() else {
        return None
      }
      Some(base)
    }
    "rgb" | "hsl" | "hwb" | "lab" | "lch" | "oklab" | "oklch" | "color" => {
      guard args is [body] && !body.is_empty() else { return None }
      if body[0] is Ident(first) && ascii_lower(first) == "from" {
        if body.length() >= 3 {
          Some(base + ".relative_syntax")
        } else {
          None
        }
      } else if name == "rgb" || name == "hsl" {
        None
      } else if body.length() >= (if name == "color" { 4 } else { 3 }) ||
        body.iter().any(part => part is Call(f, _) && ascii_lower(f) == "var") {
        Some(base)
      } else {
        None
      }
    }
    _ => None
  }
}

///|
/// The parser already bounds the component tree to 64 levels.
fn value_features(parts : Array[ValuePart], ids : Array[String]) -> Unit {
  for part in parts {
    match part {
      Dimension(_, unit) =>
        if length_feature(ascii_lower(unit)) is Some(id) {
          add_once(ids, id)
        }
      Call(raw, args) => {
        let name = ascii_lower(raw)
        if name == "url" {
          continue
        }
        if color_feature(name, args) is Some(id) {
          add_once(ids, id)
        }
        for arg in args {
          value_features(arg, ids)
        }
      }
      Bracket(body) | Group(body) => value_features(body, ids)
      _ => ()
    }
  }
}
