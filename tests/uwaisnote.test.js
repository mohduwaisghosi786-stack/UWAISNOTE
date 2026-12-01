'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const Engine = require('../extension/engine_bridge.js');
const Notepad = require('../extension/notepad.js');

async function run() {
  // 1. Verify JS fallback before WASM init
  assert.equal(Engine.isWasmReady(), false);
  assert.equal(Engine.countLines('a\nb\nc'), 3);
  assert.deepEqual(Engine.getLineRange('ABCDE1234F\nMOHD UWAIS\nLUCKNOW', 1, 1), { start: 11, end: 21 });
  assert.deepEqual(Engine.getCursorLineCol('alpha\nbeta', 8), { line: 2, col: 3 });

  // 2. Load compiled Rust WASM and verify parity
  const wasmPath = path.resolve(__dirname, '../extension/wasm/uwaisnote_core.wasm');
  const wasmBytes = fs.readFileSync(wasmPath);
  const ok = await Engine.initWasm(wasmBytes);
  assert.equal(ok, true, 'WASM module should instantiate cleanly');
  assert.equal(Engine.isWasmReady(), true);

  const sample = 'ABCDE1234F\nMOHD UWAIS\n\n01/01/1999';
  assert.equal(Engine.countLines(sample), 4);
  assert.deepEqual(Engine.getLineRange(sample, 0, 0), { start: 0, end: 10 });
  assert.deepEqual(Engine.getLineRange(sample, 1, 1), { start: 11, end: 21 });
  assert.deepEqual(Engine.getLineRange(sample, 2, 2), { start: 22, end: 22 });
  assert.deepEqual(Engine.getLineRange(sample, 3, 3), { start: 23, end: 33 });
  assert.deepEqual(Engine.getLineRange(sample, 2, 0), { start: 0, end: 22 });

  // Unicode UTF-16 offset parity (Hindi + ASCII)
  const hindiSample = 'पैन कार्ड\nABCDE1234F';
  const r = Engine.getLineRange(hindiSample, 1, 1);
  assert.equal(hindiSample.slice(r.start, r.end), 'ABCDE1234F');

  // Cursor line & col
  assert.deepEqual(Engine.getCursorLineCol('alpha\nbeta\ngamma', 0), { line: 1, col: 1 });
  assert.deepEqual(Engine.getCursorLineCol('alpha\nbeta\ngamma', 8), { line: 2, col: 3 });

  // Search next & prev (with wrap-around)
  const findText = 'Pan: abc\nName: Uwais\nPan: XYZ';
  assert.deepEqual(Engine.findNext(findText, 'pan', 0, false), { start: 0, end: 3 });
  assert.deepEqual(Engine.findNext(findText, 'pan', 1, false), { start: 21, end: 24 });
  assert.deepEqual(Engine.findNext(findText, 'pan', 22, false), { start: 0, end: 3 });
  assert.deepEqual(Engine.findPrev(findText, 'pan', 20, false), { start: 0, end: 3 });
  assert.equal(Engine.findNext(findText, 'pan', 0, true), null);

  // Transforms (WASM ASCII + JS Unicode)
  assert.equal(Engine.transformText('mohd uwais', 'upper'), 'MOHD UWAIS');
  assert.equal(Engine.transformText('MOHD UWAIS', 'lower'), 'mohd uwais');
  assert.equal(Engine.transformText('mohd uwais', 'title'), 'Mohd Uwais');
  assert.equal(Engine.transformText('  abc  \n  xyz  ', 'trim'), 'abc\nxyz');

  // 3. Notepad state & filename helpers
  const def = Notepad.createDefaultState();
  assert.equal(def.tabs.length, 1);
  assert.equal(def.activeTabId, def.tabs[0].id);

  const normalized = Notepad.normalizeState({ tabs: [], activeTabId: 'missing' });
  assert.equal(normalized.tabs.length, 1);
  assert.equal(normalized.activeTabId, normalized.tabs[0].id);

  assert.equal(Notepad.sanitizeFilename('PAN: Batch #1/2'), 'PAN_Batch_#1_2.txt');
  assert.equal(Notepad.sanitizeFilename('   '), 'uwaisnote.txt');

  console.log('✓ All UWAISNOTE Rust WASM + JS bridge + state tests passed!');
}

run().catch((err) => {
  console.error(err);
  process.exit(1);
});
