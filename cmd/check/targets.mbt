///|
#derive(Debug)
suberror CliError {
  CliError(String)
}

///|
/// Windows editors may start a UTF-8 file with a byte order mark.
fn without_mark(text : String) -> String {
  text.strip_prefix("\u{FEFF}").map(s => s.to_owned()).unwrap_or(text)
}

///|
fn parse_target(
  text : StringView,
  location : String,
) -> @gate.Target raise CliError {
  @gate.Target::parse(text) catch {
    @gate.InvalidTarget(message) => raise CliError(location + ": " + message)
    error => raise CliError(location + ": \{Repr(error)}")
  }
}

///|
fn parse_target_file(
  path : String,
  contents : String,
) -> Array[@gate.Target] raise CliError {
  let contents = without_mark(contents)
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
    let target = parse_target(line, location)
    guard !targets.contains(target) else {
      raise CliError("\{location}: Duplicate browser target \{line}")
    }
    targets.push(target)
  }
  guard !targets.is_empty() else {
    raise CliError("Target file '\{path}' has no browser targets")
  }
  targets
}
