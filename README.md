# MoonCSSGate

Check selectors, layout, color, form sizing and text wrapping in shipped CSS against explicit desktop browser versions. Run the gate on its own or compare a candidate build with a baseline to block newly introduced findings.

## Quick start

### GitHub Actions

After the build, run `node _build/js/debug/build/cmd/check/check.js --files examples/styles.tsv --github chrome:100`. Use repository-relative paths for clickable annotations. The sample emits a notice for the existing headline risk and exits 0. Try `examples/fallback.css --github chrome:100` instead of the manifest arguments to emit a new error on line 3 and exit 1. Input errors exit 2. This mode uses detailed analysis and emits one annotation per active feature and target, followed by totals. Use JSON mode to retain all evidence as an artifact.

### Multiple stylesheets

To compare multiple files after building the CLI, run `node _build/js/debug/build/cmd/check/check.js --files examples/styles.tsv chrome:100`. Each UTF-8 manifest line contains a candidate path and optionally one tab followed by its baseline path. Paths are relative to the working directory or absolute. Use trusted manifests only. Empty lines and lines starting with `#` are ignored. Supply 1–128 unique candidate paths by exact spelling. Use `--summary` after the manifest for totals only.

Batch mode always applies detailed analysis. Each file consumes only its own baseline and keeps its own line numbers. Moving a risk to a new file can fail the build. Errors abort the entire comparison with exit 2. Library callers supply decoded contents to `Catalog::analyze_files` and receive ordered files and a combined summary.

### Single stylesheet

Install MoonBit and Node.js. From the checkout, run:

```sh
moon update
moon build --target js cmd/check
node _build/js/debug/build/cmd/check/check.js examples/candidate.css --baseline examples/base.css safari:15.6 chrome:117
```

The command prints a JSON report and exits **1**. It points to the `grid-template-columns: subgrid` declaration on line 2 and reports Safari 16 as the minimum version. Substituting `safari:16` exits **0**. Exit **2** means the input could not be analyzed. The example is a responsive-grid component written for this project using real browser compatibility data.

The verifier runs offline after toolchain and dependency setup. For a local library consumer, use `import { "cn-hww/mooncssgate" @gate }` in a package with this module available.

```moonbit
let css = ".cards { grid-template-columns: subgrid }"
let report = @gate.check(css, [@gate.Target::parse("safari:16")])
assert_true(report.passes())
```

`check(candidate, targets, baseline?)` returns a typed `Report` or raises `GateError`. `Report::passes()` applies the new-finding policy. The report can be encoded with `@json.to_json(report)` and decoded with `@json.from_json`.

## Inspect one CSS value

Use `parse_value` to inspect a declaration value before emitting CSS. Pass the value alone, without a terminating semicolon. The same reader drives keyword and subgrid checks in `check`.

```moonbit
let v = @gate.parse_value("clamp(1rem, 4vw, 60px) !important")
assert_true(v.parts is [Call("clamp", [[Dimension("1", "rem")], _, _])])
assert_true(v.important)
```

`CssValue.source` keeps the exact input. The parts omit comments and whitespace, decode identifier escapes, preserve number spelling, and group function arguments at their own comma depth. An empty fallback in `var(--gap,)` stays present. Only a final top-level `!important` sets the priority flag. This API checks structure, leaving property-specific validity and variable resolution to the caller.

Grid checks recognize the explicit `subgrid` keyword, named lines and name repeats such as `subgrid [start] repeat(2, [item])`. A string, variable fallback or unrelated dimension containing similar text does not count as the keyword.

## Share browser targets with CI

Commit a browser target file alongside your build configuration. Run the gate on your built CSS and point the baseline at the CSS from the last release. The example uses two stylesheets checked into this repository.

```sh
node _build/js/debug/build/cmd/check/check.js examples/container-query.css --baseline examples/headline.css --targets examples/browser-targets.txt
```

Use a UTF-8 file with one `browser:version` entry per line. LF and CRLF are accepted. Surrounding whitespace, blank lines and lines starting with `#` after trimming are ignored. The file accepts 1 to 16 targets and up to 16,384 UTF-16 code units after decoding. Place `--targets FILE` after the optional baseline and use it in place of inline targets. Reports preserve the file order, and the same browser and version validation applies to both input forms.

Use `Target::parse` to validate one exact pair in a build tool. The CLI reports the file and physical line for malformed entries, unsupported browsers, invalid versions and duplicate pairs. For example, `chrome:x` on the third line produces `targets.txt:3: Expected a numeric browser version such as 15.6` and exits 2.

## Test a release policy with a local catalog

The bundled thresholds remain the default. A team may require a later browser release for a feature. In [thresholds.txt](examples/thresholds.txt), the sample policy requires Safari 16.1 for column subgrids. This is a local requirement. The bundled browser data still records 16.

