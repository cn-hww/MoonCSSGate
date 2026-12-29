# MoonCSSGate first release

The release boundary is a source-located check of selected declaration features in CSS style rules, keyframe steps and page boxes, including those inside `@media`, `@supports`, `@container`, `@starting-style` and named `@layer` groups. The core consumes text and explicit browser targets, and the CLI supplies files, reports findings and sets a CI exit status.

1. A design-system team builds two releases. CI compares the stylesheets with Safari 15.6 and Chrome 117. A new subgrid declaration blocks the release, while an identical existing finding remains visible and does not block it.
2. A team adding the gate to a legacy site checks the current artifact without a baseline. It reviews all reported occurrences, then starts passing the last released stylesheet as the baseline for subsequent PRs.
3. A MoonBit build tool calls `check` on emitted CSS before packaging. It presents `Finding` locations in its existing build report and treats `GateError` as an incomplete check.

The scanner tracks source positions as it reads CSS. The public `parse_value` function and stylesheet checks share the same reader for numbers, identifiers, function arguments and priority. Pattern matching yields feature IDs. The catalog resolves each ID against pre-parsed desktop version thresholds. The default `check` delegates to `Catalog::bundled().check`.

A custom `Catalog` copies the bundled index, then validates each replacement row before returning the new snapshot. A rejected catalog raises `CatalogError` and leaves previous snapshots intact. Browser and stylesheet failures use `GateError`. A completed `Report` includes the selected dataset, targets, coverage counts and locations. No stylesheet is transformed.

Each at-rule falls into one of four groups in `at_rules.mbt`: groups whose rules are checked, blocks of real properties, blocks of descriptors that are read past, and statements. An import is a statement, so its file is never opened. The report counts imports to keep that gap visible in a passing result.

## How the baseline affects a build

For Safari 15.6, the `.card` rule in [candidate.css](../examples/candidate.css) uses `subgrid`, which requires Safari 16 in the bundled data. The same declaration can produce two different build decisions depending on the previous release.

| Previous release | Report for the candidate | CLI exit code |
|---|---|---|
| [base.css](../examples/base.css) | The grid used `repeat(2, 1fr)`. The `subgrid` finding is new. | 1 |
| [candidate.css](../examples/candidate.css) | The same `subgrid` finding is still visible with `new_in_candidate: false`. | 0 |

Each matching declaration in the baseline accounts for one occurrence in the candidate. If the candidate repeats the same rule twice and the baseline contains it once, the second occurrence blocks the build.

Checks use the feature ID as part of the baseline key. A switch from Grid to Flex can change the gap requirement while a length unit in that same declaration remains unchanged. Selector and nesting findings use the reserved property labels `@selector` and `@nesting` and consume their own occurrences. Their keys include the full rule path, independent of declarations inside the block. Report coverage counters measure declarations only.

The default check includes all groups. Detailed analysis combines enclosing feature queries for each target using three-valued logic. False conditions exclude findings from the active report. Unknown conditions keep findings active.
