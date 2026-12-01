'use strict';

(function () {
  const editor = document.getElementById('demoEditor');
  const gutter = document.getElementById('demoGutter');
  const cursorEl = document.getElementById('demoCursor');
  const selEl = document.getElementById('demoSel');
  const btnUpper = document.getElementById('demoUpper');
  const btnQuick = document.getElementById('demoQuick');
  const btnSave = document.getElementById('demoSave');

  if (!editor || !gutter) return;

  let quickCopy = false;
  let anchorLine = null;
  let selLines = null;

  function lineRange(text, a, b) {
    const lines = text.split('\n');
    const lo = Math.max(0, Math.min(a, b));
    const hi = Math.min(lines.length - 1, Math.max(a, b));
    let start = 0;
    for (let i = 0; i < lo; i++) start += lines[i].length + 1;
    let end = start;
    for (let i = lo; i <= hi; i++) {
      end += lines[i].length + (i < hi ? 1 : 0);
    }
    return { start, end };
  }

  function renderGutter() {
    const count = editor.value.split('\n').length;
    gutter.innerHTML = '';
    for (let i = 0; i < count; i++) {
      const div = document.createElement('div');
      div.className = 'demo-gutter-line';
      div.textContent = String(i + 1);
      if (selLines && i >= Math.min(selLines.a, selLines.b) && i <= Math.max(selLines.a, selLines.b)) {
        div.classList.add('is-sel');
      }
      gutter.appendChild(div);
    }
  }

  function updateStatus(note) {
    const pos = editor.selectionStart || 0;
    const before = editor.value.slice(0, pos);
    const line = before.split('\n').length;
    const col = pos - before.lastIndexOf('\n');
    cursorEl.textContent = `Ln ${line}, Col ${col}`;
    const selLen = Math.max(0, (editor.selectionEnd || 0) - pos);
    if (note) selEl.textContent = note;
    else selEl.textContent = selLen > 0 ? `Selected ${selLen} chars` : 'Click left margin (↗) to select full line';
  }

  function lineFromEvent(e) {
    const rect = gutter.getBoundingClientRect();
    const y = e.clientY - rect.top - 10 + editor.scrollTop;
    const count = editor.value.split('\n').length;
    return Math.max(0, Math.min(count - 1, Math.floor(y / 24)));
  }

  function selectLines(a, b) {
    selLines = { a, b };
    const { start, end } = lineRange(editor.value, a, b);
    editor.focus({ preventScroll: true });
    editor.setSelectionRange(start, end);
    renderGutter();
    updateStatus();
    return editor.value.slice(start, end);
  }

  gutter.addEventListener('pointerdown', (e) => {
    e.preventDefault();
    anchorLine = lineFromEvent(e);
    gutter.setPointerCapture(e.pointerId);
    selectLines(anchorLine, anchorLine);
  });

  gutter.addEventListener('pointermove', (e) => {
    if (anchorLine === null) return;
    selectLines(anchorLine, lineFromEvent(e));
  });

  gutter.addEventListener('pointerup', async (e) => {
    if (anchorLine === null) return;
    const text = selectLines(anchorLine, lineFromEvent(e));
    anchorLine = null;
    if (quickCopy && text) {
      try {
        await navigator.clipboard.writeText(text);
        updateStatus(`Copied "${text}" to clipboard ✓`);
      } catch {
        updateStatus('Selected line (press Ctrl+C)');
      }
    }
  });

  editor.addEventListener('input', () => {
    selLines = null;
    renderGutter();
    updateStatus();
  });

  editor.addEventListener('click', () => {
    selLines = null;
    renderGutter();
    updateStatus();
  });

  editor.addEventListener('keyup', () => updateStatus());

  btnUpper.addEventListener('click', () => {
    const s = editor.selectionStart || 0;
    const e = editor.selectionEnd || 0;
    if (e > s) {
      editor.setRangeText(editor.value.slice(s, e).toUpperCase(), s, e, 'select');
    } else {
      editor.value = editor.value.toUpperCase();
    }
    updateStatus('Converted to UPPERCASE ✓');
  });

  btnQuick.addEventListener('click', () => {
    quickCopy = !quickCopy;
    btnQuick.classList.toggle('is-on', quickCopy);
    btnQuick.textContent = quickCopy ? '⚡ Quick-Copy: ON' : '⚡ Quick-Copy: OFF';
  });

  btnSave.addEventListener('click', () => {
    const blob = new Blob([editor.value], { type: 'text/plain;charset=utf-8' });
    const url = URL.createObjectURL(blob);
    const a = document.createElement('a');
    a.href = url;
    a.download = 'uwaisnote-demo.txt';
    a.click();
    setTimeout(() => URL.revokeObjectURL(url), 1000);
  });

  renderGutter();
  updateStatus();
})();
