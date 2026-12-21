// Internal WebAssembly bridge. The native Kotlin view owns all user interaction.
import { getRuling, pxPerMmForXHeight, rulingGeometry, rulingGroups } from './rulings.mjs';
import { sanitizeMathML } from './mathml-sanitize.mjs';
(() => {
  const worker = new Worker('./worker.js', { type: 'module' });
  let ready = false;
  let busy = false;
  let error = null;
  let result = null;
  let legacyPreferences = null;
  try { legacyPreferences = JSON.parse(localStorage.getItem('inkcommons.inputs.preferences.v1') || 'null'); } catch { /* No prior browser preferences. */ }
  worker.onmessage = ({ data }) => {
    if (data.type === 'ready') ready = true;
    if (data.type === 'error') error = data.message;
    if (data.type === 'result' || data.type === 'failure') {
      busy = false;
      if (data.type === 'result') data.mathmls = (data.mathmls || []).flatMap(({latex, mathml}) => {
        const clean = sanitizeMathML(mathml);
        return clean && typeof latex === 'string' ? [{ latex, mathml: clean }] : [];
      });
      result = data;
    }
  };
  worker.onerror = () => { busy = false; error = 'Recognition engine could not start.'; };
  window.inkEngine = {
    poll() { const output = { ready, error, result, legacyPreferences }; result = null; legacyPreferences = null; return output; },
    papers() {
      return rulingGroups().flatMap(({ region, rulings }) => rulings.map(r => ({
        id: r.id, name: r.names.en, level: r.level.en, region: region.names.en,
      })));
    },
    paperGeometry(id, width, height, guideHeight = 30, baseline = height * 0.67) {
      const ruling = getRuling(id);
      if (!ruling || !(width > 0) || !(height > 0)) return null;
      // The chosen height represents lowercase writing, not the whole sheet.
      // It changes only the guides; handwriting coordinates remain untouched.
      const target = Number.isFinite(guideHeight) ? Math.min(64, Math.max(8, guideHeight)) : 30;
      const scale = pxPerMmForXHeight(ruling, target);
      const anchor = ruling.zones ? ruling.zones.baseline : ruling.cells ? (ruling.cells.y ?? 0) + ruling.cells.height : 0;
      const geometry = rulingGeometry(ruling, { x: 0, y: 0, width: width / scale, height: height / scale }, {
        theme: 'dark', origin: { y: ((Number.isFinite(baseline) ? baseline : height * 0.67) - anchor * scale) / scale }, margin: false,
      });
      return { scale, ...geometry };
    },
    submit(strokes, revision, outputType = 'auto') {
      if (!ready || busy) return false;
      busy = true;
      worker.postMessage({ type: 'read', strokes, revision, outputType });
      return true;
    },
  };
})();
