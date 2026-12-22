///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Analysis {
  report : Report
  excluded : Array[Finding]
  uncertain : Array[Finding]
  fallbacks : Array[Fallback]
  resolved : Array[Finding]
}

///|
fn guard_path(path : Array[String]) -> Array[String] {
  path.filter(s => s.has_prefix("@supports "))
}

///|
fn combine(a : Bool?, b : Bool?, conjunction : Bool) -> Bool? {
  if a == Some(!conjunction) || b == Some(!conjunction) {
    Some(!conjunction)
  } else if a == None || b == None {
    None
  } else {
    Some(conjunction)
  }
}

///|
/// Only infer syntax support for exact, catalogued property/keyword pairs.
/// A project override sets release policy and does not change browser behavior.
fn atom(part : ValuePart, browser : String, version : Array[Int32]) -> Bool? {
  guard part is Group(body) else { return None }
  if body is [Ident(raw), Delim(':'), Ident(word)] {
    let prop = ascii_lower(raw)
    let value = ascii_lower(word)
    if prop.has_prefix("--") ||
      !prop.iter().all(ident_char) ||
      !value.iter().all(ident_char) {
      return None
    }
    if prop == "display" && value == "multi-keyword_values" {
      return None
    }
    if prop == "gap" || prop == "row-gap" || prop == "column-gap" {
      return None
    }
    let id = "css.properties." + prop + "." + value
    guard bundled.entries.get(id) is Some(row) else { return None }
    return Some(row.status(browser, version) is Supported(_))
  }
  condition(body, browser, version)
}

///|
fn condition(
  parts : Array[ValuePart],
  browser : String,
  version : Array[Int32],
) -> Bool? {
  if parts is [Ident(op), operand] && ascii_lower(op) == "not" {
    return atom(operand, browser, version).map(x => !x)
  }
  guard parts.length() % 2 == 1 else { return None }
  let mut state = atom(parts[0], browser, version)
  let mut operator = ""
  for i = 1; i < parts.length(); i = i + 2 {
    guard parts[i] is Ident(raw) else { return None }
    let op = ascii_lower(raw)
    guard (op == "and" || op == "or") && (operator == "" || operator == op) else {
      return None
    }
    operator = op
    state = combine(state, atom(parts[i + 1], browser, version), op == "and")
  }
  state
}

///|
fn guard_state(
  guards : Array[String],
  browser : String,
  version : Array[Int32],
  index : Int32,
  cache : Map[(String, Int32), Bool?],
) -> Bool? {
  let mut active = Some(true)
  for header in guards {
    let key = (header, index)
    let value = match cache.get(key) {
      Some(previous) => previous
      None => {
        let result = condition(
          parse_value(header[10:].to_owned()).parts,
          browser,
          version,
        ) catch {
          _ => None
        }
        cache[key] = result
        result
      }
    }
    active = combine(active, value, true)
  }
  active
}
