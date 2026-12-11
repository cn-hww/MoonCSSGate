///|
fn whitespace_features(property : String, value : String) -> Array[Feature] {
  guard keyword_words(value) is [keyword] else { return [] }
  let longhand = property == "white-space-collapse"
  let (chrome, firefox, safari) = match keyword {
    "break-spaces" if !longhand => (Some("76"), Some("69"), Some("13.1"))
    "wrap" if !longhand => (Some("114"), Some("124"), Some("18"))
    "break-spaces" | "collapse" | "preserve" | "preserve-breaks" =>
      (Some("114"), Some("124"), Some(if longhand { "17.4" } else { "18" }))
    "preserve-spaces" => (None, Some("124"), None)
    _ => return []
  }
  [
    {
      id: "css.properties." + property + "." + keyword.to_owned(),
      chrome,
      firefox,
      safari,
    },
  ]
}
