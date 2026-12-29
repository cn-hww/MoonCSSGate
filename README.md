# MoonCSSGate

[![verify](https://github.com/cn-hww/MoonCSSGate/actions/workflows/verify.yml/badge.svg)](https://github.com/cn-hww/MoonCSSGate/actions/workflows/verify.yml)

MoonCSSGate stops a release when its CSS needs a newer browser than you support. Give it the stylesheet you ship and exact desktop versions of Chrome, Firefox or Safari. It reports each unsupported feature with its line, column and the first version that supports it. Compare with the last release to block only new problems.

It is written in MoonBit, works as a command or a library, and runs offline once built.

## Install

You need [MoonBit](https://www.moonbitlang.com/download/) 1.0.0-rc3 or later and Node.js.

```sh
git clone https://github.com/cn-hww/MoonCSSGate.git
cd MoonCSSGate
moon update
moon build --target js cmd/check
```

The command is now at `_build/js/debug/build/cmd/check/check.js`.

## Try it

[shipped.css](examples/shipped.css) has an import, a web font, a rule and an animation. Check it for Chrome 107:

```sh
node _build/js/debug/build/cmd/check/check.js examples/shipped.css --github chrome:107
```

```text
::error file=examples/shipped.css,line=11,col=3::css.types.length.viewport_percentage_units_dynamic on chrome 107 (requires 108)
::error file=examples/shipped.css,line=16,col=20::css.types.color.oklch on chrome 107 (requires 111)
CSS risks: 2 new, 0 retained, 0 resolved, 0 excluded
::notice::Imported stylesheets not checked: 1
```

The exit code is 1. With `chrome:111` it is 0. Leave out `--github` to get a JSON report.

| Exit code | Meaning |
|---:|---|
| 0 | No new findings |
| 1 | At least one new finding |
| 2 | The input could not be read or parsed |

## Compare with the last release

```sh
node _build/js/debug/build/cmd/check/check.js examples/candidate.css --baseline examples/base.css safari:15.6 chrome:117
```

This exits 1 because the new `subgrid` declaration needs Safari 16. A finding that is also in the baseline is still reported, with `new_in_candidate: false`, but does not fail the build.

The comparison covers findings, not fallbacks. If the last release had `color: #b14` before `color: oklch(...)` and the new one drops the hex line, the finding is not new and the build passes, although older browsers lose the color. Review removed fallbacks yourself.

## Use it in CI

Keep the browser list in a file, and list several stylesheets in a manifest:

```sh
node _build/js/debug/build/cmd/check/check.js --files examples/styles.tsv --github --targets examples/browser-targets.txt
```

`--github` prints GitHub Actions annotations, so each finding appears at its file and line. This example finds nothing newer than the listed browsers and exits 0. See the [command guide](docs/usage.md) for file formats, summaries, feature queries and stricter version policies.

## Use it as a library

```sh
moon add cn-hww/mooncssgate
```

Import it in `moon.pkg`:

```moonbit
import {
  "cn-hww/mooncssgate" @gate,
}
```

```moonbit
let css = ".cards { grid-template-columns: subgrid }"
let report = @gate.check(css, [@gate.Target::parse("safari:16")])
assert_true(report.passes())
```

`check` returns a typed `Report` or raises `GateError`. Encode it with `@json.to_json(report)`. `Catalog::analyze` adds fallback and feature query evidence, and `parse_value` reads a single CSS value.

## What it checks

- **Selectors:** `:has()`, `:is()`, `:where()`, `:focus-visible`, `:user-valid` and others, plus native nesting
- **Layout:** subgrid, Grid and Flex gaps, two-value `display`, container types, `aspect-ratio`, `overflow: clip`, logical properties
- **Values:** `oklch()`, `color-mix()`, `light-dark()`, relative colors, dynamic viewport, container and font-relative units
- **Text and forms:** `text-wrap`, `white-space`, `field-sizing`

Version data comes from MDN browser-compat-data v7.3.0. The [coverage guide](docs/coverage.md) has the version tables and the exact limits.

A pass covers these checks only. Imported files are counted, not opened, so check each one separately. Mobile browsers, the cascade and variable values are out of scope.

## Development

```sh
moon check --target all --deny-warn
moon test --target js
```

CI runs the tests on Wasm, Wasm-GC, JavaScript and native, on Linux, macOS and Windows. See the [design notes](docs/design.md) and [data sources](docs/provenance.md).

MIT licensed. The browser data is CC0-1.0.
