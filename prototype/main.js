import { automaticScrollTarget } from './sheet-navigation.mjs';
import { eraseStrokes } from './eraser.mjs';

// A standalone copy of the prototype can still display literal LaTeX.
const { sanitizeMathML } = await import('../android/app/src/main/assets/mathml-sanitize.mjs')
  .catch(() => ({ sanitizeMathML: () => null }));

const sheet = document.querySelector('#sheet');
const canvas = document.querySelector('#ink');
const context = canvas.getContext('2d');
const status = document.querySelector('#status');
const read = document.querySelector('#read');
const inputMode = document.querySelector('#input-mode');
const text = document.querySelector('#text');
const alternatives = document.querySelector('#alternatives');
const suggestionSize = document.querySelector('#suggestion-size');
const renderMath = document.querySelector('#render-math');
let currentMath = new Map();
function clearAlternatives() {
  alternatives.replaceChildren();
  currentMath.clear();
  alternatives.inert = false;
  alternatives.scrollLeft = 0;
}
function markAlternativesStale() {
  // Removing the strip during a gesture would move the sheet under the pen.
  if (alternatives.childElementCount) alternatives.inert = true;
}
let candidateDrag = null, suppressCandidateClick = false;
alternatives.addEventListener('pointerdown', event => {
  if (event.pointerType === 'mouse' && event.button === 0) candidateDrag = { x: event.clientX, y: event.clientY, scroll: alternatives.scrollLeft, dragging: false };
});
window.addEventListener('pointermove', event => {
  if (!candidateDrag || event.pointerType !== 'mouse') return;
  const dx = event.clientX - candidateDrag.x, dy = event.clientY - candidateDrag.y;
  if (Math.abs(dx) > 5 && Math.abs(dx) > Math.abs(dy)) candidateDrag.dragging = true;
  if (candidateDrag.dragging) { alternatives.scrollLeft = candidateDrag.scroll - dx; event.preventDefault(); }
});
window.addEventListener('pointerup', () => {
  if (candidateDrag?.dragging) { suppressCandidateClick = true; setTimeout(() => { suppressCandidateClick = false; }, 0); }
  candidateDrag = null;
});
window.addEventListener('pointercancel', () => { candidateDrag = null; });
alternatives.addEventListener('click', event => { if (suppressCandidateClick) { event.preventDefault(); event.stopImmediatePropagation(); } }, true);
alternatives.addEventListener('dragstart', event => event.preventDefault());
const autoAdvance = document.querySelector('#auto');
const autoPreview = document.querySelector('#preview-auto');
const spaceAfterWord = document.querySelector('#space-after-word');
const eraserOneShot = document.querySelector('#eraser-one-shot');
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
let erasing = false;
let erasePoint = null;
let beforeErase = null;
const erasures = [];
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
  if (typeof saved.eraserOneShot === 'boolean') eraserOneShot.checked = saved.eraserOneShot;
  if ([...inputMode.options].some(option => option.value === saved.mode)) inputMode.value = saved.mode;
  if (typeof saved.renderMath === 'boolean') renderMath.checked = saved.renderMath;
  if ([...suggestionSize.options].some(option => option.value === saved.size)) suggestionSize.value = saved.size;
  if (['800', '1200', '2000', '3000'].includes(saved.delay)) previewDelay.value = saved.delay;
} catch { /* Settings are optional when browser storage is unavailable. */ }
function saveSettings() {
  try {
    localStorage.setItem('inkcommons.inputs.preferences.v1', JSON.stringify({
      mode: inputMode.value, size: suggestionSize.value, renderMath: renderMath.checked,
      advance: autoAdvance.checked, preview: autoPreview.checked, spaceAfterWord: spaceAfterWord.checked,
      eraserOneShot: eraserOneShot.checked, delay: previewDelay.value
    }));
  } catch { /* Keep the current session usable. */ }
}
alternatives.dataset.size = suggestionSize.value;
suggestionSize.onchange = () => {
  alternatives.dataset.size = suggestionSize.value;
  saveSettings();
};
renderMath.onchange = () => {
  for (const button of alternatives.children) displayReading(button, button.dataset.reading);
  saveSettings();
};
inputMode.onchange = () => {
  revision++;
  clearAlternatives();
  if (!textWasEdited) text.value = '';
  cancelAutomaticAdvance();
  saveSettings();
  if (ready) showStatus(strokes.length ? 'Mode changed. Recognize again.' : 'Model ready.');
  schedulePreview();
};
document.querySelector('#settings-open').onclick = () => { cancelAutomaticAdvance(); settings.hidden = false; };
document.querySelector('#settings-close').onclick = () => { settings.hidden = true; };
for (const control of [autoAdvance, autoPreview, spaceAfterWord, eraserOneShot, previewDelay]) control.addEventListener('change', () => { if (!autoAdvance.checked) cancelAutomaticAdvance(); saveSettings(); schedulePreview(); });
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
function setRead() {
  inputMode.disabled = active !== null;
  read.disabled = !ready || busy || active !== null || strokes.length === 0;
}
window.inkcommonsReadText = () => lastResultRevision === revision && !busy && active === null ? text.value : '';
function cancelPreview() { clearTimeout(previewTimer); previewTimer = null; }
function startRead() {
  if (!ready || busy || active !== null || strokes.length === 0) return;
  cancelPreview(); errorRevision = -1; busy = true; requestedTextRevision = textRevision;
  showStatus('Recognizing…'); setRead();
  worker.postMessage({ type: 'read', strokes, revision, outputType: inputMode.value });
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
    const prose = ['auto', 'text'].includes(inputMode.value);
    return { state: 'ready', revision, text: text.value, appendSpace: prose && spaceAfterWord.checked && singleWord };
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
function eraseTo(next) {
  const previous = erasePoint || next;
  const count = Math.max(1, Math.ceil(Math.hypot(next.x - previous.x, next.y - previous.y) / 6));
  for (let i = 0; i <= count; i++) {
    const t = i / count;
    const remaining = eraseStrokes(strokes, previous.x + (next.x - previous.x) * t, previous.y + (next.y - previous.y) * t);
    if (remaining.length !== strokes.length) { strokes = remaining; revision++; }
  }
  erasePoint = next; render(); setRead();
}
const eraserButton = document.querySelector('#eraser');
const penButton = document.querySelector('#pen');
const eraserMenu = document.querySelector('#eraser-menu');
let eraserHoldTimer = null, eraserHoldOrigin = null, suppressEraserClick = false;
function closeEraserMenu() { eraserMenu.hidden = true; eraserButton.setAttribute('aria-expanded', 'false'); }
function chooseEraserMode(oneShot) {
  if (active !== null) return;
  eraserOneShot.checked = oneShot; saveSettings(); closeEraserMenu(); setEraser(true);
}
document.querySelector('#eraser-once').onclick = () => chooseEraserMode(true);
document.querySelector('#eraser-persistent').onclick = () => chooseEraserMode(false);
eraserButton.addEventListener('pointerdown', event => {
  if (event.button !== 0 || active !== null) return;
  suppressEraserClick = false;
  eraserHoldOrigin = { x: event.clientX, y: event.clientY };
  eraserHoldTimer = setTimeout(() => {
    eraserHoldTimer = null; suppressEraserClick = true;
    const rect = eraserButton.getBoundingClientRect();
    eraserMenu.style.left = `${Math.max(4, Math.min(rect.left, window.innerWidth - 260))}px`;
    eraserMenu.style.top = `${Math.max(4, rect.top - 56)}px`;
    eraserMenu.hidden = false; eraserButton.setAttribute('aria-expanded', 'true');
  }, 550);
});
eraserButton.addEventListener('pointermove', event => {
  if (eraserHoldOrigin && Math.hypot(event.clientX - eraserHoldOrigin.x, event.clientY - eraserHoldOrigin.y) > 12) {
    clearTimeout(eraserHoldTimer); eraserHoldTimer = null;
  }
});
for (const name of ['pointerup', 'pointercancel', 'pointerleave']) eraserButton.addEventListener(name, () => { clearTimeout(eraserHoldTimer); eraserHoldTimer = null; });
eraserButton.addEventListener('contextmenu', event => event.preventDefault());
document.addEventListener('pointerdown', event => { if (!eraserMenu.hidden && !eraserMenu.contains(event.target) && event.target !== eraserButton) closeEraserMenu(); });
function setEraser(enabled) {
  erasing = enabled;
  eraserButton.setAttribute('aria-pressed', String(erasing));
  penButton.setAttribute('aria-pressed', String(!erasing));
  canvas.style.cursor = erasing ? 'crosshair' : '';
}
penButton.onclick = () => { if (active === null) { closeEraserMenu(); setEraser(false); } };
eraserButton.onclick = () => {
  if (active !== null) return;
  if (suppressEraserClick) { suppressEraserClick = false; return; }
  closeEraserMenu();
  setEraser(!erasing);
};
canvas.addEventListener('pointerdown', event => {
  if (active !== null || event.button !== 0) return;
  if (settling) { event.preventDefault(); return; }
  event.preventDefault(); cancelPreview(); cancelAutomaticAdvance(); active = event.pointerId; canvas.setPointerCapture(active);
  if (lastResultRevision === revision) showStatus('Ink changed. Recognize again.');
  markAlternativesStale();
  if (erasing) { beforeErase = strokes; revision++; erasePoint = null; eraseTo(point(event)); return; }
  strokes.push([point(event)]); revision++; render(); setRead();
});
canvas.addEventListener('pointermove', event => {
  if (event.pointerId !== active) return;
  const samples = event.getCoalescedEvents?.() || [];
  if (erasing) { for (const sample of samples.length ? samples : [event]) eraseTo(point(sample)); return; }
  for (const sample of samples.length ? samples : [event]) strokes.at(-1).push(point(sample));
  render();
});
function end(event) {
  if (event.pointerId !== active) return;
  const last = point(event);
  if (erasing) {
    if (event.type === 'pointerup') {
      eraseTo(last);
      if (beforeErase.length > strokes.length) {
        erasures.push({ remaining: strokes.length, before: beforeErase });
        if (erasures.length > 128) erasures.shift();
      }
      if (eraserOneShot.checked) setEraser(false);
    } else {
      strokes = beforeErase;
      render();
    }
    active = null; beforeErase = null; erasePoint = null;
    if (!strokes.length) clearAlternatives();
    setRead(); schedulePreview(); return;
  }
  if (event.type === 'pointerup') strokes.at(-1).push(last);
  else strokes.pop();
  active = null; revision++; render(); setRead();
  if (event.type === 'pointerup') scheduleAutomaticAdvance(last.x);
  schedulePreview();
}
canvas.addEventListener('pointerup', end);
canvas.addEventListener('pointercancel', end);
canvas.addEventListener('lostpointercapture', end);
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
  if (active !== null) return;
  if (erasures.at(-1)?.remaining === strokes.length) strokes = erasures.pop().before;
  else if (strokes.length) strokes.pop();
  else return;
  revision++;
  if (strokes.length) markAlternativesStale();
  else clearAlternatives();
  showStatus('Ink changed. Recognize again.'); render(); setRead(); schedulePreview();
};
document.querySelector('#clear').onclick = () => {
  cancelAutomaticAdvance();
  if (active !== null) return;
  cancelSettling();
  cancelPreview(); strokes = []; erasures.length = 0; revision++; clearAlternatives(); width = PAGE * 2;
  if (ready) showStatus('Ink cleared.');
  resize(); sheet.scrollLeft = 0; setRead();
};
function displayReading(button, candidate) {
  button.textContent = candidate;
  if (!renderMath.checked) return;
  const parts = inputMode.value === 'formula' ? ['', candidate, ''] : candidate.split('$');
  if (parts.length !== 3) return;
  const safe = sanitizeMathML(currentMath.get(parts[1]));
  if (!safe) return;
  const math = new DOMParser().parseFromString(safe, 'application/xml').documentElement;
  button.replaceChildren(parts[0], document.importNode(math, true), parts[2]);
  button.setAttribute('aria-label', candidate);
}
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
      clearAlternatives();
      currentMath = new Map((data.mathmls ?? []).map(item => [item.latex, item.mathml]));
      for (const [index, candidate] of [...new Set(candidates)].slice(0, 16).entries()) {
        const button = document.createElement(inIme ? 'a' : 'button');
        button.dataset.reading = candidate;
        displayReading(button, candidate);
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
