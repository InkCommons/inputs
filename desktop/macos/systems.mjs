import { loadFormulaReader } from './model.js';
export * from './model.js';

const root = '<math xmlns="http://www.w3.org/1998/Math/MathML">';

export async function readFormulaSystem(strokes) {
  const { readSystem } = await import('./system-rows.mjs');
  const rows = await readSystem({
    recognize: async (...args) => (await loadFormulaReader(false, true)).recognize(...args),
    recognizePage: async (...args) => (await loadFormulaReader(false, true)).recognizePage(...args),
  }, strokes);
  if (!Array.isArray(rows) || rows.length < 2 || rows.length > 6) return null;
  const equations = [];
  const markup = [];
  for (const { latex, mathml, unassigned } of rows) {
    if (unassigned?.length || typeof latex !== 'string' || !/^[^=]+=[^=]+$/.test(latex)) return null;
    if (typeof mathml !== 'string' || !mathml.startsWith(root) || !mathml.endsWith('</math>')) return null;
    equations.push(latex);
    markup.push(`<mtr><mtd>${mathml.slice(root.length, -7)}</mtd></mtr>`);
  }
  return {
    latex: `\\begin{cases}${equations.join(' \\\\ ')}\\end{cases}`,
    mathml: `${root}<mrow><mo stretchy="true">{</mo><mtable>${markup.join('')}</mtable></mrow></math>`,
  };
}
