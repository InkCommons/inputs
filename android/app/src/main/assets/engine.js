// Internal WebAssembly bridge. The native Kotlin view owns all user interaction.
import { getRuling, pxPerMmForXHeight, rulingGeometry, rulingGroups } from './rulings.mjs';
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
    paperGeometry(id, width, height) {
      const ruling = getRuling(id);
      if (!ruling || !(width > 0) || !(height > 0)) return null;
      const scale = pxPerMmForXHeight(ruling, Math.max(8, height * 0.34));
      const anchor = ruling.zones ? ruling.zones.baseline : ruling.cells ? (ruling.cells.y ?? 0) + ruling.cells.height : 0;
      const geometry = rulingGeometry(ruling, { x: 0, y: 0, width: width / scale, height: height / scale }, {
        theme: 'dark', origin: { y: (height * 0.67 - anchor * scale) / scale }, margin: false,
      });
      return { scale, ...geometry };
    },
    submit(strokes, revision) {
      if (!ready || busy) return false;
      busy = true;
      worker.postMessage({ type: 'read', strokes, revision });
      return true;
    },
  };
})();
