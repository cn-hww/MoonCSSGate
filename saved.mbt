///|
/// The first release refused stylesheets with imports and wrote no count, so a
/// missing count in its JSON means zero. An explicit null is still an error.
fn with_imports(json : Json) -> Json {
  guard json is Object(fields) && !fields.contains("imports") else {
    return json
  }
  let copy = fields.copy()
  copy["imports"] = @json.to_json(0)
  Json::object(copy)
}

///|
#derive(FromJson)
priv struct SavedReport {
  schema : String
  dataset : String
  targets : Array[Target]
  declarations : Int32
  covered_declarations : Int32
  imports : Int32
  findings : Array[Finding]
}

///|
pub impl @json.FromJson for Report with fn from_json(json, path) {
  let saved : SavedReport = @json.FromJson::from_json(with_imports(json), path)
  {
    schema: saved.schema,
    dataset: saved.dataset,
    targets: saved.targets,
    declarations: saved.declarations,
    covered_declarations: saved.covered_declarations,
    imports: saved.imports,
    findings: saved.findings,
  }
}

///|
#derive(FromJson)
priv struct SavedSummary {
  dataset : String
  targets : Array[Target]
  declarations : Int32
  covered_declarations : Int32
  imports : Int32
  total : RiskCounts
  groups : Array[RiskGroup]
}

///|
pub impl @json.FromJson for RiskSummary with fn from_json(json, path) {
  let saved : SavedSummary = @json.FromJson::from_json(with_imports(json), path)
  {
    dataset: saved.dataset,
    targets: saved.targets,
    declarations: saved.declarations,
    covered_declarations: saved.covered_declarations,
    imports: saved.imports,
    total: saved.total,
    groups: saved.groups,
  }
}
