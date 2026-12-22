///|
#cfg(target="js")
extern "js" fn finish(code : Int32) -> Unit = "(code) => { process.exitCode = code; }"

///|
#cfg(not(target="js"))
fn finish(code : Int32) -> Unit {
  @env.exit(code)
}

///|
fn read(path : String) -> String raise {
  @utf8.decode(@fs.read_file_to_bytes(path))
}

///|
#cfg(target="js")
fn arguments() -> Array[String] {
  @env.args()[2:].to_owned()
}

///|
#cfg(not(target="js"))
fn arguments() -> Array[String] {
  @env.args()[1:].to_owned()
}

///|
let usage = "Usage: check (CANDIDATE.css | --files MANIFEST) [--analyze | --summary | --github] [--baseline BASE.css] [--catalog FILE] (BROWSER:VERSION ... | --targets FILE)"

///|
fn read_catalog(path : String) -> @gate.Catalog raise CliError {
  let source = read(path) catch {
    error =>
      raise CliError(
        "Could not read catalog '\{path}' as UTF-8: \{Repr(error)}",
      )
  }
  @gate.Catalog::parse(source) catch {
    @gate.InvalidCatalog(line, reason) =>
      raise CliError("\{path}:\{line}: \{reason}")
  }
}

///|
fn main {
  let args = arguments()
  if args.length() == 1 && args[0] == "--help" {
    println(usage)
    println("Exit status: 0 no new findings, 1 new findings, 2 input error.")
    return
  }
  let batch = args.get(0) == Some("--files")
  let mut start = if batch { 2 } else { 1 }
  let github = args.get(start) == Some("--github")
  let mut baseline_path = ""
  try {
    guard args.length() >= 2 else { raise CliError(usage) }
    guard args.length() > start else { raise CliError(usage) }
    let summary = args[start] == "--summary"
    let detailed = args[start] == "--analyze" || summary || github
    if detailed {
      start += 1
    }
    guard args.length() > start else { raise CliError(usage) }
    let baseline = if args[start] == "--baseline" {
      guard !batch else { raise CliError("Specify baselines in the manifest") }
      guard args.length() >= start + 3 else {
        fail("--baseline needs a filename and at least one browser target")
      }
      start += 2
      baseline_path = args[start - 1]
      Some(if github { read_input(baseline_path) } else { read(baseline_path) })
    } else {
      None
    }
    let catalog = if args[start] == "--catalog" {
      guard args.length() >= start + 3 && !args[start + 1].has_prefix("--") else {
        raise CliError("--catalog needs a filename followed by browser targets")
      }
      let path = args[start + 1]
      start += 2
      read_catalog(path)
    } else {
      @gate.Catalog::bundled()
    }
    let targets = if args[start] == "--targets" {
      guard args.length() == start + 2 && !args[start + 1].has_prefix("--") else {
        raise CliError(
          "--targets needs exactly one filename and replaces inline targets",
        )
      }
      let path = args[start + 1]
      let contents = read(path) catch {
        error =>
          raise CliError(
            "Could not read target file '\{path}' as UTF-8: \{Repr(error)}",
          )
      }
      parse_target_file(path, contents)
    } else {
      args[start:].map(arg => parse_target(arg[:], "Command line"))
    }
    if batch {
      let result = load_batch(args[1], catalog, targets)
      if github {
        for file in result.files {
          annotate(file.path, file.analysis.report)
        }
        print_totals(result.summary.total)
      } else if summary {
        println(@json.to_json(result.summary).stringify(indent=2))
      } else {
        println(@json.to_json(result).stringify(indent=2))
      }
      if !result.passes() {
        finish(1)
      }
      return
    }
    let report = if detailed {
      let analysis = catalog.analyze(read_input(args[0]), targets, baseline?)
      if github {
        annotate(args[0], analysis.report)
        print_totals(analysis.summary().total)
      } else if summary {
        println(@json.to_json(analysis.summary()).stringify(indent=2))
      } else {
        println(@json.to_json(analysis).stringify(indent=2))
      }
      analysis.report
    } else {
      let r = catalog.check(read(args[0]), targets, baseline?)
      println(@json.to_json(r).stringify(indent=2))
      r
    }
    if !report.passes() {
      finish(1)
    }
  } catch {
    CliError(message) => input_error(message, github)
    @gate.InvalidTarget(message) =>
      input_error("Invalid browser target: " + message, github)
    @gate.InvalidCss(side, line, column, message) => {
      let detail = "\{side}:\{line}:\{column}: \{message}"
      if github {
        let path = if side == "baseline" { baseline_path } else { args[0] }
        let file = escape_command(path, property=true)
        println(
          "::error file=\{file},line=\{line},col=\{column}::\{escape_command(detail)}",
        )
        finish(2)
      } else {
        input_error(detail, false)
      }
    }
    error => input_error("\{Repr(error)}", github)
  }
}
