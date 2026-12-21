import assert from 'node:assert/strict';
import { automaticScrollTarget } from '../prototype/sheet-navigation.mjs';

assert.equal(automaticScrollTarget(79, 0, 100), null);
assert.equal(automaticScrollTarget(80, 0, 100), 60);
assert.equal(automaticScrollTarget(100, 0, 100), 80);
assert.equal(automaticScrollTarget(430, 350, 100), 410);
assert.equal(automaticScrollTarget(NaN, 0, 100), null);
assert.equal(automaticScrollTarget(80, 0, 0), null);
assert.equal(automaticScrollTarget(80, -1, 100), null);
console.log('Sheet navigation geometry verified');
