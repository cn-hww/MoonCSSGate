///|
fn escape_command(text : String, property~ : Bool = false) -> String {
  let out = StringBuilder()
  for c in text {
    match c {
      '%' => out.write_string("%25")
      '\r' => out.write_string("%0D")
      '\n' => out.write_string("%0A")
      ':' if property => out.write_string("%3A")
      ',' if property => out.write_string("%2C")
      _ => out.write_char(c)
    }
  }
  out.to_string()
}

///|
fn annotation(path : String, f : @gate.Finding) -> String {
  let level = if f.new_in_candidate { "error" } else { "notice" }
  let since = if f.supported_since == "unavailable" {
    "unavailable"
  } else {
    "requires " + f.supported_since
  }
  let message = "\{f.feature} on \{f.target.browser} \{f.target.version} (\{since})"
  let file = escape_command(path, property=true)
  "::\{level} file=\{file},line=\{f.line},col=\{f.column}::\{escape_command(message)}"
}

///|
fn annotate(path : String, r : @gate.Report) -> Unit {
  for finding in r.findings {
    println(annotation(path, finding))
  }
}

///|
fn totals(summary : @gate.RiskSummary) -> String {
  let counts = summary.total
  let line = "CSS risks: \{counts.introduced} new, \{counts.retained} retained, \{counts.resolved} resolved, \{counts.excluded} excluded"
  if summary.imports == 0 {
    line
  } else {
    line + "\n::notice::Imported stylesheets not checked: \{summary.imports}"
  }
}

///|
fn input_error(message : String, github : Bool) -> Unit {
  println(if github { "::error::" + escape_command(message) } else { message })
  finish(2)
}
