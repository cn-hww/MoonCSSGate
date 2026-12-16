///|
fn overflow_keyword(word : StringView) -> Bool {
  match word {
    "visible" | "hidden" | "clip" | "scroll" | "auto" => true
    _ => false
  }
}

///|
/// The syntax of the shorthand and the availability of clip have
/// independent thresholds. Emit the syntax check first for each target.
fn overflow_features(property : String, value : String) -> Array[Feature] {
  let clip : Feature = {
    id: "css.properties." + property + ".clip",
    chrome: Some("90"),
    firefox: Some("81"),
    safari: Some("16"),
  }
  match keyword_words(value) {
    ["clip"] => [clip]
    [x, y] if property == "overflow" &&
      overflow_keyword(x) &&
      overflow_keyword(y) => {
      let pair : Feature = {
        id: "css.properties.overflow.multiple_keywords",
        chrome: Some("68"),
        firefox: Some("61"),
        safari: Some("13.1"),
      }
      if x == "clip" || y == "clip" {
        [pair, clip]
      } else {
        [pair]
      }
    }
    _ => []
  }
}
