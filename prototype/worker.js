let reader;
let options;
try {
  const module = await import('https://inkcommons.github.io/recognition/demo/model.js');
  ({ reader, options } = await module.loadRecognizer(false, 'fr'));
  postMessage({ type: 'ready' });
} catch (error) {
  postMessage({ type: 'error', message: `Loading failed: ${error.message}` });
}
self.onmessage = async ({ data }) => {
  if (data.type !== 'read' || !reader) return;
  try {
    const result = await reader.recognize(data.strokes, options);
    postMessage({ type: 'result', revision: data.revision, candidates: result.candidates.map(candidate => candidate.text) });
  } catch (error) {
    postMessage({ type: 'failure', revision: data.revision, message: error.message });
  }
};
