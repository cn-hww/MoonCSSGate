///|
/// Only fold keyword sequences. Keep arbitrary identifiers, strings, functions
/// and named grid lines exact. Prefix keys to separate raw and decoded forms.
fn comparison_value(decl : CheckSite) -> String {
  if decl.kind is Property(parts, _, important) {
    match decl.property {
      "display"
      | "overflow"
      | "overflow-x"
      | "overflow-y"
      | "grid-template-columns"
      | "grid-template-rows"
      | "container-type"
      | "field-sizing"
      | "white-space"
      | "white-space-collapse"
      | "text-wrap"
      | "text-wrap-style" => {
        let words = keyword_words(parts)
        if !words.is_empty() && words.iter().all(w => w.iter().all(ident_char)) {
          let prefix = if important { "important:" } else { "keywords:" }
          return prefix + words.join(" ")
        }
      }
      _ => ()
    }
  }
  "raw:" + decl.value
}

///|
/// Consume leftover occurrences from the end so earlier duplicates match first.
fn Catalog::removed(
  self : Catalog,
  old : Array[CheckSite],
  remaining : Map[(String, String, String, String), Int32],
  targets : Array[Target],
  versions : Array[Array[Int32]],
  cache : Map[(String, Int32), Bool?],
) -> Array[Finding] raise GateError {
  let unmatched = []
  for i = old.length() - 1; i >= 0; i = i - 1 {
    let decl = old[i]
    let features = self
      .covered(decl)
      .filter(id => {
        let key = witness(decl, id, true)
        let n = remaining.get(key).unwrap_or(0)
        if n > 0 {
          remaining[key] = n - 1
        }
        n > 0
      })
    if !features.is_empty() {
      unmatched.push((decl, features))
    }
  }
  let result = []
  for i = unmatched.length() - 1; i >= 0; i = i - 1 {
    let (decl, features) = unmatched[i]
    for index, target in targets {
      if guard_state(decl.guards, target.browser, versions[index], index, cache) ==
        Some(false) {
        continue
      }
      for feature in features {
        if self.finding(decl, feature, target, versions[index], false)
          is Some(f) {
          result.push(f)
        }
      }
    }
  }
  result
}

///|
/// Active risks not matched by the baseline.
pub fn Analysis::introduced(self : Analysis) -> Array[Finding] {
  self.report.findings.filter(f => f.new_in_candidate)
}

///|
/// Active risks matched one-to-one against the baseline.
pub fn Analysis::retained(self : Analysis) -> Array[Finding] {
  self.report.findings.filter(f => !f.new_in_candidate)
}
