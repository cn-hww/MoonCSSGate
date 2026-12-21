///|
fn line_names(part : ValuePart) -> Bool {
  guard part is Bracket(names) else { return false }
  names.iter().all(item => item is Ident(_))
}

///|
fn positive_integer(text : String) -> Bool {
  let digits = text.strip_prefix("+").unwrap_or(text[:])
  digits.iter().all(decimal) && digits.iter().any(c => c != '0')
}

///|
/// Match named lines and name-repeat after a literal subgrid keyword.
/// Keep unresolved variable tails visible when the leading keyword is explicit.
fn is_subgrid(parts : Array[ValuePart]) -> Bool {
  guard parts.get(0) is Some(Ident(first)) && ascii_lower(first) == "subgrid" else {
    return false
  }
  for part in parts[1:] {
    if line_names(part) {
      continue
    }
    guard part is Call(name, args) else { return false }
    match ascii_lower(name) {
      "repeat" => {
        guard args is [[count], lines] &&
          !lines.is_empty() &&
          lines.iter().all(line_names) else {
          return false
        }
        match count {
          Number(n) if positive_integer(n) => ()
          Ident(s) if ascii_lower(s) == "auto-fill" => ()
          Call(_, _) => ()
          _ => return false
        }
      }
      "var" | "env" => ()
      _ => return false
    }
  }
  true
}
