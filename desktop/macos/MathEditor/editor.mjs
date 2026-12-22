import { MathfieldElement } from './vendor/mathlive.min.mjs';
import { sanitizeMathML } from './mathml-sanitize.mjs';
import { generateFormulaInk } from './synthetic-formula.mjs';
MathfieldElement.fontsDirectory = './vendor/fonts';
MathfieldElement.soundsDirectory = null;
const field = document.querySelector('#formula');
const source = document.querySelector('#latex-source');
const showSource = document.querySelector('#show-source');
let returnMode = 'suggestions';
let lastKeyboardInset = -1;
let sourceScrollBefore = null;
let sourceAutoScroll = null;
function revealSourceIfNeeded() {
  if (source.hidden) return;
  const bottom = source.getBoundingClientRect().bottom;
  const actionsTop = document.querySelector('.buttons').getBoundingClientRect().top;
  const overlap = bottom - actionsTop + 8;
  if (overlap > 0) {
    if (sourceScrollBefore === null) sourceScrollBefore = window.scrollY;
    window.scrollBy(0, overlap);
    sourceAutoScroll = window.scrollY;
  }
}
function updateKeyboardInset() {
  const keyboard = window.mathVirtualKeyboard;
  const rect = keyboard?.boundingRect;
  const inset = keyboard?.visible && rect && Number.isFinite(rect.top)
    ? Math.max(0, Math.min(window.innerHeight, window.innerHeight - rect.top)) : 0;
  const rounded = Math.round(inset);
  if (rounded === lastKeyboardInset) return;
  lastKeyboardInset = rounded;
  document.documentElement.style.setProperty('--math-keyboard-inset', `${rounded}px`);
  revealSourceIfNeeded();
}
window.mathVirtualKeyboard?.addEventListener('geometrychange', updateKeyboardInset);
window.addEventListener('resize', updateKeyboardInset);
field.mathVirtualKeyboardPolicy = 'manual';
window.setFormula = (value, mode = 'suggestions') => {
  returnMode = mode;
  field.value = value;
  source.value = field.value;
  field.focus();
  window.mathVirtualKeyboard?.show();
  requestAnimationFrame(updateKeyboardInset);
};
showSource.addEventListener('change', () => {
  const restore = !showSource.checked && sourceScrollBefore !== null && sourceAutoScroll !== null && Math.abs(window.scrollY - sourceAutoScroll) < 1;
  source.hidden = !showSource.checked;
  if (showSource.checked) revealSourceIfNeeded();
  else {
    if (restore) window.scrollTo(0, sourceScrollBefore);
    sourceScrollBefore = null; sourceAutoScroll = null;
  }
});
field.addEventListener('input', () => { source.value = field.value; });
document.querySelectorAll('.symbols button').forEach(button => {
  button.addEventListener('click', () => {
    field.executeCommand(['insert', button.dataset.latex]);
    source.value = field.value;
  });
});
source.addEventListener('input', () => {
  field.value = source.value;
  document.querySelector('#status').textContent = field.errors.length ? 'The LaTeX contains syntax errors.' : '';
});
window.editorError = () => { document.querySelector('#status').textContent = 'The formula cannot be returned: the session may have changed or the handwriting may not fit. You can select and copy it.'; };
window.keyboardReady = ready => {
  const status = document.querySelector('#keyboard-status');
  const message = ready
    ? 'Physical keyboard ready.'
    : 'Keyboard not focused; keys may reach the document.';
  if (status.textContent !== message) status.textContent = message;
};
window.focusFormulaForKeyboard = () => {
  field.focus();
  return document.activeElement === field;
};
document.querySelector('#physical-keyboard').addEventListener('click', () => window.webkit.messageHandlers.editor.postMessage({ action: 'keyboard' }));
document.querySelector('#copy').addEventListener('click', () => window.webkit.messageHandlers.editor.postMessage({ action: 'copy', latex: source.value }));
document.addEventListener('focusin', () => window.webkit.messageHandlers.editor.postMessage({ action: 'focus' }));
document.addEventListener('focusout', () => window.webkit.messageHandlers.editor.postMessage({ action: 'focus' }));
document.querySelector('#cancel').addEventListener('click', () => window.webkit.messageHandlers.editor.postMessage({ action: 'cancel' }));
document.querySelector('#apply').addEventListener('click', async () => {
  if (field.errors.length) {
    document.querySelector('#status').textContent = 'Correct the LaTeX syntax before returning the formula.';
    return;
  }
  const fragment = field.getValue('math-ml');
  const mathml = sanitizeMathML(`<math xmlns="http://www.w3.org/1998/Math/MathML">${fragment}</math>`);
  const latex = source.value;
  let strokes = null;
  if (returnMode === 'ink') {
    try {
      const response = await fetch('./vendor/cursive-formula.wasm');
      if (!response.ok) throw new Error('Handwriting generator is unavailable.');
      const { instance } = await WebAssembly.instantiate(await response.arrayBuffer(), {});
      strokes = generateFormulaInk(instance.exports, latex);
    } catch (error) {
      document.querySelector('#status').textContent = error.message || 'Formula drawing failed.';
      return;
    }
  }
  if (source.value !== latex) {
    document.querySelector('#status').textContent = 'The formula changed while drawing; choose Use formula again.';
    return;
  }
  window.webkit.messageHandlers.editor.postMessage({ action: 'apply', latex, mathml, strokes });
});
window.webkit.messageHandlers.editor.postMessage({ action: 'ready' });
