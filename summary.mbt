///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RiskCounts {
  introduced : Int32
  retained : Int32
  resolved : Int32
  excluded : Int32
  uncertain : Int32
  fallbacks : Int32
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RiskGroup {
  target : Target
  feature : String
  counts : RiskCounts
}

///|
#derive(Eq, Debug, ToJson, FromJson)
pub(all) struct RiskSummary {
  dataset : String
  targets : Array[Target]
  declarations : Int32
  covered_declarations : Int32
  imports : Int32
  total : RiskCounts
  groups : Array[RiskGroup]
}

///|
priv enum Bucket {
  Introduced
  Retained
  Resolved
  Excluded
  Uncertain
  Evidence
}

///|
let zero_counts : RiskCounts = {
  introduced: 0,
  retained: 0,
  resolved: 0,
  excluded: 0,
  uncertain: 0,
  fallbacks: 0,
}

///|
fn RiskCounts::bump(self : RiskCounts, bucket : Bucket) -> RiskCounts {
  match bucket {
    Introduced => { ..self, introduced: self.introduced + 1, }
    Retained => { ..self, retained: self.retained + 1, }
    Resolved => { ..self, resolved: self.resolved + 1, }
    Excluded => { ..self, excluded: self.excluded + 1, }
    Uncertain => { ..self, uncertain: self.uncertain + 1, }
    Evidence => { ..self, fallbacks: self.fallbacks + 1, }
  }
}

///|
fn summarize(analyses : Array[Analysis]) -> RiskSummary {
  let groups : Array[RiskGroup] = []
  let positions = Map([])
  let mut total = zero_counts
  let mut declarations = 0
  let mut covered = 0
  let mut imports = 0
  fn record(f : Finding, bucket : Bucket) -> Unit {
    total = total.bump(bucket)
    let key = (f.target.browser, f.target.version, f.feature)
    if positions.get(key) is Some(i) {
      let group = groups[i]
      groups[i] = { ..group, counts: group.counts.bump(bucket), }
    } else {
      positions[key] = groups.length()
      groups.push({
        target: f.target,
        feature: f.feature,
        counts: zero_counts.bump(bucket),
      })
    }
  }
  for a in analyses {
    declarations += a.report.declarations
    covered += a.report.covered_declarations
    imports += a.report.imports
    for f in a.report.findings {
      record(f, if f.new_in_candidate { Introduced } else { Retained })
    }
    for f in a.excluded {
      record(f, Excluded)
    }
    for f in a.resolved {
      record(f, Resolved)
    }
    for f in a.uncertain {
      record(f, Uncertain)
    }
    for e in a.fallbacks {
      record(e.finding, Evidence)
    }
  }
  let first = analyses[0].report
  {
    dataset: first.dataset,
    targets: first.targets.copy(),
    declarations,
    covered_declarations: covered,
    imports,
    total,
    groups,
  }
}

///|
/// Count each active feature-target occurrence once. Evidence can overlap.
///
/// ```mbt check
/// test {
///   let t = @mooncssgate.Target::parse("chrome:100")
///   let a = @mooncssgate.Catalog::bundled().analyze(".a{text-wrap:balance}", [t])
///   assert_eq(a.summary().total.introduced, 1)
/// }
/// ```
pub fn Analysis::summary(self : Analysis) -> RiskSummary {
  summarize([self])
}
