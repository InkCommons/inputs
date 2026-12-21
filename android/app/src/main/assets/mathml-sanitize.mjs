// Rebuild the supported MathML subset without URLs, event handlers or styles.
const tags = new Set(['math', 'mrow', 'mi', 'mn', 'mo', 'mtext', 'mfrac', 'msqrt', 'mroot', 'msup', 'msub', 'msubsup', 'munder', 'mover', 'munderover', 'mtable', 'mtr', 'mtd', 'mspace', 'mphantom', 'mpadded', 'menclose']);
const namespace = 'http://www.w3.org/1998/Math/MathML';
const escape = s => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
export function sanitizeMathML(source) {
  if (typeof source !== 'string' || source.length > 20000) return null;
  const doc = new DOMParser().parseFromString(source, 'application/xml');
  const root = doc.documentElement;
  if (!root || root.localName !== 'math' || root.namespaceURI !== namespace || doc.querySelector('parsererror')) return null;
  function copy(node, depth) {
    if (depth > 64) throw new Error('MathML too deep');
    if (node.nodeType === 3) return escape(node.nodeValue || '');
    if (node.nodeType !== 1 || node.namespaceURI !== namespace || !tags.has(node.localName)) throw new Error('Unsupported MathML');
    let attrs = '';
    for (const attr of node.attributes) {
      if (attr.namespaceURI === 'http://www.w3.org/2000/xmlns/' || attr.name === 'data-symbol') continue;
      if (!['mathvariant', 'stretchy', 'fence', 'separator', 'form', 'largeop', 'movablelimits', 'accent', 'accentunder', 'notation'].includes(attr.name) || !/^[a-zA-Z0-9 .+\-]{1,60}$/.test(attr.value)) throw new Error('Unsupported attribute');
      attrs += ` ${attr.name}="${escape(attr.value)}"`;
    }
    const children = [...node.childNodes].map(child => copy(child, depth + 1)).join('');
    return `<${node.localName}${node === root ? ` xmlns="${namespace}"` : ''}${attrs}>${children}</${node.localName}>`;
  }
  try { return copy(root, 0); } catch { return null; }
}
