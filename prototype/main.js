import { automaticScrollTarget } from './sheet-navigation.mjs';

const sheet = document.querySelector('#sheet');
const canvas = document.querySelector('#ink');
const context = canvas.getContext('2d');
const status = document.querySelector('#status');
const read = document.querySelector('#read');
const text = document.querySelector('#text');
const alternatives = document.querySelector('#alternatives');
const autoAdvance = document.querySelector('#auto');
const autoPreview = document.querySelector('#preview-auto');
const spaceAfterWord = document.querySelector('#space-after-word');
const previewDelay = document.querySelector('#preview-delay');
const settings = document.querySelector('#settings');
const params = new URLSearchParams(location.search);
const inIme = params.has('ime');
if (inIme) document.body.classList.add('ime');
if (params.get('ime') === 'landscape') document.body.classList.add('ime-landscape');
const HEIGHT = inIme ? (params.get('ime') === 'landscape' ? 150 : 170) : 260;
const PAGE = 900;
const MAX_WIDTH = 6000;
let width = PAGE * 2;
let strokes = [];
let active = null;
let revision = 0;
let textRevision = 0;
let requestedTextRevision = 0;
let lastResultRevision = -1;
let errorRevision = -1;
let previewTimer = null;
let advanceTimer = null;
let settleTimer = null;
let settling = false;
let textWasEdited = false;
let ready = false;
let busy = false;
let noticeTimer = null;
function showStatus(message, success = true) {
  status.textContent = message;
  status.classList.toggle('success', success);
  clearTimeout(noticeTimer);
  if (!success && inIme) noticeTimer = setTimeout(() => status.classList.add('success'), 5000);
}
try {
  const saved = JSON.parse(localStorage.getItem('inkcommons.inputs.preferences.v1') || '{}');
  if (typeof saved.advance === 'boolean') autoAdvance.checked = saved.advance;
  if (typeof saved.preview === 'boolean') autoPreview.checked = saved.preview;
  if (typeof saved.spaceAfterWord === 'boolean') spaceAfterWord.checked = saved.spaceAfterWord;
  if (['800', '1200', '2000', '3000'].includes(saved.delay)) previewDelay.value = saved.delay;
} catch { /* Settings are optional when browser storage is unavailable. */ }
function saveSettings() {
  try { localStorage.setItem('inkcommons.inputs.preferences.v1', JSON.stringify({ advance: autoAdvance.checked, preview: autoPreview.checked, spaceAfterWord: spaceAfterWord.checked, delay: previewDelay.value })); } catch { /* Keep the current session usable. */ }
}
document.querySelector('#settings-open').onclick = () => { cancelAutomaticAdvance(); settings.hidden = false; };
document.querySelector('#settings-close').onclick = () => { settings.hidden = true; };
for (const control of [autoAdvance, autoPreview, spaceAfterWord, previewDelay]) control.addEventListener('change', () => { if (!autoAdvance.checked) cancelAutomaticAdvance(); saveSettings(); schedulePreview(); });
text.addEventListener('input', () => { textRevision++; textWasEdited = true; });

