'use strict';

const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

function loadNoteEngine() {
  const file = path.resolve(__dirname, '../NoteEngine.js');
  const raw = fs.readFileSync(file, 'utf8').replace(/^\s*\.pragma library\s*/m, '');
  const sandbox = { console, Math, Date, String, Number, Boolean, Array, Object, isFinite };
  vm.createContext(sandbox);
  vm.runInContext(raw, sandbox);
  return sandbox;
}

const eq = (a, b) => assert.deepStrictEqual(JSON.parse(JSON.stringify(a)), b);

const Engine = loadNoteEngine();

const sample = 'ABCDE1234F\nMOHD UWAIS\n\n01/01/1999';
assert.strictEqual(Engine.countLines(sample), 4);
assert.strictEqual(Engine.countWords(sample), 4);
assert.strictEqual(Engine.countWords('   \n\t  '), 0);
assert.strictEqual(Engine.countWords('हिंदी मात्राएं test'), 3);
eq(Engine.lineRange(sample, 0, 0), { start: 0, end: 10 });
eq(Engine.lineRange(sample, 1, 1), { start: 11, end: 21 });
eq(Engine.lineRange(sample, 2, 2), { start: 22, end: 22 });
eq(Engine.lineRange(sample, 3, 3), { start: 23, end: 33 });
eq(Engine.lineRange(sample, 2, 0), { start: 0, end: 22 });

// Hindi / Unicode UTF-16 offset verification
const hindi = 'पैन कार्ड\nABCDE1234F';
const r = Engine.lineRange(hindi, 1, 1);
assert.strictEqual(hindi.slice(r.start, r.end), 'ABCDE1234F');

eq(Engine.cursorLineCol('alpha\nbeta\ngamma', 0), { line: 1, col: 1 });
eq(Engine.cursorLineCol('alpha\nbeta\ngamma', 8), { line: 2, col: 3 });

const findText = 'Pan: abc\nName: Uwais\nPan: XYZ';
eq(Engine.findNext(findText, 'pan', 0, false), { start: 0, end: 3 });
eq(Engine.findNext(findText, 'pan', 1, false), { start: 21, end: 24 });
eq(Engine.findNext(findText, 'pan', 22, false), { start: 0, end: 3 });
eq(Engine.findPrev(findText, 'pan', 20, false), { start: 0, end: 3 });
assert.strictEqual(Engine.findNext(findText, 'pan', 0, true), null);

assert.strictEqual(Engine.transformText('mohd uwais', 'upper'), 'MOHD UWAIS');
assert.strictEqual(Engine.transformText('MOHD UWAIS', 'lower'), 'mohd uwais');
assert.strictEqual(Engine.transformText('mohd uwais', 'title'), 'Mohd Uwais');
assert.strictEqual(Engine.transformText('  abc  \n  xyz  ', 'trim'), 'abc\nxyz');

assert.strictEqual(Engine.sanitizeFilename('PAN: Batch #1/2'), 'PAN_Batch_#1_2.txt');
assert.strictEqual(Engine.sanitizeFilename('   '), 'uwaisnote.txt');

const def = Engine.createDefaultState();
assert.strictEqual(def.tabs.length, 1);
assert.strictEqual(def.activeTabId, def.tabs[0].id);
assert.strictEqual(def.settings.bgOpacity, 0.30);

const norm = Engine.normalizeState({ tabs: [], activeTabId: 'missing', settings: { bgOpacity: 99 } });
assert.strictEqual(norm.tabs.length, 1);
assert.strictEqual(norm.activeTabId, norm.tabs[0].id);
assert.strictEqual(norm.settings.bgOpacity, 0.30);

console.log('✓ All UWAISNOTE NoteEngine tests passed!');
