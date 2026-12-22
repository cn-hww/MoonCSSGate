///|
test "a risk moved between files is new even when aggregate counts are unchanged" {
  let c = @mooncssgate.Catalog::bundled()
  let css = ".a{text-wrap:balance}"
  let ts = [@mooncssgate.Target::parse("chrome:100")]
  let b = c.analyze_files(
    [
      { path: "z.css", candidate: "", baseline: Some(css), },
      { path: "a.css", candidate: css, baseline: None, },
    ],
    ts,
  )
  assert_false(b.passes())
  assert_eq(b.files.map(f => f.path), ["z.css", "a.css"])
  assert_eq(b.summary.total.introduced, 1)
  assert_eq(b.summary.total.resolved, 1)
  assert_eq(b.summary.groups.length(), 1)
  let copy : @mooncssgate.Batch = @json.from_json(
    @json.parse(@json.to_json(b).stringify()),
  )
  assert_eq(copy, b)
}

///|
test "invalid batches fail atomically and leave the catalog reusable" {
  let c = @mooncssgate.Catalog::bundled()
  let ts = [@mooncssgate.Target::parse("chrome:100")]
  let good : @mooncssgate.Stylesheet = {
    path: "a.css",
    candidate: ".a{color:red}",
    baseline: None,
  }
  for
    bad in [[], [good, good], [{ ..good, path: " ", }], Array::make(129, good)] {
    let failed = try {
      ignore(c.analyze_files(bad, ts))
      false
    } catch {
      @mooncssgate.InvalidBatch(_) => true
      _ => false
    }
    assert_true(failed)
  }
  let failed = try {
    ignore(
      c.analyze_files(
        [good, { ..good, path: "b.css", baseline: Some(".b{"), }],
        ts,
      ),
    )
    false
  } catch {
    @mooncssgate.FileError(
      "b.css",
      @mooncssgate.InvalidCss("baseline", _, _, _),
    ) => true
    _ => false
  }
  assert_true(failed)
  assert_true(c.analyze_files([good], ts).passes())
}
