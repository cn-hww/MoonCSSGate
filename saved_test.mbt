///|
fn without(json : Json, field : String) -> Json raise {
  guard json is Object(fields) else { fail("expected an object") }
  let copy = fields.copy()
  copy.remove(field)
  Json::object(copy)
}

///|
test "reports and summaries without an import count read as zero" {
  let t = @mooncssgate.Target::parse("chrome:100")
  let a = @mooncssgate.Catalog::bundled().analyze(".a{height:1dvh}", [t])
  let report : @mooncssgate.Report = @json.from_json(
    without(@json.to_json(a.report), "imports"),
  )
  assert_eq(report, a.report)
  let summary : @mooncssgate.RiskSummary = @json.from_json(
    without(@json.to_json(a.summary()), "imports"),
  )
  assert_eq(summary, a.summary())
}

///|
test "a stored import count survives and other gaps are still errors" {
  let t = @mooncssgate.Target::parse("chrome:100")
  let report = @mooncssgate.check("@import 'a.css';.a{height:1dvh}", [t])
  let json = @json.to_json(report)
  let copy : @mooncssgate.Report = @json.from_json(json)
  assert_eq(copy.imports, 1)
  assert_eq(copy, report)
  let fails = value => {
    try {
      let _ : @mooncssgate.Report = @json.from_json(value)
      false
    } catch {
      _ => true
    }
  }
  guard json is Object(fields) else { fail("expected an object") }
  for value in [Json::null(), @json.to_json("1")] {
    let copy = fields.copy()
    copy["imports"] = value
    assert_true(fails(Json::object(copy)))
  }
  for
    field in [
      "schema", "dataset", "targets", "declarations", "covered_declarations", "findings",
    ] {
    assert_true(fails(without(json, field)))
  }
}
