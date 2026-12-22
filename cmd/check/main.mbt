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
let usage = "Usage: check (CANDIDATE.css | --files MANIFEST) [--analyze | --summary] [--baseline BASE.css] [--catalog FILE] (BROWSER:VERSION ... | --targets FILE)"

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
  try {
    guard args.length() >= 2 else { raise CliError(usage) }
    let batch = args[0] == "--files"
    let mut start = if batch { 2 } else { 1 }
    guard args.length() > start else { raise CliError(usage) }
    let summary = args[start] == "--summary"
    let detailed = args[start] == "--analyze" || summary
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
      Some(read(args[start - 1]))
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
      let output = if summary {
        @json.to_json(result.summary)
      } else {
        @json.to_json(result)
      }
      println(output.stringify(indent=2))
      if !result.passes() {
        finish(1)
      }
      return
    }
    let report = if detailed {
      let analysis = catalog.analyze(read(args[0]), targets, baseline?)
      let output = if summary {
        @json.to_json(analysis.summary())
      } else {
        @json.to_json(analysis)
      }
      println(output.stringify(indent=2))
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
    CliError(message) => {
      println(message)
      finish(2)
    }
    @gate.InvalidTarget(message) => {
      println("Invalid browser target: " + message)
      finish(2)
    }
    @gate.InvalidCss(side, line, column, message) => {
      println("\{side}:\{line}:\{column}: \{message}")
      finish(2)
    }
    error => {
      println("\{Repr(error)}")
      finish(2)
    }
  }
}