function render() {
  context.clearRect(0, 0, canvas.width, canvas.height);
  context.strokeStyle = '#697fa6';
  context.lineWidth = 1;
  for (const [y, dashed] of [[HEIGHT * 0.33, true], [HEIGHT * 0.67, false]]) {
    context.setLineDash(dashed ? [8, 8] : []);
    context.beginPath(); context.moveTo(0, y); context.lineTo(width, y); context.stroke();
  }
  context.setLineDash([]);
  context.strokeStyle = '#f5eee4'; context.lineWidth = 3.5;
  context.lineCap = 'round'; context.lineJoin = 'round';
  for (const stroke of strokes) {
    if (!stroke.length) continue;
    context.beginPath(); context.moveTo(stroke[0].x, stroke[0].y);
    let moved = false;
    for (const point of stroke.slice(1)) {
      context.lineTo(point.x, point.y);
      moved ||= point.x !== stroke[0].x || point.y !== stroke[0].y;
    }
    context.stroke();
    // A stationary pointer-down/up is still a dot; a zero-length path may
    // render nothing even with round caps. Keep the captured points unchanged.
    if (!moved) {
      context.beginPath();
      context.arc(stroke[0].x, stroke[0].y, context.lineWidth / 2, 0, Math.PI * 2);
      context.fillStyle = context.strokeStyle;
      context.fill();
    }
  }
}
function resize() {
  const scale = Math.min(window.devicePixelRatio || 1, 2);
  canvas.width = Math.round(width * scale); canvas.height = Math.round(HEIGHT * scale);
  canvas.style.width = `${width}px`; canvas.style.height = `${HEIGHT}px`;
  context.setTransform(scale, 0, 0, scale, 0, 0);
  render();
}
function setRead() { read.disabled = !ready || busy || active !== null || strokes.length === 0; }
window.inkcommonsReadText = () => lastResultRevision === revision && !busy && active === null ? text.value : '';
function cancelPreview() { clearTimeout(previewTimer); previewTimer = null; }
function startRead() {
  if (!ready || busy || active !== null || strokes.length === 0) return;
  cancelPreview(); errorRevision = -1; busy = true; requestedTextRevision = textRevision;
  showStatus('Recognizing…'); setRead();
  worker.postMessage({ type: 'read', strokes, revision });
}
function schedulePreview() {
  cancelPreview();
  if ((!inIme && textWasEdited) || !autoPreview.checked || !ready || busy || active !== null || strokes.length === 0 || lastResultRevision === revision || errorRevision === revision) return;
  previewTimer = setTimeout(startRead, Number(previewDelay.value));
}
window.inkcommonsInsertState = () => {
  if (!ready) return { state: 'unavailable', revision };
  if (active !== null) return { state: 'drawing', revision };
  if (strokes.length === 0) return { state: 'empty', revision };
  if (!busy && lastResultRevision === revision) {
    const singleWord = /^[\p{L}\p{M}\p{N}]+(?:['’\-][\p{L}\p{M}\p{N}]+)*$/u.test(text.value);
    return { state: 'ready', revision, text: text.value, appendSpace: spaceAfterWord.checked && singleWord };
  }
  if (!busy && errorRevision === revision) return { state: 'error', revision };
  if (!busy) startRead();
  return { state: 'pending', revision };
};
function point(event) {
  const rect = canvas.getBoundingClientRect();
  return { x: event.clientX - rect.left, y: event.clientY - rect.top, t: event.timeStamp,
    ...(event.pointerType === 'pen' ? { pressure: event.pressure } : {}) };
}
canvas.addEventListener('pointerdown', event => {
  if (active !== null || event.button !== 0) return;
  if (settling) { event.preventDefault(); return; }
  event.preventDefault(); cancelPreview(); cancelAutomaticAdvance(); active = event.pointerId; canvas.setPointerCapture(active);
  if (lastResultRevision === revision) showStatus('Ink changed. Recognize again.');
  alternatives.replaceChildren();
  strokes.push([point(event)]); revision++; render(); setRead();
});
canvas.addEventListener('pointermove', event => {
  if (event.pointerId !== active) return;
  const samples = event.getCoalescedEvents?.() || [];
  for (const sample of samples.length ? samples : [event]) strokes.at(-1).push(point(sample));
  render();
});
function end(event) {
  if (event.pointerId !== active) return;
  const last = point(event);
  if (event.type === 'pointerup') strokes.at(-1).push(last);
  if (event.type === 'pointercancel') strokes.pop();
  active = null; revision++; render(); setRead();
  if (event.type === 'pointerup') scheduleAutomaticAdvance(last.x);
  schedulePreview();
}
canvas.addEventListener('pointerup', end);
canvas.addEventListener('pointercancel', end);
canvas.addEventListener('lostpointercapture', event => {
  if (event.pointerId !== active) return;
  strokes.pop(); active = null; revision++; render(); setRead(); schedulePreview();
});
document.querySelector('#back').onclick = () => {
  cancelAutomaticAdvance();
  if (active !== null) return;
  scrollToPosition(Math.max(0, sheet.scrollLeft - sheet.clientWidth * .75));
};
function advance() {
  cancelAutomaticAdvance();
  if (active !== null) return;
  const next = sheet.scrollLeft + sheet.clientWidth * .75;
  scrollToPosition(next);
}
function cancelAutomaticAdvance() { clearTimeout(advanceTimer); advanceTimer = null; }
function scheduleAutomaticAdvance(x) {
  cancelAutomaticAdvance();
  if (!autoAdvance.checked) return;
  const oldScroll = sheet.scrollLeft, oldWidth = sheet.clientWidth, oldRevision = revision;
  const target = automaticScrollTarget(x, oldScroll, oldWidth);
  if (target === null) return;
  advanceTimer = setTimeout(() => {
    advanceTimer = null;
    if (autoAdvance.checked && active === null && revision === oldRevision && sheet.scrollLeft === oldScroll && sheet.clientWidth === oldWidth) scrollToPosition(target);
  }, 1000);
}
function cancelSettling() {
  clearTimeout(settleTimer); settleTimer = null; settling = false;
  sheet.classList.remove('settling'); sheet.removeAttribute('aria-busy');
  if (status.textContent === 'Sheet moved — wait briefly') showStatus('');
}
function startSettling() {
  cancelSettling(); settling = true;
  sheet.classList.add('settling'); sheet.setAttribute('aria-busy', 'true');
  showStatus('Sheet moved — wait briefly', false);
  settleTimer = setTimeout(cancelSettling, 700);
}
document.addEventListener('visibilitychange', () => { if (document.hidden) { cancelAutomaticAdvance(); cancelSettling(); } });
function scrollToPosition(next) {
  if (next + sheet.clientWidth > width && width < MAX_WIDTH) {
    width = Math.min(MAX_WIDTH, Math.max(width + PAGE, Math.ceil(next + sheet.clientWidth)));
    resize();
  }
  if (next > sheet.scrollLeft && sheet.scrollLeft >= width - sheet.clientWidth - 1) {
    showStatus('End of the sheet. Recognize and insert this part before continuing.', false);
    return;
  }
  const previous = sheet.scrollLeft;
  sheet.scrollLeft = Math.max(0, Math.min(next, width - sheet.clientWidth));
  if (Math.abs(sheet.scrollLeft - previous) > 0.5) startSettling();
}
document.querySelector('#forward').onclick = advance;
document.querySelector('#undo').onclick = () => {
  cancelAutomaticAdvance();
  if (active !== null || strokes.length === 0) return;
  strokes.pop(); revision++; alternatives.replaceChildren();
  showStatus('Ink changed. Recognize again.'); render(); setRead(); schedulePreview();
};
document.querySelector('#clear').onclick = () => {
  cancelAutomaticAdvance();
  if (active !== null) return;
  cancelSettling();
  cancelPreview(); strokes = []; revision++; alternatives.replaceChildren(); width = PAGE * 2;
  if (ready) showStatus('Ink cleared.');
  resize(); sheet.scrollLeft = 0; setRead();
};
const worker = new Worker('./worker.js', { type: 'module' });
worker.onmessage = ({ data }) => {
  if (data.type === 'ready') { ready = true; read.textContent = 'Recognize'; showStatus('Model ready.'); schedulePreview(); }
  if (data.type === 'error') showStatus(data.message, false);
  if (data.type === 'result' || data.type === 'failure') {
    busy = false;
    if (data.revision !== revision) showStatus('The ink changed. Read it again.');
    else if (data.type === 'failure') { errorRevision = revision; showStatus(`Recognition failed: ${data.message}`, false); }
    else if (textRevision !== requestedTextRevision) showStatus('Text was edited during recognition. Your changes were kept.', false);
    else {
      const candidates = Array.isArray(data.candidates) ? data.candidates.filter(candidate => typeof candidate === 'string' && candidate.length > 0) : [];
      text.value = candidates[0] ?? ''; textWasEdited = false; lastResultRevision = revision;
      alternatives.replaceChildren();
      for (const [index, candidate] of [...new Set(candidates)].slice(0, 4).entries()) {
        const button = document.createElement(inIme ? 'a' : 'button');
        button.textContent = candidate;
        if (inIme) {
          button.href = 'https://inputs.inkcommons.invalid/__insert';
          button.setAttribute('aria-label', `Insert ${candidate}`);
          button.classList.toggle('recommended', index === 0);
        } else {
          button.type = 'button';
          button.setAttribute('aria-pressed', String(index === 0));
        }
        button.onclick = event => {
          if (lastResultRevision !== revision || busy || active !== null) {
            event.preventDefault();
            showStatus('The ink changed. Read it again.', false);
            return;
          }
          text.value = candidate; textRevision++;
          for (const item of alternatives.children) {
            if (inIme) item.classList.toggle('recommended', item === button);
            else item.setAttribute('aria-pressed', String(item === button));
          }
          showStatus(inIme ? 'Inserting selected text.' : 'Alternative selected. Check the text.', true);
        };
        alternatives.append(button);
      }
      showStatus(text.value ? 'Recognition complete. Check the text.' : 'No reading was found.', Boolean(text.value));
    }
  }
  setRead(); schedulePreview();
};
worker.onerror = () => { busy = false; ready = false; showStatus('The recognition engine could not start.', false); setRead(); };
read.onclick = () => { cancelAutomaticAdvance(); startRead(); };
document.querySelector('#copy').onclick = async () => {
  try { await navigator.clipboard.writeText(text.value); showStatus('Text copied.'); }
  catch { text.focus(); text.select(); showStatus('Select and copy the text manually.'); }
};
resize(); setRead();