```sh
node _build/js/debug/build/cmd/check/check.js examples/escaped.css --baseline examples/base.css safari:16
node _build/js/debug/build/cmd/check/check.js examples/escaped.css --baseline examples/base.css --catalog examples/thresholds.txt safari:16
node _build/js/debug/build/cmd/check/check.js examples/escaped.css --baseline examples/base.css --catalog examples/thresholds.txt safari:16.1
```

The commands exit 0, 1 and 0. The second reports the escaped grid declaration on line 4, with `dataset` set to `gallery-policy-v1`. The catalog applies to both stylesheets. Place `--catalog FILE` after any baseline and before inline targets or `--targets FILE`.

Use UTF-8 with LF or CRLF and at most 65,536 decoded UTF-16 units. Blank lines and whole lines starting with `#` after trimming are ignored. Separate fields with spaces or tabs.

- Start with `dataset NAME`. Use 1–128 ASCII letters, digits or characters from `_-.@/`. Give each policy revision a distinct name.
- Write one or more rows of `FEATURE CHROME FIREFOX SAFARI`. Use a dotted version or the literal `unavailable` in each browser column. Each row replaces all three thresholds. Omitted features retain their bundled data.
- Unknown or repeated IDs, extra fields, invalid versions and overrides using the bundled dataset name produce an input error. The CLI prints the path and line, then exits 2. Catalog files cannot introduce new CSS syntax or rules.

In MoonBit, use `Catalog::bundled().features()` for the sorted list of IDs. Load a policy with `Catalog::parse(text)`, run `catalog.check(css, targets)` or query `catalog.support(feature, target)`. Results distinguish `Supported(minimum)`, `Requires(minimum)`, `Unavailable` and `Unknown` (unrecognized feature). `catalog.to_text()` writes sorted overrides without comments. The bundled catalog serializes to its reserved header alone. Overrides are relative to the bundled data, so pin the module version alongside the policy.

## Coverage and limits

### Conditional analysis

Place `--analyze` immediately after the candidate filename or use `Catalog::analyze`. The regular command still scans all groups. Detailed mode returns an active `report`, an `excluded` list for findings behind false conditions and an `uncertain` subset of active findings. Only the active report controls the exit code.

Run `node _build/js/debug/build/cmd/check/check.js examples/guard.css --analyze safari:15.6`. The subgrid query is false and the command exits 0. Omit the flag to see the unconditional finding and exit 1. Conditions use bundled syntax thresholds even with local release policies. The evaluator handles exact catalogued keyword pairs, parentheses, not, and, or and nested groups. Other operands such as selector queries remain unknown.

### Fallback evidence

Run `node _build/js/debug/build/cmd/check/check.js examples/fallback.css --analyze chrome:100`. The report links the unsupported color to the earlier hex value on line 2. The exit code remains 1. A fallback is evidence for review and never clears a finding.

### Review changes against a baseline

For compact JSON use `node _build/js/debug/build/cmd/check/check.js examples/current.css --summary --baseline examples/previous.css chrome:100`. This returns one retained and one resolved risk. The equivalent library call is `analysis.summary()`. Groups follow first observation by target and feature. Active risk count is introduced plus retained. Uncertain and fallback counts can overlap those risks. Excluded and resolved counts never block the build.

Run `node _build/js/debug/build/cmd/check/check.js examples/current.css --analyze --baseline examples/previous.css chrome:100`. The headline retains its existing risk despite keyword case changes. The removed subgrid risk appears in `resolved` at its original location. No new risk means exit 0.

Use `analysis.introduced()` and `analysis.retained()` to split active findings by `new_in_candidate`. Each baseline occurrence matches once, earliest first. Unmatched active baseline findings appear in `resolved` in source order. A changed declaration can produce both a removal and an introduction. Removal describes the comparison only and does not prove browser compatibility.

Detailed comparison decodes escapes and folds ASCII case and spacing in keyword-only display, overflow, subgrid, container-type, field-sizing, white-space and text-wrap forms. Priority and scope still matter. Named grid lines, functions and other complex values keep the regular exact comparison.

The reader considers earlier declarations of the same property in the same block with matching importance. It recognizes selected basic color literals, single display keywords and overflow keywords. It checks tracked thresholds per target. It does not infer fallback safety across selectors, through variables or from shorthand expansion.

### Selector checks

The gate detects `:has()`, `:is()`, `:where()`, selector lists in `:not()`, filtered `:nth-child()` and `:nth-last-child()`, plus `:focus-visible`, `:focus-within`, `:user-valid` and `:user-invalid`. It checks nested pseudo-classes and selector lists syntactically, without evaluating forgiving list behavior or matching a DOM. A condition such as `@supports selector(...)` is outside these checks.

