///|
#derive(Debug)
suberror CliError {
  CliError(String)
}

///|
fn parse_target(
  text : StringView,
  location : String,
) -> @gate.Target raise CliError {
  match text.split(":").collect() {
    [browser, version] if !browser.is_empty() && !version.is_empty() =>
      { browser: browser.to_owned(), version: version.to_owned(), }
    _ => raise CliError(location + ": expected a target such as safari:15.6")
  }
}

///|
fn parse_target_file(
  path : String,
  contents : String,
) -> Array[@gate.Target] raise CliError {
  guard contents.length() <= 16384 else {
    raise CliError("Target file '\{path}' exceeds 16,384 UTF-16 code units")
  }
  let targets = []
  for index, raw in contents.split("\n") {
    let line = raw.trim()
    if line.is_empty() || line.has_prefix("#") {
      continue
    }
    let location = "\{path}:\{index + 1}"
    guard targets.length() < 16 else {
      raise CliError(location + ": supply at most 16 browser targets")
    }
    targets.push(parse_target(line, location))
  }
  guard !targets.is_empty() else {
    raise CliError("Target file '\{path}' has no browser targets")
  }
  targets
}
