import assert from 'node:assert/strict';
import { eraseStrokes } from '../prototype/eraser.mjs';
const line = [{x: 0, y: 0}, {x: 100, y: 0}];
const dot = [{x: 50, y: 50}];
assert.deepEqual(eraseStrokes([line, dot], 50, 30, 5), [line, dot]);
assert.deepEqual(eraseStrokes([line, dot], 50, 3, 5), [dot]);
assert.deepEqual(eraseStrokes([dot], 50, 50, 5), []);
console.log('Eraser segment, dot and miss tests passed');
