// Deterministic generated ink only. No user handwriting is read.
import { readFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';
import { generateFormulaInk, generateTextInk } from '../MathEditor/synthetic-formula.mjs';

const root = join(dirname(fileURLToPath(import.meta.url)), '../MathEditor/vendor');
const text = (await WebAssembly.instantiate(await readFile(join(root, 'cursive-text.wasm')), {})).instance.exports;
const math = (await WebAssembly.instantiate(await readFile(join(root, 'cursive-formula.wasm')), {})).instance.exports;
const words = ['bonjour', 'minimum', 'maximum', 'maman', 'mouvement', 'addition', 'écriture', 'bonjour tout le monde', '1234567890', 'mathematiques'];
const formulas = ['x^2+1', '\\frac{3}{\\sqrt{1-x}}', '(x+y)^2', '\\sum_{i=1}^{n} x_i', '\\sqrt{1+x}', 'y=2x+4', '\\frac{1}{1+x}', '|x|'];
const samples = [
  ...words.map((value, i) => ({ id: `text-${i}`, strokes: generateTextInk(text, value) })),
  ...formulas.map((value, i) => ({ id: `formula-${i}`, strokes: generateFormulaInk(math, value) })),
];
process.stdout.write(JSON.stringify(samples));