Selector findings use `property: "@selector"`, the pseudo-class name in `value` and the first matching colon's location. Each feature counts once per rule and target. Only declarations contribute to the coverage counters. A rule can therefore block a build even when both counters are zero. Try `examples/selectors.css firefox:120` to see the `:has` finding, then Firefox 121 to pass.

### Native CSS nesting

Nested rules keep the full parent path, including groups, without expanding selector lists. The scanner accepts `&`, leading combinators, implicit descendants, type-first selectors and supported group blocks within style rules. Each nested block emits a separate compatibility check with `property: "@nesting"`. Its location points to the nested header. The child selector and its declarations can produce additional findings.

| Nested syntax | Catalog ID | Chrome | Firefox | Safari |
|---|---|---:|---:|---:|
| `&:hover`, `.child`, `> a`, nested group | `css.selectors.nesting.basic` | 112 | 117 | 16.5 |
| Type-first rule such as `a:hover` | `css.selectors.nesting` | 120 | 117 | 17.2 |

```sh
node _build/js/debug/build/cmd/check/check.js examples/nesting.css chrome:119
node _build/js/debug/build/cmd/check/check.js examples/nesting.css chrome:120
```

Chrome 119 gets one finding for the type-first rule on line 6. Chrome 120 passes. The scanner keeps the original nesting structure for baseline comparisons. It does not compute specificity or model the cascade of interleaved declarations. Group and style ancestors share a limit of 32. The sum of scoped selector lengths across blocks is limited to 8,000,000 UTF-16 units per stylesheet.

### Color functions

The reader checks `lab`, `lch`, `oklab`, `oklch`, `color`, `hwb`, `color-mix` and `light-dark`. A leading `from` in a supported relative color function (including `rgb` and `hsl`) selects its separate relative syntax threshold. Calls inside gradients, custom properties and variable fallbacks count as syntax present in the source. The checker does not evaluate colors, channels or which fallback will run. It ignores quoted text and URL payloads.

Try `examples/colors.css safari:16`. The gradient uses `color-mix`, which requires Safari 16.2 in the pinned data. The nested `oklch` color already passes. Each distinct feature is reported once per declaration and target, in outer-to-inner order.

### Layout and sizing

Layout checks cover `display` values grid, inline-grid, flex, inline-flex and flow-root plus two-keyword outer/inner pairs. The display threshold describes the syntax alone. Within each rule the last highest-priority `display` determines whether `gap`, `row-gap` and `column-gap` receive Grid or Flex thresholds. A variable or a display in a separate rule cannot establish this context. Switching contexts can make an unchanged gap a new risk.

The reader also checks `inline-size`, `block-size`, the inline/block shorthands of margin, padding and inset, dynamic/small/large viewport units, container units, `vi`, `vb`, `lh`, `rlh`, `ic`, `cap`, `rcap`, `rch`, `rex` and `ric`. Values in math functions and variable fallbacks are included. Run `examples/layout.css safari:14` to see the Flex gap, logical spacing and viewport unit findings. Safari 16 passes.

### Declaration thresholds

| Rule | Chrome | Firefox | Safari |
|---|---:|---:|---:|
| `grid-template-columns: subgrid` | 117 | 71 | 16 |
| `grid-template-rows: subgrid` | 117 | 71 | 16 |
| `container-type: inline-size` | 105 | 110 | 16 |
| `container-type: size` | 105 | 110 | 16 |
| `container-type: scroll-state` | 133 | Unavailable in dataset | Unavailable in dataset |
| `aspect-ratio` (property availability) | 88 | 89 | 15 |
| `field-sizing: content / fixed` | 123 | Unavailable in dataset | 26.2 |
| `overflow` with two keywords | 68 | 61 | 13.1 |
| `clip` in `overflow`, `overflow-x` or `overflow-y` | 90 | 81 | 16 |
| `text-wrap: balance` | 114 | 121 | 17.5 |
| `text-wrap: pretty` | 117 | Unavailable in dataset | 26 |
| `text-wrap-style: balance` | 130 | 124 | 17.5 |
| `text-wrap-style: pretty` | 130 | Unavailable in dataset | 26 |
| `white-space: break-spaces` | 76 | 69 | 13.1 |
| `white-space: collapse / preserve / preserve-breaks / wrap` | 114 | 124 | 18 |
| `white-space-collapse: break-spaces / collapse / preserve / preserve-breaks` | 114 | 124 | 17.4 |
| `white-space: preserve-spaces` and `white-space-collapse: preserve-spaces` | Unavailable in dataset | 124 | Unavailable in dataset |

The two-keyword `overflow` check accepts pairs drawn from `visible`, `hidden`, `clip`, `scroll` and `auto`. Run the Node command with `examples/overflow.css safari:13 safari:15.6 safari:16`. Line 3 counts once toward coverage. Safari 13 gets two findings for the pair syntax and `clip`, Safari 15.6 gets only the `clip` finding, and Safari 16 passes both. The fallback on line 2 does not suppress findings.

