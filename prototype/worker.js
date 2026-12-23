import { hasFractionShape, mixedReading, fractionFallback } from './mixed-reading.mjs';

let reader;
let options;
let module;
try {
  module = await import('https://inkcommons.github.io/recognition/demo/model.js');
  ({ reader, options } = await module.loadRecognizer(false, 'fr'));
  postMessage({ type: 'ready' });
} catch (error) {
  postMessage({ type: 'error', message: `Loading failed: ${error.message}` });
}
self.onmessage = async ({ data }) => {
  if (data.type !== 'read' || !reader) return;
  try {
    const type = data.outputType || 'auto';
    if (!['auto', 'text', 'number', 'alphanumeric', 'inline-math', 'formula'].includes(type)) throw new Error('Unsupported input type');
    let result;
    const mathmls = new Map();
    const remember = value => {
      for (const candidate of value?.candidates || []) {
        if (typeof candidate.latex === 'string' && typeof candidate.mathml === 'string') mathmls.set(candidate.latex, candidate.mathml);
      }
      return value;
    };
    if (type === 'formula') {
      const system = await module.readFormulaSystem?.(data.strokes).catch(() => null);
      if (system) {
        result = remember({ candidates: [system] });
      } else {
        const formulaReader = await module.loadFormulaReader(false);
        result = remember(await formulaReader.recognize(data.strokes, { maxCandidates: 16 }));
      }
    } else if (type === 'inline-math' || type === 'alphanumeric') {
      const mathReader = await module.loadMathReader(false);
      result = await mathReader.recognize(data.strokes, { outputType: type, maxCandidates: 4 });
    } else if (type === 'number') {
      result = await reader.recognize(data.strokes, { outputType: type, maxCandidates: 4 });
    } else {
      result = await reader.recognize(data.strokes, { ...options, outputType: type });
    }
    const candidates = result.candidates.map(candidate => type === 'formula' ? candidate.latex : candidate.text);
    if (type === 'auto' && hasFractionShape(data.strokes)) {
      try {
        const formulaReader = await module.loadFormulaReader(false);
        const trackedReader = { recognize: async (...args) => remember(await formulaReader.recognize(...args)) };
        let mixed = null;
        try {
          const page = await formulaReader.recognizePage(data.strokes, { maxCandidates: 1 });
          for (const region of page.math || []) remember(region.result);
          mixed = await mixedReading(data.strokes, page, reader, options, trackedReader);
        } catch { /* Try the conservative fraction partition below. */ }
        let fractionVariants = [];
        try { fractionVariants = await fractionFallback(data.strokes, reader, options, trackedReader, true) || []; }
        catch { /* Preserve any page reading and the ordinary reading. */ }
        const mixedCandidates = [...new Set([mixed, ...fractionVariants].filter(Boolean))].slice(0, 3);
        if (mixedCandidates.length) {
          const plain = candidates.filter(candidate => !mixedCandidates.includes(candidate));
          candidates.splice(0, candidates.length, ...mixedCandidates, ...plain);
        }
      } catch { /* Keep the ordinary reading when mixed recognition is unavailable. */ }
    }
    postMessage({ type: 'result', revision: data.revision, candidates: [...new Set(candidates.filter(value => typeof value === 'string' && value))].slice(0, 16), mathmls: [...mathmls].map(([latex, mathml]) => ({ latex, mathml })) });
  } catch (error) {
    postMessage({ type: 'failure', revision: data.revision, message: error.message });
  }
};
