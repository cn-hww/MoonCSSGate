///|
fn manifest(text : String) -> Array[(String, String?)] raise CliError {
  let rows = []
  let seen = Map([])
  for i, line in without_mark(text).split("\n") {
    let raw = line.strip_suffix("\r").unwrap_or(line)
    if raw.is_empty() || raw.has_prefix("#") {
      continue
    }
    let fields = raw.split("\t").collect()
    guard rows.length() < 128 &&
      fields.length() <= 2 &&
      fields.iter().all(f => !f.trim().is_empty()) else {
      raise CliError(
        "Manifest line \{i+1}: expected candidate and optional tab-separated baseline (128 files maximum)",
      )
    }
    let path = fields[0].to_owned()
    guard !seen.contains(path) else {
      raise CliError("Manifest line \{i+1}: duplicate candidate " + path)
    }
    seen[path] = true
    rows.push((path, fields.get(1).map(s => s.to_owned())))
  }
  guard !rows.is_empty() else { raise CliError("Manifest has no files") }
  rows
}

///|
fn read_input(path : String) -> String raise CliError {
  read(path) catch {
    e => raise CliError("Cannot read '\{path}' as UTF-8: \{Repr(e)}")
  }
}

///|
fn load_batch(
  path : String,
  catalog : @gate.Catalog,
  targets : Array[@gate.Target],
) -> @gate.Batch raise {
  let rows = manifest(read_input(path))
  let sheets = rows.map(row => {
    let (name, old) = row
    let baseline = if old is Some(file) { Some(read_input(file)) } else { None }
    @gate.Stylesheet::{ path: name, candidate: read_input(name), baseline, }
  })
  catalog.analyze_files(sheets, targets) catch {
    @gate.InvalidBatch(reason) => raise CliError(reason)
    @gate.FileError(name, err) =>
      match err {
        @gate.InvalidCss(side, line, col, message) => {
          let file = if side == "baseline" {
            let mut previous = name
            for row in rows {
              if row.0 == name {
                previous = row.1.unwrap_or(name)
              }
            }
            previous
          } else {
            name
          }
          raise CliError("\{file}:\{line}:\{col}: \{side}: \{message}")
        }
        _ => raise err
      }
  }
}
