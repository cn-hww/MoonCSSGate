///|
fn overflow_keyword(word : String) -> Bool {
  match word {
    "visible" | "hidden" | "clip" | "scroll" | "auto" => true
    _ => false
  }
}

///|
/// The syntax of the shorthand and the availability of clip have
/// independent thresholds. Emit the syntax check first for each target.
fn overflow_features(property : String, words : Array[String]) -> Array[String] {
  let clip = "css.properties." + property + ".clip"
  match words {
    ["clip"] => [clip]
    [x, y] if property == "overflow" &&
      overflow_keyword(x) &&
      overflow_keyword(y) => {
      let pair = "css.properties.overflow.multiple_keywords"
      if x == "clip" || y == "clip" {
        [pair, clip]
      } else {
        [pair]
      }
    }
    _ => []
  }
}
