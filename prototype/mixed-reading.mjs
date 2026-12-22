// A cautious, single-line mixed reading. Never omit or duplicate a stroke.
function box(strokes, ids) {
  const bounds = { left: Infinity, right: -Infinity, top: Infinity, bottom: -Infinity };
  for (const id of ids) for (const p of strokes[id] || []) {
    if (!Number.isFinite(p.x) || !Number.isFinite(p.y)) return null;
    bounds.left = Math.min(bounds.left, p.x); bounds.right = Math.max(bounds.right, p.x);
    bounds.top = Math.min(bounds.top, p.y); bounds.bottom = Math.max(bounds.bottom, p.y);
  }
  return Number.isFinite(bounds.left) ? bounds : null;
}

// Only load the structural model for a plausible stacked fraction.
export function hasFractionShape(strokes) {
  if (!Array.isArray(strokes) || strokes.length > 256) return false;
  const boxes = strokes.map((_, i) => box(strokes, [i]));
  if (boxes.some(b => !b)) return false;
  return boxes.some((bar, i) => {
    const width = bar.right - bar.left, height = bar.bottom - bar.top;
    if (strokes[i].length < 2 || width < 15 || width < 5 * Math.max(height, 1)) return false;
    const overlaps = b => (b.left + b.right) / 2 >= bar.left && (b.left + b.right) / 2 <= bar.right;
    const middle = (bar.top + bar.bottom) / 2;
    return boxes.some((b, j) => j !== i && overlaps(b) && (b.top + b.bottom) / 2 < middle - 2)
      && boxes.some((b, j) => j !== i && overlaps(b) && (b.top + b.bottom) / 2 > middle + 2);
  });
}

