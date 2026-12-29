# Command guide

Build the command as shown in the [README](../README.md#install). Run every example from the repository root.

```text
check (CANDIDATE.css | --files MANIFEST) [--analyze | --summary | --github]
      [--baseline BASE.css] [--catalog FILE] (BROWSER:VERSION ... | --targets FILE)
```

Keep the options in this order. The command exits 0 with no new findings, 1 with new findings and 2 when the input could not be analyzed.

## GitHub Actions

Run `node _build/js/debug/build/cmd/check/check.js --files examples/styles.tsv --github chrome:100`. Use repository-relative paths for clickable annotations. The sample emits a notice for the existing headline risk and exits 0. Try `examples/fallback.css --github chrome:100` instead of the manifest arguments to emit a new error on line 3 and exit 1. Input errors exit 2. This mode uses detailed analysis and emits one annotation per active feature and target, followed by totals. When the stylesheets contain `@import`, a notice gives the number of imported files that were not checked. Use JSON mode to retain all evidence as an artifact.

## Multiple stylesheets

To compare multiple files, run `node _build/js/debug/build/cmd/check/check.js --files examples/styles.tsv chrome:100`. A byte order mark at the start of a manifest, target file or catalog is ignored. Each UTF-8 manifest line contains a candidate path and optionally one tab followed by its baseline path. Paths are relative to the working directory or absolute. Use trusted manifests only. Empty lines and lines starting with `#` are ignored. Supply 1–128 unique candidate paths by exact spelling. Use `--summary` after the manifest for totals only.

Batch mode always applies detailed analysis. Each file consumes only its own baseline and keeps its own line numbers. Moving a risk to a new file can fail the build. Errors abort the entire comparison with exit 2. Library callers supply decoded contents to `Catalog::analyze_files` and receive ordered files and a combined summary.

## Browser target files

Commit a browser target file alongside your build configuration. Run the gate on your built CSS and point the baseline at the CSS from the last release. The example uses two stylesheets checked into this repository.

```sh
node _build/js/debug/build/cmd/check/check.js examples/container-query.css --baseline examples/headline.css --targets examples/browser-targets.txt
```

Use a UTF-8 file with one `browser:version` entry per line. LF and CRLF are accepted. Surrounding whitespace, blank lines and lines starting with `#` after trimming are ignored. The file accepts 1 to 16 targets and up to 16,384 UTF-16 code units after decoding. Place `--targets FILE` after the optional baseline and use it in place of inline targets. Reports preserve the file order, and the same browser and version validation applies to both input forms.

Use `Target::parse` to validate one exact pair in a build tool. The CLI reports the file and physical line for malformed entries, unsupported browsers, invalid versions and duplicate pairs. For example, `chrome:x` on the third line produces `targets.txt:3: Expected a numeric browser version such as 15.6` and exits 2.

## Local version policies

The bundled thresholds remain the default. A team may require a later browser release for a feature. In [thresholds.txt](../examples/thresholds.txt), the sample policy requires Safari 16.1 for column subgrids. This is a local requirement. The bundled browser data still records 16.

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

## Conditional analysis

Place `--analyze` immediately after the candidate filename or use `Catalog::analyze`. The regular command still scans all groups. Detailed mode returns an active `report`, an `excluded` list for findings behind false conditions and an `uncertain` subset of active findings. Only the active report controls the exit code.

Run `node _build/js/debug/build/cmd/check/check.js examples/guard.css --analyze safari:15.6`. The subgrid query is false and the command exits 0. Omit the flag to see the unconditional finding and exit 1. Conditions use bundled syntax thresholds even with local release policies. The evaluator handles exact catalogued keyword pairs, parentheses, not, and, or and nested groups. Other operands such as selector queries remain unknown.

## Fallback evidence

Run `node _build/js/debug/build/cmd/check/check.js examples/fallback.css --analyze chrome:100`. The report links the unsupported color to the earlier hex value on line 2. The exit code remains 1. A fallback is evidence for review and never clears a finding.

Losing a fallback is not a new finding either. With a baseline, every mode still exits 0 when the only change is that an earlier `background-color: #2563eb` was removed or edited, or that a rule under `@supports not (...)` was deleted. To look for this, run `--analyze` without a baseline on both releases and compare their `fallbacks` lists. The lists cover only the values described [below](#review-changes-against-a-baseline). For example, they leave out `height: 100vh` before `height: 100dvh`.

## Review changes against a baseline

For compact JSON use `node _build/js/debug/build/cmd/check/check.js examples/current.css --summary --baseline examples/previous.css chrome:100`. This returns one retained and one resolved risk. The equivalent library call is `analysis.summary()`. Groups follow first observation by target and feature. Active risk count is introduced plus retained. Uncertain and fallback counts can overlap those risks. Excluded and resolved counts never block the build.

Run `node _build/js/debug/build/cmd/check/check.js examples/current.css --analyze --baseline examples/previous.css chrome:100`. The headline retains its existing risk despite keyword case changes. The removed subgrid risk appears in `resolved` at its original location. No new risk means exit 0.

Use `analysis.introduced()` and `analysis.retained()` to split active findings by `new_in_candidate`. Each baseline occurrence matches once, earliest first. Unmatched active baseline findings appear in `resolved` in source order. A changed declaration can produce both a removal and an introduction. Removal describes the comparison only and does not prove browser compatibility.

Detailed comparison decodes escapes and folds ASCII case and spacing in keyword-only display, overflow, subgrid, container-type, field-sizing, white-space and text-wrap forms. Priority and scope still matter. Named grid lines, functions and other complex values keep the regular exact comparison.

The reader considers earlier declarations of the same property in the same block with matching importance. It recognizes selected basic color literals, single display keywords and overflow keywords. It checks tracked thresholds per target. It does not infer fallback safety across selectors, through variables or from shorthand expansion.

## Inspect one CSS value

Use `parse_value` to inspect a declaration value before emitting CSS. Pass the value alone, without a terminating semicolon. The same reader drives keyword and subgrid checks in `check`.

```moonbit
let v = @gate.parse_value("clamp(1rem, 4vw, 60px) !important")
assert_true(v.parts is [Call("clamp", [[Dimension("1", "rem")], _, _])])
assert_true(v.important)
```

`CssValue.source` keeps the exact input. The parts omit comments and whitespace, decode identifier escapes, preserve number spelling, and group function arguments at their own comma depth. An empty fallback in `var(--gap,)` stays present. Only a final top-level `!important` sets the priority flag. This API checks structure, leaving property-specific validity and variable resolution to the caller.

Grid checks recognize the explicit `subgrid` keyword, named lines and name repeats such as `subgrid [start] repeat(2, [item])`. A string, variable fallback or unrelated dimension containing similar text does not count as the keyword.
