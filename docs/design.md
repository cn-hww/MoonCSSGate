# MoonCSSGate first release

The release boundary is a source-located check of selected declaration features in flat CSS. The core consumes text and explicit browser targets, and the CLI supplies files, reports findings and sets a CI exit status.

1. A design-system team builds two releases. CI compares the stylesheets with Safari 15.6 and Chrome 117. A new subgrid declaration blocks the release, while an identical existing finding remains visible and does not block it.
2. A team adding the gate to a legacy site checks the current artifact without a baseline. It reviews all reported occurrences, then starts passing the last released stylesheet as the baseline for subsequent PRs.
3. A MoonBit build tool calls `check` on emitted CSS before packaging. It presents `Finding` locations in its existing build report and treats `GateError` as an incomplete check.

The minimal public API comprises `Target`, `check`, `Finding`, `Report`, `Report::passes` and `GateError`. Reports include dataset identity, declared targets, coverage counts and exact failing witnesses. Unsupported structure or malformed input produces a diagnostic rather than a partial verdict. No stylesheet is transformed.

The README example is the offline acceptance workflow. Evaluators can verify old/new browser boundaries, duplicate baseline witnesses, error recovery, JSON round trips and deterministic output without a private service.

Planned extensions are nested conditional contexts, a validated import format for a larger compatibility dataset, and context-aware reporting for guarded features. Each needs explicit semantics and acceptance fixtures before it becomes part of the gate.
