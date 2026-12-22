import { generateFormulaInk, generateTextInk } from './synthetic-formula.mjs';
let result = null;
let busy = false;
let serial = 0;
const modules = new Map();
async function api(kind) {
  if (!modules.has(kind)) {
    const path = kind === 'formula' ? './vendor/cursive-formula.wasm' : './vendor/cursive-text.wasm';
    const response = await fetch(path);
    if (!response.ok) throw new Error('Handwriting generator is unavailable.');
    modules.set(kind, (await WebAssembly.instantiate(await response.arrayBuffer(), {})).instance.exports);
  }
  return modules.get(kind);
}
window.inkPaste = {
  submit(text, kind, id) {
    if (busy || !['text', 'formula'].includes(kind)) return false;
    busy = true;
    const request = ++serial;
    (async () => {
      try {
        const engine = await api(kind);
        const strokes = kind === 'formula' ? generateFormulaInk(engine, text) : generateTextInk(engine, text);
        if (request === serial) result = { id, strokes };
      } catch (error) { if (request === serial) result = { id, error: error.message || 'Handwriting generation failed.' }; }
      finally { busy = false; }
    })();
    return true;
  },
  cancel() { serial++; result = null; },
  poll() { const value = result; result = null; return value; },
};
