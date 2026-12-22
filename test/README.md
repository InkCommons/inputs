# Prototype checks

Run `node test/paper-geometry.mjs`, `node test/sheet-navigation.mjs` and `node test/mixed-reading.mjs` from the repository root. They use the actual geometry and partition functions without loading a recognition model.

`node test/input-types.cjs` checks input-type routing with stub readers. `node test/mixed-smoke.cjs` requires Playwright, Chromium and network access to the published recognizers; it verifies a generated word and fraction, and rejects an incomplete stroke partition. It does not use user handwriting.

Run `node test/eraser.mjs` for stroke hit testing. With Playwright and Chromium, run `node test/eraser-browser.cjs` and `node test/web-controls.cjs` for tool changes, gesture undo, mobile layout, suggestion rendering and routing across all six modes. Both use a stub reader.

For an offline check of the actual worker, run `node test/web-reader-smoke.cjs /path/to/recognition/demo [capture.png]`. Supply the demo modules, Wasm and unpacked preview weights under the demo's `model/` directory, preserving relative paths. Playwright serves these files from disk and rejects unexpected requests. The check uses synthetic ink and can save the Formula view. Results depend on the supplied reader and weights.

`node test/mathml-sanitize.cjs` checks the MathML allowlist in Chromium, including rejection of scripting and foreign markup.

`node test/sheet-advance-browser.cjs` additionally requires Playwright and its Chromium browser to be installed in the local development environment and resolvable by Node. It serves only the local prototype over loopback, stubs the recognition worker and uses synthetic pointer strokes. The test checks the pause, cancellation on a new stroke, bounded movement, rejection of a whole gesture started during stabilization, and precedence of manual navigation; it does not collect or transmit handwriting.
