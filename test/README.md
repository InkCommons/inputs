# Prototype checks

Run `node test/paper-geometry.mjs`, `node test/sheet-navigation.mjs` and `node test/mixed-reading.mjs` from the repository root. They use the actual geometry and partition functions without loading a recognition model.

`node test/input-types.cjs` checks input-type routing with stub readers. `node test/mixed-smoke.cjs` requires Playwright, Chromium and network access to the published recognizers; it verifies a generated word and fraction, and rejects an incomplete stroke partition. It does not use user handwriting.

`node test/mathml-sanitize.cjs` checks the MathML allowlist in Chromium, including rejection of scripting and foreign markup.

The following checks exercise the bundled macOS editor and handwriting generators with synthetic inputs. The browser checks require Playwright and Chromium, use loopback only and reject external requests. They simulate the native bridge and do not require a macOS input session.

```sh
node test/math-editor-browser.cjs
node test/ink-paste-browser.cjs
node test/synthetic-formula.cjs desktop/macos/MathEditor/vendor/cursive-formula.wasm desktop/macos/MathEditor/vendor/cursive-text.wasm
```

`node test/sheet-advance-browser.cjs` additionally requires Playwright and its Chromium browser to be installed in the local development environment and resolvable by Node. It serves only the local prototype over loopback, stubs the recognition worker and uses synthetic pointer strokes. The test checks the pause, cancellation on a new stroke, bounded movement, rejection of a whole gesture started during stabilization, and precedence of manual navigation; it does not collect or transmit handwriting.
