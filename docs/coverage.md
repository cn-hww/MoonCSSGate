# Coverage and limits

The gate checks the features listed here and nothing else. Run the examples with `node _build/js/debug/build/cmd/check/check.js` from the repository root. Data sources are in [provenance](provenance.md).

## At-rules

| At-rule | Treatment |
|---|---|
| `@media`, `@supports`, `@container`, named `@layer`, `@starting-style` | Rules inside are checked |
| `@keyframes`, `@-webkit-keyframes`, `@-moz-keyframes` | Declarations in each step are checked |
| `@page` with margin boxes, `@position-try` | Declarations are checked |
| `@font-face`, `@property`, `@counter-style`, `@font-feature-values`, `@font-palette-values`, `@color-profile`, `@view-transition` | Structure is read, descriptors are not checked or counted |
| `@viewport`, `@-ms-viewport`, `@-ms-keyframes`, `@-o-keyframes`, `@-moz-document` | Same, because the rule targets other or old browsers |
| `@charset`, `@namespace` | Read and skipped, top level only |
| `@import` | Counted in `imports`, top level only. The imported file is not opened |
| Anonymous `@layer`, `@scope` and anything else | Exit code 2 |

Browser support for the at-rule itself is not checked. Chrome 100 lacks `@container`, for example, but only the declarations inside it are compared with your targets.

Findings in an animation or page box carry the full path, for example `@keyframes reveal { to }` or `@page :first { @top-right }`. Renaming an animation makes its findings new. Run `examples/shipped.css chrome:107` to see a finding inside a keyframe step.

`imports` appears in the report and in the summary. An import never fails the build, so add each imported file to the manifest. Version 0.1.0 refused stylesheets with imports and wrote no count. The library reads its saved reports and summaries with `imports` set to 0.

## Declaration thresholds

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

Run the same Node command with `examples/container.css chrome:132 firefox:145` to see independent findings for a combined container declaration. The size and scroll-state modes are checked in either order. A combined declaration counts once toward coverage and can emit multiple findings. The type in the shorthand `container: NAME / TYPE` is checked the same way and reported with `property: "container"`. Where the pinned MDN dataset records no browser support, `supported_since` is `"unavailable"`.

## Selectors

The gate detects `:has()`, `:is()`, `:where()`, selector lists in `:not()`, filtered `:nth-child()` and `:nth-last-child()`, plus `:focus-visible`, `:focus-within`, `:user-valid` and `:user-invalid`. It checks nested pseudo-classes and selector lists syntactically, without evaluating forgiving list behavior or matching a DOM. A condition such as `@supports selector(...)` is outside these checks.

Selector findings use `property: "@selector"`, the pseudo-class name in `value` and the first matching colon's location. Each feature counts once per rule and target. Only declarations contribute to the coverage counters. A rule can therefore block a build even when both counters are zero. Try `examples/selectors.css firefox:120` to see the `:has` finding, then Firefox 121 to pass.

## Native CSS nesting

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

## Color functions

The reader checks `lab`, `lch`, `oklab`, `oklch`, `color`, `hwb`, `color-mix` and `light-dark`. A leading `from` in a supported relative color function (including `rgb` and `hsl`, also when written `rgba` or `hsla`) selects its separate relative syntax threshold. Calls inside gradients, custom properties and variable fallbacks count as syntax present in the source. The checker does not evaluate colors, channels or which fallback will run. It ignores quoted text and URL payloads.

Try `examples/colors.css safari:16`. The gradient uses `color-mix`, which requires Safari 16.2 in the pinned data. The nested `oklch` color already passes. Each distinct feature is reported once per declaration and target, in outer-to-inner order.

## Layout and sizing

Layout checks cover `display` values grid, inline-grid, flex, inline-flex and flow-root plus two-keyword outer/inner pairs. The display threshold describes the syntax alone. Within each rule the last highest-priority `display` determines whether `gap`, `row-gap` and `column-gap` receive Grid or Flex thresholds. A variable or a display in a separate rule cannot establish this context. Switching contexts can make an unchanged gap a new risk.

