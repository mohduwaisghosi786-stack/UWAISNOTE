'use strict';

/**
 * UWAISNOTE Shared Notepad UI & State Engine
 * Pure Vanilla JS (zero dependencies), shared by both the in-page Shadow DOM
 * overlay and the restricted-page popup fallback.
 */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) {
    module.exports = factory(require('./engine_bridge.js'));
  } else {
    root.UwaisNotepad = factory(root.UwaisEngine);
  }
})(typeof globalThis !== 'undefined' ? globalThis : this, function (Engine) {
  const STORAGE_KEY = 'uwaisnote_state_v1';
  const INSTANCE_ID = Math.random().toString(36).slice(2) + Date.now().toString(36);

  function createTab(title, content) {
    return {
      id: 'tab_' + Math.random().toString(36).slice(2, 10) + Date.now().toString(36),
      title: title || 'Note 1',
      content: content || '',
      updatedAt: Date.now(),
    };
  }

  function createDefaultState() {
    const first = createTab('Note 1', '');
    return {
      tabs: [first],
      activeTabId: first.id,
      settings: {
        theme: 'dark',
        fontSize: 13.5,
        wordWrap: false,
        pinned: false,
        quickCopy: false,
        cornerPill: false,
      },
      geometry: {
        left: null,
        top: 28,
        right: 28,
        width: 470,
        height: 410,
      },
    };
  }

  function sanitizeFilename(name) {
    const clean = (name || 'uwaisnote')
      .trim()
      .replace(/[\\/:*?"<>|\s]+/g, '_')
      .replace(/^_+|_+$/g, '');
    return (clean || 'uwaisnote') + '.txt';
  }

  function normalizeState(raw) {
    const def = createDefaultState();
    if (!raw || typeof raw !== 'object') return def;
    const tabs = Array.isArray(raw.tabs) && raw.tabs.length > 0
      ? raw.tabs.map((t, i) => ({
          id: String(t.id || 'tab_' + i),
          title: String(t.title || 'Note ' + (i + 1)),
          content: typeof t.content === 'string' ? t.content : '',
          updatedAt: Number(t.updatedAt) || Date.now(),
        }))
      : def.tabs;

    const activeExists = tabs.some((t) => t.id === raw.activeTabId);
    return {
      tabs,
      activeTabId: activeExists ? raw.activeTabId : tabs[0].id,
      settings: Object.assign({}, def.settings, raw.settings || {}),
      geometry: Object.assign({}, def.geometry, raw.geometry || {}),
    };
  }

  function mount(container, options = {}) {
    const mode = options.mode === 'popup' ? 'popup' : 'overlay';
    const rootEl = document.createElement('div');
    rootEl.className = 'uw-root';
    rootEl.dataset.mode = mode;
    rootEl.style.width = '100%';
    rootEl.style.height = '100%';

    rootEl.innerHTML = `
      <div class="uw-window" role="dialog" aria-label="UWAISNOTE">
        <div class="uw-header" data-drag-handle="1">
          <div class="uw-brand">
            <span>UWAISNOTE</span>
            <span class="uw-brand-badge" data-el="engineBadge" title="Engine status">JS</span>
          </div>
          <div class="uw-actions" data-no-drag="1">
            <button type="button" class="uw-btn" data-act="quickCopy" title="Quick-Copy Mode: single-click margin selects, copies, and auto-hides">⚡ Quick</button>
            <button type="button" class="uw-btn" data-act="pin" title="Pin overlay (prevent auto-hide)">📌 Pin</button>
            <div class="uw-menu-wrap">
              <button type="button" class="uw-btn" data-act="caseMenu" title="Text case & cleanup tools">AA ▾</button>
              <div class="uw-dropdown" data-el="caseDropdown">
                <button type="button" class="uw-dropdown-item" data-case="upper">UPPERCASE</button>
                <button type="button" class="uw-dropdown-item" data-case="lower">lowercase</button>
                <button type="button" class="uw-dropdown-item" data-case="title">Title Case</button>
                <button type="button" class="uw-dropdown-item" data-case="trim">Trim Spaces</button>
              </div>
            </div>
            <button type="button" class="uw-btn" data-act="find" title="Find (Ctrl+F)">Find</button>
            <button type="button" class="uw-btn" data-act="saveTxt" title="Save as .txt (Ctrl+S)">Save</button>
            <button type="button" class="uw-btn" data-act="openTxt" title="Open .txt file">Open</button>
            <button type="button" class="uw-btn" data-act="theme" title="Toggle Dark / Light theme">◐</button>
            ${mode === 'overlay' ? '<button type="button" class="uw-btn" data-act="cornerPill" title="Show/hide corner toggle button for mouse-only fullscreen">● Pill</button>' : ''}
            <button type="button" class="uw-btn uw-btn-close" data-act="hide" title="Hide (Esc)">✕</button>
          </div>
        </div>

        <div class="uw-tabbar">
          <div class="uw-tabs-list" data-el="tabsList"></div>
          <button type="button" class="uw-tab-add" data-act="addTab" title="New Tab">+</button>
        </div>

        <div class="uw-findbar" data-el="findBar">
          <input type="text" class="uw-find-input" data-el="findInput" placeholder="Find text..." />
          <button type="button" class="uw-btn" data-act="findCase" title="Match Case">Aa</button>
          <button type="button" class="uw-btn" data-act="findPrev" title="Previous match">↑</button>
          <button type="button" class="uw-btn" data-act="findNext" title="Next match">↓</button>
          <button type="button" class="uw-btn" data-act="findClose" title="Close Find (Esc)">✕</button>
        </div>

        <div class="uw-editor-area">
          <div class="uw-gutter" data-el="gutter" title="Click or drag margin to select whole line(s). Double-click to copy.">
            <div class="uw-gutter-inner" data-el="gutterInner"></div>
          </div>
          <textarea class="uw-editor" data-el="editor" spellcheck="false" placeholder="Type or paste PAN / OMR notes here...&#10;Click the left margin (↗) to select an entire line!"></textarea>
          <div class="uw-mirror" data-el="mirror" aria-hidden="true"></div>
        </div>

        <div class="uw-statusbar">
          <div class="uw-status-left">
            <span data-el="cursorInfo">Ln 1, Col 1</span>
            <span data-el="selInfo" style="display:none;">Sel 0</span>
            <span data-el="linesInfo">1 line</span>
          </div>
          <div class="uw-status-right">
            <button type="button" class="uw-btn" data-act="wrap" title="Toggle Word Wrap">Wrap</button>
            <button type="button" class="uw-btn" data-act="fontDown" title="Decrease font size">A-</button>
            <button type="button" class="uw-btn" data-act="fontUp" title="Increase font size">A+</button>
            <span class="uw-saved-dot" data-el="saveStatus">Saved ✓</span>
          </div>
        </div>

        <div class="uw-toast" data-el="toast"></div>
        <div class="uw-resize" data-resize-handle="1" title="Drag to resize"></div>
        <input type="file" accept=".txt,.md,.csv,.log,text/plain" data-el="fileInput" style="display:none;" />
      </div>
    `;

    container.appendChild(rootEl);

    const q = (sel) => rootEl.querySelector(sel);
    const els = {
      header: q('.uw-header'),
      engineBadge: q('[data-el="engineBadge"]'),
      tabsList: q('[data-el="tabsList"]'),
      findBar: q('[data-el="findBar"]'),
      findInput: q('[data-el="findInput"]'),
      gutter: q('[data-el="gutter"]'),
      gutterInner: q('[data-el="gutterInner"]'),
      editor: q('[data-el="editor"]'),
      mirror: q('[data-el="mirror"]'),
      cursorInfo: q('[data-el="cursorInfo"]'),
      selInfo: q('[data-el="selInfo"]'),
      linesInfo: q('[data-el="linesInfo"]'),
      saveStatus: q('[data-el="saveStatus"]'),
      toast: q('[data-el="toast"]'),
      fileInput: q('[data-el="fileInput"]'),
      caseDropdown: q('[data-el="caseDropdown"]'),
      btnQuickCopy: q('[data-act="quickCopy"]'),
      btnPin: q('[data-act="pin"]'),
      btnWrap: q('[data-act="wrap"]'),
      btnFindCase: q('[data-act="findCase"]'),
      btnCornerPill: q('[data-act="cornerPill"]'),
      resizeHandle: q('[data-resize-handle="1"]'),
    };

    let state = createDefaultState();
    let saveTimer = null;
    let toastTimer = null;
    let findCaseSensitive = false;
    let gutterDragAnchor = null;
    let selectedLineRange = null; // { a, b } for gutter highlight
    let lastSyncedLineCount = 0;

    function getActiveTab() {
      return state.tabs.find((t) => t.id === state.activeTabId) || state.tabs[0];
    }

    function showToast(msg) {
      els.toast.textContent = msg;
      els.toast.classList.add('is-visible');
      clearTimeout(toastTimer);
      toastTimer = setTimeout(() => {
        els.toast.classList.remove('is-visible');
      }, 1300);
    }

    function setSavingIndicator(saving) {
      if (saving) {
        els.saveStatus.textContent = 'Saving...';
        els.saveStatus.classList.add('is-saving');
      } else {
        els.saveStatus.textContent = 'Saved ✓';
        els.saveStatus.classList.remove('is-saving');
      }
    }

    async function writeStorageNow() {
      clearTimeout(saveTimer);
      saveTimer = null;
      const payload = {
        data: state,
        meta: { instanceId: INSTANCE_ID, ts: Date.now() },
      };
      if (typeof chrome !== 'undefined' && chrome.storage && chrome.storage.local) {
        try {
          await chrome.storage.local.set({ [STORAGE_KEY]: payload });
        } catch {
          // Ignore transient storage errors
        }
      }
      setSavingIndicator(false);
    }

    function scheduleSave() {
      setSavingIndicator(true);
      clearTimeout(saveTimer);
      saveTimer = setTimeout(() => {
        void writeStorageNow();
      }, 150);
    }

    function applySettingsToUI() {
      const s = state.settings;
      rootEl.dataset.theme = s.theme === 'light' ? 'light' : 'dark';

      const fontSize = Math.max(10, Math.min(24, Number(s.fontSize) || 13.5));
      const lineHeight = Math.round(fontSize * 1.55);
      rootEl.style.setProperty('--uw-editor-font-size', fontSize + 'px');
      rootEl.style.setProperty('--uw-editor-line-height', lineHeight + 'px');

      els.editor.classList.toggle('is-wrapped', Boolean(s.wordWrap));
      els.btnWrap.classList.toggle('is-active', Boolean(s.wordWrap));
      els.btnPin.classList.toggle('is-active', Boolean(s.pinned));
      els.btnQuickCopy.classList.toggle('is-active', Boolean(s.quickCopy));
      if (els.btnCornerPill) {
        els.btnCornerPill.classList.toggle('is-active', Boolean(s.cornerPill));
      }
      if (typeof options.onCornerPillChange === 'function') {
        options.onCornerPillChange(Boolean(s.cornerPill));
      }
      renderGutter(true);
    }

    function renderTabs() {
      els.tabsList.innerHTML = '';
      for (const tab of state.tabs) {
        const isActive = tab.id === state.activeTabId;
        const tabBtn = document.createElement('div');
        tabBtn.className = 'uw-tab' + (isActive ? ' is-active' : '');
        tabBtn.dataset.tabId = tab.id;
        tabBtn.title = tab.title + ' (Double-click to rename)';

        const titleSpan = document.createElement('span');
        titleSpan.className = 'uw-tab-title';
        titleSpan.textContent = tab.title;
        tabBtn.appendChild(titleSpan);

        if (state.tabs.length > 1) {
          const closeBtn = document.createElement('button');
          closeBtn.type = 'button';
          closeBtn.className = 'uw-tab-x';
          closeBtn.textContent = '×';
          closeBtn.title = 'Close tab';
          closeBtn.addEventListener('click', (e) => {
            e.stopPropagation();
            closeTab(tab.id);
          });
          tabBtn.appendChild(closeBtn);
        }

        tabBtn.addEventListener('click', () => {
          if (tab.id !== state.activeTabId) {
            switchTab(tab.id);
          }
        });

        tabBtn.addEventListener('dblclick', (e) => {
          e.stopPropagation();
          startRenameTab(tabBtn, tab);
        });

        els.tabsList.appendChild(tabBtn);
      }
    }

    function startRenameTab(tabEl, tab) {
      const titleSpan = tabEl.querySelector('.uw-tab-title');
      if (!titleSpan) return;
      const input = document.createElement('input');
      input.type = 'text';
      input.className = 'uw-tab-rename';
      input.value = tab.title;
      titleSpan.replaceWith(input);
      input.focus();
      input.select();

      let done = false;
      const finish = (commit) => {
        if (done) return;
        done = true;
        if (commit) {
          const next = input.value.trim();
          if (next) {
            tab.title = next.slice(0, 40);
            tab.updatedAt = Date.now();
            scheduleSave();
          }
        }
        renderTabs();
        els.editor.focus({ preventScroll: true });
      };

      input.addEventListener('keydown', (e) => {
        if (e.key === 'Enter') finish(true);
        if (e.key === 'Escape') finish(false);
      });
      input.addEventListener('blur', () => finish(true));
    }

    function switchTab(tabId) {
      const current = getActiveTab();
      if (current) current.content = els.editor.value;
      state.activeTabId = tabId;
      const next = getActiveTab();
      els.editor.value = next ? next.content : '';
      selectedLineRange = null;
      renderTabs();
      renderGutter(true);
      updateStatusBar();
      scheduleSave();
      els.editor.focus({ preventScroll: true });
    }

    function addNewTab() {
      const current = getActiveTab();
      if (current) current.content = els.editor.value;
      const tab = createTab('Note ' + (state.tabs.length + 1), '');
      state.tabs.push(tab);
      state.activeTabId = tab.id;
      els.editor.value = '';
      selectedLineRange = null;
      renderTabs();
      renderGutter(true);
      updateStatusBar();
      scheduleSave();
      els.editor.focus({ preventScroll: true });
    }

    function closeTab(tabId) {
      if (state.tabs.length <= 1) return;
      const idx = state.tabs.findIndex((t) => t.id === tabId);
      if (idx === -1) return;
      const target = state.tabs[idx];
      if (target.id === state.activeTabId) {
        target.content = els.editor.value;
      }
      if (target.content.trim().length > 0) {
        const ok = window.confirm(`Close "${target.title}"? Its text will be removed.`);
        if (!ok) return;
      }
      state.tabs.splice(idx, 1);
      if (state.activeTabId === tabId) {
        const fallback = state.tabs[Math.max(0, idx - 1)];
        state.activeTabId = fallback.id;
        els.editor.value = fallback.content;
      }
      selectedLineRange = null;
      renderTabs();
      renderGutter(true);
      updateStatusBar();
      scheduleSave();
    }

    function computeLineHeightsForWrapped(lines, lineHeightPx) {
      const width = els.editor.clientWidth;
      if (width <= 0) return lines.map(() => lineHeightPx);
      els.mirror.style.width = width + 'px';
      const frag = document.createDocumentFragment();
      const nodes = [];
      for (let i = 0; i < lines.length; i++) {
        const div = document.createElement('div');
        div.textContent = lines[i] || ' ';
        frag.appendChild(div);
        nodes.push(div);
      }
      els.mirror.innerHTML = '';
      els.mirror.appendChild(frag);
      return nodes.map((n) => Math.max(lineHeightPx, n.offsetHeight));
    }

    function renderGutter(force) {
      const text = els.editor.value;
      const lineCount = Engine.countLines(text);
      const fontSize = Math.max(10, Math.min(24, Number(state.settings.fontSize) || 13.5));
      const lineHeightPx = Math.round(fontSize * 1.55);

      if (!force && !state.settings.wordWrap && lineCount === lastSyncedLineCount) {
        syncGutterSelectionHighlight();
        syncGutterScroll();
        return;
      }
      lastSyncedLineCount = lineCount;

      let heights = null;
      if (state.settings.wordWrap) {
        heights = computeLineHeightsForWrapped(text.split('\n'), lineHeightPx);
      }

      const frag = document.createDocumentFragment();
      for (let i = 0; i < lineCount; i++) {
        const item = document.createElement('div');
        item.className = 'uw-gutter-line';
        item.dataset.line = String(i);
        item.textContent = String(i + 1);
        const h = heights ? heights[i] : lineHeightPx;
        item.style.height = h + 'px';
        item.style.lineHeight = lineHeightPx + 'px';
        item.style.fontSize = Math.max(10, fontSize - 2) + 'px';
        frag.appendChild(item);
      }

      els.gutterInner.innerHTML = '';
      els.gutterInner.appendChild(frag);
      syncGutterSelectionHighlight();
      syncGutterScroll();
    }

    function syncGutterSelectionHighlight() {
      const items = els.gutterInner.children;
      const minL = selectedLineRange ? Math.min(selectedLineRange.a, selectedLineRange.b) : -1;
      const maxL = selectedLineRange ? Math.max(selectedLineRange.a, selectedLineRange.b) : -1;
      for (let i = 0; i < items.length; i++) {
        items[i].classList.toggle('is-selected', i >= minL && i <= maxL);
      }
    }

    function syncGutterScroll() {
      els.gutterInner.style.transform = `translateY(${-els.editor.scrollTop}px)`;
    }

    function selectLinesInEditor(lineA, lineB) {
      const text = els.editor.value;
      const { start, end } = Engine.getLineRange(text, lineA, lineB);
      selectedLineRange = { a: lineA, b: lineB };
      syncGutterSelectionHighlight();
      els.editor.focus({ preventScroll: true });
      els.editor.setSelectionRange(start, end);
      updateStatusBar();
      return text.slice(start, end);
    }

    async function copyTextToClipboard(text) {
      try {
        await navigator.clipboard.writeText(text);
        return true;
      } catch {
        try {
          document.execCommand('copy');
          return true;
        } catch {
          return false;
        }
      }
    }

    function lineIndexFromClientY(clientY) {
      const rect = els.gutterInner.getBoundingClientRect();
      const relY = clientY - rect.top;
      const items = els.gutterInner.children;
      if (items.length === 0) return 0;
      if (!state.settings.wordWrap) {
        const fontSize = Math.max(10, Math.min(24, Number(state.settings.fontSize) || 13.5));
        const lineHeightPx = Math.round(fontSize * 1.55);
        return Math.max(0, Math.min(items.length - 1, Math.floor(relY / lineHeightPx)));
      }
      let acc = 0;
      for (let i = 0; i < items.length; i++) {
        acc += items[i].offsetHeight;
        if (relY < acc) return i;
      }
      return items.length - 1;
    }

    function updateStatusBar() {
      const text = els.editor.value;
      const pos = els.editor.selectionStart || 0;
      const selLen = Math.max(0, (els.editor.selectionEnd || 0) - pos);
      const { line, col } = Engine.getCursorLineCol(text, pos);
      const totalLines = Engine.countLines(text);

      els.cursorInfo.textContent = `Ln ${line}, Col ${col}`;
      els.linesInfo.textContent = totalLines === 1 ? '1 line' : `${totalLines} lines`;
      if (selLen > 0) {
        els.selInfo.style.display = 'inline';
        els.selInfo.textContent = `Sel ${selLen}`;
      } else {
        els.selInfo.style.display = 'none';
      }
    }

    function saveActiveTabAsTxt() {
      const tab = getActiveTab();
      const content = els.editor.value;
      const blob = new Blob([content], { type: 'text/plain;charset=utf-8' });
      const url = URL.createObjectURL(blob);
      const a = document.createElement('a');
      a.href = url;
      a.download = sanitizeFilename(tab ? tab.title : 'uwaisnote');
      a.click();
      setTimeout(() => URL.revokeObjectURL(url), 1000);
      showToast('Saved .txt ✓');
    }

    function applyCaseTransform(mode) {
      const text = els.editor.value;
      const s = els.editor.selectionStart || 0;
      const e = els.editor.selectionEnd || 0;
      const hasSel = e > s;

      if (hasSel) {
        const replaced = Engine.transformText(text.slice(s, e), mode);
        els.editor.setRangeText(replaced, s, e, 'select');
      } else {
        els.editor.value = Engine.transformText(text, mode);
        renderGutter(true);
      }
      const tab = getActiveTab();
      if (tab) {
        tab.content = els.editor.value;
        tab.updatedAt = Date.now();
      }
      updateStatusBar();
      scheduleSave();
      showToast('Updated ✓');
    }

    function runFind(direction) {
      const query = els.findInput.value;
      if (!query) return;
      const text = els.editor.value;
      const curStart = els.editor.selectionStart || 0;
      const curEnd = els.editor.selectionEnd || 0;

      const hit = direction === 'prev'
        ? Engine.findPrev(text, query, Math.max(0, curStart - 1), findCaseSensitive)
        : Engine.findNext(text, query, curEnd, findCaseSensitive);

      if (!hit) {
        showToast('Not found');
        return;
      }
      els.editor.focus({ preventScroll: true });
      els.editor.setSelectionRange(hit.start, hit.end);
      updateStatusBar();
    }

    function toggleFindBar(forceOpen) {
      const open = typeof forceOpen === 'boolean' ? forceOpen : !els.findBar.classList.contains('is-open');
      els.findBar.classList.toggle('is-open', open);
      if (open) {
        const s = els.editor.selectionStart || 0;
        const e = els.editor.selectionEnd || 0;
        if (e > s && e - s < 80) {
          els.findInput.value = els.editor.value.slice(s, e);
        }
        els.findInput.focus();
        els.findInput.select();
      } else {
        els.editor.focus({ preventScroll: true });
      }
    }

    // --- Event Wiring ---
    els.editor.addEventListener('input', () => {
      const tab = getActiveTab();
      if (tab) {
        tab.content = els.editor.value;
        tab.updatedAt = Date.now();
      }
      selectedLineRange = null;
      renderGutter(false);
      updateStatusBar();
      scheduleSave();
    });

    els.editor.addEventListener('scroll', syncGutterScroll);
    els.editor.addEventListener('click', () => {
      selectedLineRange = null;
      syncGutterSelectionHighlight();
      updateStatusBar();
    });
    els.editor.addEventListener('keyup', updateStatusBar);
    els.editor.addEventListener('select', updateStatusBar);
    els.editor.addEventListener('blur', () => {
      void writeStorageNow();
    });

    // Gutter Windows-style line-start selection + drag + double-click + Quick-Copy
    els.gutter.addEventListener('pointerdown', (e) => {
      if (e.button !== 0) return;
      e.preventDefault();
      const lineIdx = lineIndexFromClientY(e.clientY);
      gutterDragAnchor = lineIdx;
      els.gutter.setPointerCapture(e.pointerId);
      selectLinesInEditor(lineIdx, lineIdx);
    });

    els.gutter.addEventListener('pointermove', (e) => {
      if (gutterDragAnchor === null) return;
      const lineIdx = lineIndexFromClientY(e.clientY);
      selectLinesInEditor(gutterDragAnchor, lineIdx);
    });

    const finishGutterDrag = async (e) => {
      if (gutterDragAnchor === null) return;
      const lineIdx = lineIndexFromClientY(e.clientY);
      const selected = selectLinesInEditor(gutterDragAnchor, lineIdx);
      gutterDragAnchor = null;
      if (els.gutter.hasPointerCapture(e.pointerId)) {
        els.gutter.releasePointerCapture(e.pointerId);
      }
      if (state.settings.quickCopy && selected.length > 0) {
        const ok = await copyTextToClipboard(selected);
        if (ok) {
          showToast('Copied! ✓');
          if (mode === 'overlay' && !state.settings.pinned && typeof options.onRequestHide === 'function') {
            setTimeout(() => options.onRequestHide(), 140);
          }
        }
      }
    };

    els.gutter.addEventListener('pointerup', finishGutterDrag);
    els.gutter.addEventListener('pointercancel', () => {
      gutterDragAnchor = null;
    });

    els.gutter.addEventListener('dblclick', async (e) => {
      const lineIdx = lineIndexFromClientY(e.clientY);
      const selected = selectLinesInEditor(lineIdx, lineIdx);
      if (selected.length > 0) {
        const ok = await copyTextToClipboard(selected);
        if (ok) showToast('Line copied! ✓');
      }
    });

    // Keyboard shortcuts
    rootEl.addEventListener('keydown', (e) => {
      const mod = e.ctrlKey || e.metaKey;
      if (mod && e.key.toLowerCase() === 's') {
        e.preventDefault();
        saveActiveTabAsTxt();
        return;
      }
      if (mod && e.key.toLowerCase() === 'f') {
        e.preventDefault();
        toggleFindBar(true);
        return;
      }
      if (e.key === 'Escape') {
        if (els.caseDropdown.classList.contains('is-open')) {
          els.caseDropdown.classList.remove('is-open');
          return;
        }
        if (els.findBar.classList.contains('is-open')) {
          e.preventDefault();
          toggleFindBar(false);
          return;
        }
        if (mode === 'overlay' && !state.settings.pinned && typeof options.onRequestHide === 'function') {
          e.preventDefault();
          void writeStorageNow();
          options.onRequestHide();
        }
      }
    });

    els.editor.addEventListener('keydown', (e) => {
      if (e.key === 'Tab') {
        e.preventDefault();
        const s = els.editor.selectionStart || 0;
        const end = els.editor.selectionEnd || 0;
        els.editor.setRangeText('    ', s, end, 'end');
        const tab = getActiveTab();
        if (tab) tab.content = els.editor.value;
        scheduleSave();
      }
    });

    els.findInput.addEventListener('keydown', (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        runFind(e.shiftKey ? 'prev' : 'next');
      }
    });

    // Toolbar actions
    rootEl.addEventListener('click', (e) => {
      const btn = e.target.closest('[data-act]');
      if (btn) {
        const act = btn.dataset.act;
        if (act !== 'caseMenu') els.caseDropdown.classList.remove('is-open');
        switch (act) {
          case 'addTab':
            addNewTab();
            break;
          case 'saveTxt':
            saveActiveTabAsTxt();
            break;
          case 'openTxt':
            els.fileInput.click();
            break;
          case 'find':
            toggleFindBar();
            break;
          case 'findNext':
            runFind('next');
            break;
          case 'findPrev':
            runFind('prev');
            break;
          case 'findClose':
            toggleFindBar(false);
            break;
          case 'findCase':
            findCaseSensitive = !findCaseSensitive;
            els.btnFindCase.classList.toggle('is-active', findCaseSensitive);
            break;
          case 'caseMenu':
            els.caseDropdown.classList.toggle('is-open');
            break;
          case 'pin':
            state.settings.pinned = !state.settings.pinned;
            applySettingsToUI();
            scheduleSave();
            showToast(state.settings.pinned ? 'Pinned 📌' : 'Auto-Hide ON');
            break;
          case 'quickCopy':
            state.settings.quickCopy = !state.settings.quickCopy;
            applySettingsToUI();
            scheduleSave();
            showToast(state.settings.quickCopy ? 'Quick-Copy ⚡ ON' : 'Quick-Copy OFF');
            break;
          case 'cornerPill':
            state.settings.cornerPill = !state.settings.cornerPill;
            applySettingsToUI();
            scheduleSave();
            showToast(state.settings.cornerPill ? 'Corner Pill ON' : 'Corner Pill OFF');
            break;
          case 'wrap':
            state.settings.wordWrap = !state.settings.wordWrap;
            applySettingsToUI();
            scheduleSave();
            break;
          case 'fontUp':
            state.settings.fontSize = Math.min(24, (state.settings.fontSize || 13.5) + 1);
            applySettingsToUI();
            scheduleSave();
            break;
          case 'fontDown':
            state.settings.fontSize = Math.max(10, (state.settings.fontSize || 13.5) - 1);
            applySettingsToUI();
            scheduleSave();
            break;
          case 'theme':
            state.settings.theme = state.settings.theme === 'light' ? 'dark' : 'light';
            applySettingsToUI();
            scheduleSave();
            break;
          case 'hide':
            void writeStorageNow();
            if (typeof options.onRequestHide === 'function') options.onRequestHide();
            else window.close();
            break;
        }
        return;
      }

      const caseItem = e.target.closest('[data-case]');
      if (caseItem) {
        els.caseDropdown.classList.remove('is-open');
        applyCaseTransform(caseItem.dataset.case);
        return;
      }

      if (!e.target.closest('.uw-menu-wrap')) {
        els.caseDropdown.classList.remove('is-open');
      }
    });

    els.fileInput.addEventListener('change', async (e) => {
      const file = e.target.files && e.target.files[0];
      els.fileInput.value = '';
      if (!file) return;
      const text = await file.text();
      const current = getActiveTab();
      if (current) current.content = els.editor.value;
      const tab = createTab(file.name.replace(/\.[^.]+$/, '') || 'Imported', text);
      state.tabs.push(tab);
      state.activeTabId = tab.id;
      els.editor.value = text;
      renderTabs();
      renderGutter(true);
      updateStatusBar();
      scheduleSave();
      showToast('Loaded ✓');
    });

    if (mode === 'overlay') {
      els.header.addEventListener('pointerdown', (e) => {
        if (e.target.closest('[data-no-drag="1"]')) return;
        if (typeof options.onDragHandleDown === 'function') options.onDragHandleDown(e);
      });
      els.resizeHandle.addEventListener('pointerdown', (e) => {
        if (typeof options.onResizeHandleDown === 'function') options.onResizeHandleDown(e);
      });
    }

    // Load initial state + WASM engine + listen for cross-tab storage updates
    async function loadInitial() {
      const wasmOk = await Engine.initWasm();
      els.engineBadge.textContent = wasmOk ? 'RUST·WASM' : 'FAST·JS';
      els.engineBadge.title = wasmOk
        ? 'Powered by Rust WebAssembly (uwaisnote_core.wasm)'
        : 'Running pure Vanilla JS fallback (page CSP restricted WASM)';

      if (typeof chrome !== 'undefined' && chrome.storage && chrome.storage.local) {
        try {
          const res = await chrome.storage.local.get(STORAGE_KEY);
          const stored = res && res[STORAGE_KEY];
          state = normalizeState(stored && stored.data ? stored.data : stored);
        } catch {
          state = createDefaultState();
        }

        chrome.storage.onChanged.addListener((changes, area) => {
          if (area !== 'local' || !changes[STORAGE_KEY]) return;
          const nextWrap = changes[STORAGE_KEY].newValue;
          if (!nextWrap || (nextWrap.meta && nextWrap.meta.instanceId === INSTANCE_ID)) return;
          state = normalizeState(nextWrap.data ? nextWrap.data : nextWrap);
          const active = getActiveTab();
          els.editor.value = active ? active.content : '';
          renderTabs();
          applySettingsToUI();
          updateStatusBar();
          if (typeof options.onGeometrySync === 'function') {
            options.onGeometrySync(state.geometry);
          }
        });
      }

      const active = getActiveTab();
      els.editor.value = active ? active.content : '';
      renderTabs();
      applySettingsToUI();
      updateStatusBar();
      if (typeof options.onGeometrySync === 'function') {
        options.onGeometrySync(state.geometry);
      }
    }

    const readyPromise = loadInitial();

    return {
      ready: readyPromise,
      focusEditor() {
        els.editor.focus({ preventScroll: true });
      },
      flushSave: writeStorageNow,
      isPinned() {
        return Boolean(state.settings.pinned);
      },
      getGeometry() {
        return state.geometry;
      },
      saveGeometry(geom) {
        state.geometry = Object.assign({}, state.geometry, geom);
        scheduleSave();
      },
      refreshLayout() {
        if (state.settings.wordWrap) renderGutter(true);
      },
    };
  }

  return {
    mount,
    createTab,
    createDefaultState,
    normalizeState,
    sanitizeFilename,
  };
});
