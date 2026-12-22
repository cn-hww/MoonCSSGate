///|
pub(all) struct Stylesheet {
  path : String
  candidate : String
  baseline : String?
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct FileAnalysis {
  path : String
  analysis : Analysis
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct Batch {
  files : Array[FileAnalysis]
  summary : RiskSummary
}

///|
#derive(Debug)
pub suberror BatchError {
  InvalidBatch(String)
  FileError(String, GateError)
}

///|
/// Compare each candidate only with its paired baseline. The path is a label.
/// No filesystem access occurs in the library.
///
/// ```mbt check
/// test {
///   let t = @mooncssgate.Target::parse("chrome:100")
///   let b = @mooncssgate.Catalog::bundled().analyze_files(
///     [{ path: "site.css", candidate: ".a{color:red}", baseline: None, }],
///     [t],
///   )
///   assert_true(b.passes())
/// }
/// ```
pub fn Catalog::analyze_files(
  self : Catalog,
  sheets : Array[Stylesheet],
  targets : Array[Target],
) -> Batch raise BatchError {
  guard sheets.length() >= 1 && sheets.length() <= 128 else {
    raise InvalidBatch("Supply 1 to 128 stylesheets")
  }
  let seen = Map([])
  let files : Array[FileAnalysis] = []
  for sheet in sheets {
    let path = sheet.path
    guard !path.trim().is_empty() && !seen.contains(path) else {
      raise InvalidBatch(
        "Expected a nonempty unique stylesheet path, got '" + path + "'",
      )
    }
    seen[path] = true
    let analysis = self.analyze(
      sheet.candidate,
      targets,
      baseline?=sheet.baseline,
    ) catch {
      err => raise FileError(path, err)
    }
    files.push({ path, analysis, })
  }
  { files, summary: summarize(files.map(f => f.analysis)), }
}

///|
/// A batch passes when every file passes.
pub fn Batch::passes(self : Batch) -> Bool {
  self.files.iter().all(f => f.analysis.report.passes())
}
