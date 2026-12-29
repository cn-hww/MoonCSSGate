# Provenance

Native nesting follows [CSS Nesting Level 1](https://www.w3.org/TR/css-nesting-1/). The [nesting support record](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/selectors/nesting.json) distinguishes early support from type-first rule support in Chrome and Safari. The local ID `css.selectors.nesting.basic` uses the earlier thresholds for other nested headers. Firefox has the same threshold for both.

The built-in catalog groups the records below by feature ID. The local override example is a synthetic release policy authored for this repository. Its Safari 16.1 requirement does not describe the browser's first implementation.

The value reader uses the [CSS Syntax numeric token rules](https://www.w3.org/TR/css-syntax-3/#consume-a-numeric-token) and [component value model](https://www.w3.org/TR/css-syntax-3/#consume-a-component-value). Subgrid line patterns follow [CSS Grid Level 2](https://www.w3.org/TR/css-grid-2/#typedef-name-repeat).

Identifier and escape handling follows [CSS Syntax Level 3](https://www.w3.org/TR/css-syntax-3/#consume-an-escaped-code-point). Escapes for zero, surrogates and out-of-range numbers become U+FFFD. Property names reject them, because baseline comparison uses the decoded name.

The declaration scanner, gate, command, tests and sample stylesheets were written for this repository under MIT. The sample demonstrates the standard subgrid layout pattern described by [MDN](https://developer.mozilla.org/en-US/docs/Web/CSS/Guides/Grid_layout/Subgrid). It does not copy MDN page code.

The threshold rows are manually selected from MDN browser-compat-data v7.3.0, licensed [CC0-1.0](https://github.com/mdn/browser-compat-data/blob/v7.3.0/LICENSE). The gate uses the unprefixed desktop Chrome, Firefox and Safari version-added records:

- [Color functions and relative syntax](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/types/color.json)
- [Selector data](https://github.com/mdn/browser-compat-data/tree/v7.3.0/css/selectors) for has, is, where, focus-visible, focus-within, user-valid, user-invalid, not.selector_list and the of_syntax records for nth-child and nth-last-child. Earlier prefixed aliases are excluded.
- [Length units](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/types/length.json), [display](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/display.json), [gap](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/gap.json), [row-gap](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/row-gap.json) and [column-gap](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/column-gap.json). The Firefox 20 flex threshold covers initial syntax support. Multi-line flex support came later.
- [Logical property records](https://github.com/mdn/browser-compat-data/tree/v7.3.0/css/properties) for the inline and block variants of margin, padding, inset and size. Each feature maps to the JSON file named after its CSS property.

- [grid-template-columns.subgrid](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/grid-template-columns.json)
- [grid-template-rows.subgrid](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/grid-template-rows.json)
- [container-type inline-size, size and scroll-state](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/container-type.json)
- [aspect-ratio](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/aspect-ratio.json)
- [field-sizing content and fixed](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/field-sizing.json)
- [overflow multiple_keywords and clip](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/overflow.json), [overflow-x clip](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/overflow-x.json) and [overflow-y clip](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/overflow-y.json). Firefox thresholds use the standard spelling, excluding the earlier vendor alias.
- [text-wrap balance and pretty](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/text-wrap.json)
- [text-wrap-style balance and pretty](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/text-wrap-style.json)
- [white-space keyword records](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/white-space.json)
- [white-space-collapse keyword records](https://github.com/mdn/browser-compat-data/blob/v7.3.0/css/properties/white-space-collapse.json)

The CLI depends on [moonbitlang/x 0.5.5](https://mooncakes.io/docs/moonbitlang/x@0.5.5), Apache-2.0, for file input. The core uses the MoonBit standard library.

The responsive example and media-group tests were authored for this project. Group structure follows the [W3C CSS Conditional Rules specification](https://www.w3.org/TR/css-conditional-3/#at-media).

The layer example and tests were authored for this project. Named block and ordering statement structure follows the [W3C CSS Cascade Layers specification](https://www.w3.org/TR/css-cascade-5/#layering).

The feature query example and tests were authored for this project. The block structure follows [W3C CSS Conditional Rules](https://www.w3.org/TR/css-conditional-3/#at-supports).

The container query example and tests follow the block structure in the [CSS Conditional Rules Level 5 editor’s draft](https://drafts.csswg.org/css-conditional-5/#container-rule).

The annotation formatter follows the [GitHub Actions workflow command syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-commands). The formatter, regression tests and example manifest were written for this project under its MIT license. No external implementation or fixtures are bundled for this feature.

Keyframe, page and import handling follows [CSS Animations](https://www.w3.org/TR/css-animations-1/#keyframes), [CSS Paged Media](https://www.w3.org/TR/css-page-3/#margin-at-rules) and [CSS Cascade](https://www.w3.org/TR/css-cascade-5/#at-import). The shipped stylesheet example was written for this project.

Scanner regressions were written for this project using the rules for [CSS comments](https://www.w3.org/TR/css-syntax-3/#consume-comments), [descendant combinators](https://www.w3.org/TR/selectors-4/#descendant-combinators), [custom properties](https://www.w3.org/TR/css-variables-1/#defining-variables) and [URL tokens](https://www.w3.org/TR/css-syntax-3/#consume-url-token). The scanner implements the subset documented in the README.