The reader also checks `inline-size`, `block-size`, the inline/block shorthands of margin, padding and inset, dynamic/small/large viewport units, container units, `vi`, `vb`, `lh`, `rlh`, `ic`, `cap`, `rcap`, `rch`, `rex` and `ric`. Values in math functions and variable fallbacks are included. Run `examples/layout.css safari:14` to see the Flex gap, logical spacing and viewport unit findings. Safari 16 passes.

## How the scanner reads CSS

Input is UTF-8 CSS with style rules and up to 32 nested groups. One byte order mark at the start of the file is ignored. Layer names use unescaped ASCII identifiers and may contain dots. Ordering statements such as `@layer reset, components;` are validated as lists of names and contain no declarations to check.

The gate scans every group independent of viewport or cascade. Findings inside groups include the full syntactic path in `selector`, for example `@layer components { @media (min-width: 48em) { .headline } }`. Matching uses that path, including case-sensitive layer names. A dotted name and the equivalent nested layer syntax are tracked as different paths. Try `examples/layers.css --baseline examples/headline.css safari:17.4` with the Node command to see a new finding for a declaration that moved into a group.

Feature query conditions are captured as nonempty, balanced text. The gate scans declarations independently of whether the query would evaluate to true. Run the Node command with `examples/feature-query.css safari:15.6` to see the scoped finding, or with `safari:16` to pass.

Container queries use the same structural checks. The full prelude, including any container name, is part of the reported path. Run the Node command with `examples/container-query.css safari:17.4` to find `text-wrap: balance` inside the named query, or with `safari:17.5` to pass.

Custom properties may use unescaped non-ASCII names and values with colons, such as `--色: red` and `--clock: 12:30`. These count toward total declarations without resolving variables. A semicolon ends a custom value at top level. An extra top-level colon in a regular value still triggers a missing-semicolon diagnostic. Declaration values accept quoted URLs and raw URLs such as `url(icons/user@2x.png)`. Quote paths containing whitespace or parentheses.

The scanner decodes simple escapes and one to six hex digits in property and at-rule names. For example, `.sm\:card { \67 rid-template-columns: subgrid }` identifies the grid property while preserving the selector spelling for baseline comparisons. Locations count source characters, including any space or newline consumed by a hex escape. An escape for zero, a surrogate or a number beyond Unicode reads as U+FFFD, as CSS specifies, so stylesheets with old Internet Explorer hacks such as `width: 7ch\0` can be checked. In a property name such an escape produces a diagnostic. So does a backslash before a line break or the end of the file, except inside quotes. Use quoted URLs for paths containing escapes.

The scanner recognizes comments, strings and balanced functions/brackets. It rejects anonymous layers, `@scope`, unknown at-rules, brace-valued declarations and malformed structure. Full CSS grammar, browser support for the group rule itself, general condition evaluation, cascade simulation, runtime variables, mobile browsers and vendor-specific syntax are outside the analysis scope. Detailed modes infer a subset of feature queries and report local fallback evidence. Coverage counts give the number of checked declarations and the total scanned. A pass covers only the listed checks.

Two old Internet Explorer forms are accepted. `filter: progid:...` and `-ms-filter: progid:...` are read as ordinary declarations without checks. Browsers drop declarations with a star prefix such as `*zoom: 1`, so the scanner drops them too and leaves them out of the counts.

The report's one-based locations use Unicode scalar columns after CSS newline normalization. Input is capped at 1,000,000 UTF-16 units per stylesheet, nesting within components at 64, and the target list at 16. The CLI reads files in full before applying the decoded size limit. Versions have one to four components of one to five decimal digits each. The major version must be positive. Missing trailing components compare as zero. The report keeps the version spelling from the target and the threshold from the dataset.

Baseline matching consumes occurrences one-to-one by feature, scoped selector, case-normalized property and trimmed value. In selectors and query conditions, a comment by itself introduces no whitespace. For example, `.a/**/.b` matches a baseline of `.a.b`, while `.a /**/.b` matches `.a .b`. The scanner retains an empty `/**/` where removing a comment could join tokens. Quoted text stays literal. Declaration values use spaces for comments. Other formatting changes can still produce new findings. Reports follow source order, then target order within each check site.