// Without surrounding prose, require a single fraction rooted at the actual
// bar. Each branch must stay on its side and own each input stroke exactly once.
function completeFraction(candidate, strokes, boxes, bar) {
  if (typeof candidate?.latex !== 'string') return false;
  const { symbols, relations, unassigned, latex } = candidate;
  if (!/^\\frac\s*\{/.test(latex) || !Array.isArray(unassigned) || unassigned.length ||
      !Array.isArray(symbols) || symbols.length < 3 || symbols.length > strokes.length ||
      !Array.isArray(relations) || relations.length !== symbols.length - 1) return false;
  const root = symbols.findIndex(s => s?.label === '-' && s.ink?.length === 1 && s.ink[0]?.stroke === bar.id);
  if (root < 0) return false;
  const children = symbols.map(() => []);
  for (const edge of relations) {
    if (!Number.isInteger(edge?.parent) || !children[edge.parent] ||
        !Number.isInteger(edge.child) || !children[edge.child]) return false;
    children[edge.parent].push(edge);
  }
  const branches = children[root];
  if (branches.length !== 2 || !branches.some(e => e.relation === 'Above') ||
      !branches.some(e => e.relation === 'Below')) return false;
  const seen = new Set();
  const covered = new Set();
  function visit(index, side) {
    if (seen.has(index)) return false;
    seen.add(index);
    const ink = symbols[index]?.ink;
    if (!Array.isArray(ink) || !ink.length) return false;
    for (const range of ink) {
      const id = range?.stroke;
      if (!Number.isInteger(id) || !strokes[id] || covered.has(id) ||
          range.start !== 0 || range.end !== strokes[id].length) return false;
      const b = boxes[id];
      if (side === 'Above' && b.bottom >= bar.top) return false;
      if (side === 'Below' && b.top <= bar.bottom) return false;
      covered.add(id);
    }
    return children[index].every(edge => visit(edge.child, side ?? edge.relation));
  }
  return visit(root, null) && seen.size === symbols.length && covered.size === strokes.length;
}

// Fallback for a curved fraction bar split across layout regions. A complete,
// unambiguous horizontal partition is required; the ordinary reading remains.
export async function fractionFallback(strokes, textReader, textOptions, mathReader, alternatives = false) {
  if (!hasFractionShape(strokes)) return null;
  const boxes = strokes.map((_, i) => box(strokes, [i]));
  const bars = boxes.map((b, id) => ({ ...b, id, width: b.right - b.left }))
    .filter(b => strokes[b.id].length >= 2 && b.width >= 15 && b.width >= 5 * Math.max(b.bottom - b.top, 1))
    .filter(bar => {
      const mid = (bar.top + bar.bottom) / 2;
      const inside = b => (b.left + b.right) / 2 >= bar.left && (b.left + b.right) / 2 <= bar.right;
      return boxes.some((b, i) => i !== bar.id && inside(b) && (b.top + b.bottom) / 2 < mid - 2)
        && boxes.some((b, i) => i !== bar.id && inside(b) && (b.top + b.bottom) / 2 > mid + 2);
    }).sort((a, b) => b.width - a.width);
  if (!bars.length || (bars[1] && bars[1].width >= bars[0].width * 0.7)) return null;
  const bar = bars[0], left = [], math = [], right = [];
  // Allow a wider glyph only for a standalone fraction. Its graph and
  // full stroke coverage are checked below. Keep prose boundaries strict.
  const standalone = boxes.every(b => b.right >= bar.left && b.left <= bar.right);
  const overhang = bar.width * (standalone ? 0.20 : 0.15);
  for (let i = 0; i < boxes.length; i++) {
    const b = boxes[i];
    if (b.right < bar.left) left.push(i);
    else if (b.left > bar.right) right.push(i);
    else if (b.left >= bar.left - overhang && b.right <= bar.right + overhang &&
             (b.left + b.right) / 2 >= bar.left && (b.left + b.right) / 2 <= bar.right) math.push(i);
    else return null; // A stroke crosses the boundary: do not guess.
  }
  if (!math.includes(bar.id)) return null;
  const readText = async ids => {
    if (!ids.length) return '';
    const result = await textReader.recognize(ids.map(i => strokes[i]), { ...textOptions, outputType: 'text' });
    return result.candidates?.[0]?.text?.trim() || null;
  };
  const before = await readText(left), after = await readText(right);
  if (before === null || after === null) return null;
  const result = await mathReader.recognize(math.map(i => strokes[i]), { maxCandidates: alternatives ? 3 : 1 });
  const readings = [...new Set((result.candidates || [])
    .filter(candidate => !standalone || completeFraction(candidate, strokes, boxes, bar))
    .map(candidate => candidate.latex)
    .filter(latex => typeof latex === 'string' && latex.includes('\\frac') && !/[\r\n$]/.test(latex))
    .map(latex => [before, `$${latex}$`, after].filter(Boolean).join(' ')))];
  return alternatives ? readings : readings[0] ?? null;
}

export async function mixedReading(strokes, page, textReader, textOptions, mathReader) {
  const layout = page?.layout;
  if (!layout || layout.overflow || layout.lines?.length !== 1 || layout.unresolved?.length || layout.drawings?.length || !page.math?.length) return null;
  const textIds = layout.lines[0].strokes;
  if (!Array.isArray(textIds) || !textIds.length) return null;
  const mathGroups = page.math.map(region => ({ ids: region.strokes, latex: region.result?.candidates?.[0]?.latex }));
  if (mathGroups.some(g => !Array.isArray(g.ids) || !g.ids.length || typeof g.latex !== 'string' || !g.latex)) return null;
  const all = [...textIds, ...mathGroups.flatMap(g => g.ids)];
  if (all.length !== strokes.length || new Set(all).size !== strokes.length || all.some(i => !Number.isInteger(i) || i < 0 || i >= strokes.length)) return null;
  for (const group of mathGroups) { group.box = box(strokes, group.ids); if (!group.box) return null; }
  mathGroups.sort((a, b) => a.box.left - b.box.left);
  const merged = [];
  for (const group of mathGroups) {
    const last = merged.at(-1);
    if (last && group.box.left <= last.box.right) {
      last.ids.push(...group.ids); last.ids.sort((a, b) => a - b); last.box = box(strokes, last.ids); last.latex = null;
    } else merged.push({ ...group, ids: [...group.ids] });
  }
  const textRuns = Array.from({ length: merged.length + 1 }, () => []);
  for (const id of textIds) {
    const b = box(strokes, [id]);
    if (!b || merged.some(g => b.right >= g.box.left && b.left <= g.box.right)) return null;
    textRuns[merged.filter(g => g.box.right < b.left).length].push(id);
  }
  const pieces = [];
  for (let i = 0; i < textRuns.length; i++) {
    if (textRuns[i].length) {
      const read = await textReader.recognize(textRuns[i].sort((a, b) => a - b).map(id => strokes[id]), { ...textOptions, outputType: 'text' });
      const text = read.candidates?.[0]?.text?.trim();
      if (!text) return null;
      pieces.push(text);
    }
    if (i < merged.length) {
      const group = merged[i];
      let latex = group.latex;
      if (!latex) latex = (await mathReader.recognize(group.ids.map(id => strokes[id]), { maxCandidates: 1 })).candidates?.[0]?.latex;
      if (!latex || /[\r\n$]/.test(latex)) return null;
      pieces.push(`$${latex}$`);
    }
  }
  return pieces.join(' ');
}