Try a textarea that grows with its contents. The following command exits 1 and reports line 6 for Safari. Change `safari:26.1` to `safari:26.2` to pass. The line-height units in the same example pass on both targets.

```sh
node _build/js/debug/build/cmd/check/check.js examples/composer.css safari:26.1 chrome:123
```

Text wrapping checks cover the single-keyword forms listed above, including optional `!important`. Run the Node command with `examples/headline.css safari:17.4` to see a minimum version of 17.5. Safari 17.5 and 17.10 pass this example.

Whitespace checks cover the listed single keywords, with slashes in the table separating alternatives. Run the Node command with `examples/whitespace.css safari:17.4` to see the shorthand finding on line 7. The longhand on line 3 passes for that target. The legacy `pre-line` fallback and multi-keyword shorthand forms are outside these checks.

Run the same Node command with `examples/container.css chrome:132 firefox:145` to see independent findings for a combined container declaration. The size and scroll-state modes are checked in either order. A combined declaration counts once toward coverage and can emit multiple findings. Where the pinned MDN dataset records no browser support, `supported_since` is `"unavailable"`.

Input is UTF-8 CSS with qualified rules and up to 32 nested `@media`, `@supports`, `@container`, and named `@layer` groups. Layer names use unescaped ASCII identifiers and may contain dots. Ordering statements such as `@layer reset, components;` are validated as lists of names and contain no declarations to check.

The gate scans every group independent of viewport or cascade. Findings inside groups include the full syntactic path in `selector`, for example `@layer components { @media (min-width: 48em) { .headline } }`. Matching uses that path, including case-sensitive layer names. A dotted name and the equivalent nested layer syntax are tracked as different paths. Try `examples/layers.css --baseline examples/headline.css safari:17.4` with the Node command to see a new finding for a declaration that moved into a group.

Feature query conditions are captured as nonempty, balanced text. The gate scans declarations independently of whether the query would evaluate to true. Run the Node command with `examples/feature-query.css safari:15.6` to see the scoped finding, or with `safari:16` to pass.

Container queries use the same structural checks. The full prelude, including any container name, is part of the reported path. Run the Node command with `examples/container-query.css safari:17.4` to find `text-wrap: balance` inside the named query, or with `safari:17.5` to pass.

Custom properties may use unescaped non-ASCII names and values with colons, such as `--色: red` and `--clock: 12:30`. These count toward total declarations without resolving variables. A semicolon ends a custom value at top level. An extra top-level colon in a regular value still triggers a missing-semicolon diagnostic. Declaration values accept quoted URLs and raw URLs such as `url(icons/user@2x.png)`. Quote paths containing whitespace or parentheses.

The scanner decodes simple escapes and one to six hex digits in property and at-rule names. For example, `.sm\:card { \67 rid-template-columns: subgrid }` identifies the grid property while preserving the selector spelling for baseline comparisons. Locations count source characters, including any space or newline consumed by a hex escape. Invalid scalar escapes and dangling backslashes in identifiers produce a diagnostic. Use quoted URLs for paths containing escapes.

The scanner recognizes comments, strings and balanced functions/brackets. It rejects anonymous layers, other at-rules such as `@import`, brace-valued declarations and malformed structure. Full CSS grammar, browser support for the group rule itself, general condition evaluation, cascade simulation, runtime variables, mobile browsers and vendor-specific syntax are outside the analysis scope. Detailed modes infer a subset of feature queries and report local fallback evidence. Coverage counts give the number of checked declarations and the total scanned. A pass covers only the listed checks.

The report's one-based locations use Unicode scalar columns after CSS newline normalization. Input is capped at 1,000,000 UTF-16 units per stylesheet, nesting within components at 64, and the target list at 16. The CLI reads files in full before applying the decoded size limit. Versions have one to four components of one to five decimal digits each. The major version must be positive. Missing trailing components compare as zero. The report keeps the version spelling from the target and the threshold from the dataset.

Baseline matching consumes occurrences one-to-one by feature, scoped selector, case-normalized property and trimmed value. In selectors and query conditions, a comment by itself introduces no whitespace. For example, `.a/**/.b` matches a baseline of `.a.b`, while `.a /**/.b` matches `.a .b`. The scanner retains an empty `/**/` where removing a comment could join tokens. Quoted text stays literal. Declaration values use spaces for comments. Other formatting changes can still produce new findings. Reports follow source order, then target order within each check site.

The CI matrix executes the core on Wasm, Wasm-GC, JavaScript and native. The Node command above is the documented CI entry point. See [design](docs/design.md) and [data provenance](docs/provenance.md).
