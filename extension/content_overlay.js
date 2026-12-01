'use strict';

/**
 * UWAISNOTE In-Page Shadow DOM Overlay Controller
 * Injected on demand into the active tab only when triggered (0 idle RAM).
 */
(function () {
  if (globalThis.__UWAISNOTE_OVERLAY_INIT__) return;
  globalThis.__UWAISNOTE_OVERLAY_INIT__ = true;

  let hostEl = null;
  let boxEl = null;
  let pillEl = null;
  let notepadApi = null;
  let isVisible = false;
  let cornerPillEnabled = false;
  let ignoreNextOutsideDown = false;

  function clampGeometry(geom) {
    const vw = window.innerWidth;
    const vh = window.innerHeight;
    const width = Math.max(300, Math.min(vw - 20, Number(geom.width) || 470));
    const height = Math.max(240, Math.min(vh - 20, Number(geom.height) || 410));
    let left = typeof geom.left === 'number' ? geom.left : vw - width - (Number(geom.right) || 28);
    let top = typeof geom.top === 'number' ? geom.top : 28;
    left = Math.max(8, Math.min(vw - width - 8, left));
    top = Math.max(8, Math.min(vh - height - 8, top));
    return { left, top, width, height };
  }

  function applyGeometry(geom) {
    if (!boxEl) return;
    const g = clampGeometry(geom);
    boxEl.style.left = g.left + 'px';
    boxEl.style.top = g.top + 'px';
    boxEl.style.width = g.width + 'px';
    boxEl.style.height = g.height + 'px';
  }

  function updatePillVisibility() {
    if (!pillEl) return;
    pillEl.style.display = !isVisible && cornerPillEnabled ? 'inline-flex' : 'none';
  }

  async function ensureMounted() {
    if (hostEl && notepadApi) {
      await notepadApi.ready;
      return;
    }

    hostEl = document.createElement('div');
    hostEl.id = 'uwaisnote-shadow-host';
    hostEl.style.cssText = 'all:initial;position:fixed;inset:0;pointer-events:none;z-index:2147483647;';

    const shadow = hostEl.attachShadow({ mode: 'open' });

    const link = document.createElement('link');
    link.rel = 'stylesheet';
    link.href = chrome.runtime.getURL('notepad.css');
    shadow.appendChild(link);

    boxEl = document.createElement('div');
    boxEl.style.cssText =
      'position:fixed;pointer-events:auto;display:none;z-index:2147483647;' +
      'opacity:0;transform:translateY(-6px) scale(0.99);transition:opacity 0.12s ease,transform 0.12s ease;';
    shadow.appendChild(boxEl);

    pillEl = document.createElement('button');
    pillEl.type = 'button';
    pillEl.className = 'uw-corner-pill';
    pillEl.style.pointerEvents = 'auto';
    pillEl.textContent = '📝 UWAISNOTE';
    pillEl.title = 'Open UWAISNOTE (Alt+N)';
    pillEl.addEventListener('click', (e) => {
      e.stopPropagation();
      void showOverlay();
    });
    shadow.appendChild(pillEl);

    (document.documentElement || document.body).appendChild(hostEl);

    notepadApi = globalThis.UwaisNotepad.mount(boxEl, {
      mode: 'overlay',
      onRequestHide: () => hideOverlay(),
      onCornerPillChange: (enabled) => {
        cornerPillEnabled = Boolean(enabled);
        updatePillVisibility();
      },
      onGeometrySync: (geom) => {
        applyGeometry(geom);
      },
      onDragHandleDown: (downEvent) => {
        if (downEvent.button !== 0) return;
        downEvent.preventDefault();
        const rect = boxEl.getBoundingClientRect();
        const startX = downEvent.clientX;
        const startY = downEvent.clientY;
        const origLeft = rect.left;
        const origTop = rect.top;

        const onMove = (mv) => {
          const vw = window.innerWidth;
          const vh = window.innerHeight;
          const nl = Math.max(8, Math.min(vw - rect.width - 8, origLeft + (mv.clientX - startX)));
          const nt = Math.max(8, Math.min(vh - rect.height - 8, origTop + (mv.clientY - startY)));
          boxEl.style.left = nl + 'px';
          boxEl.style.top = nt + 'px';
        };
        const onUp = () => {
          window.removeEventListener('pointermove', onMove, true);
          window.removeEventListener('pointerup', onUp, true);
          const r = boxEl.getBoundingClientRect();
          notepadApi.saveGeometry({ left: Math.round(r.left), top: Math.round(r.top) });
        };
        window.addEventListener('pointermove', onMove, true);
        window.addEventListener('pointerup', onUp, true);
      },
      onResizeHandleDown: (downEvent) => {
        if (downEvent.button !== 0) return;
        downEvent.preventDefault();
        const rect = boxEl.getBoundingClientRect();
        const startX = downEvent.clientX;
        const startY = downEvent.clientY;
        const origW = rect.width;
        const origH = rect.height;

        const onMove = (mv) => {
          const vw = window.innerWidth;
          const vh = window.innerHeight;
          const nw = Math.max(300, Math.min(vw - rect.left - 8, origW + (mv.clientX - startX)));
          const nh = Math.max(240, Math.min(vh - rect.top - 8, origH + (mv.clientY - startY)));
          boxEl.style.width = nw + 'px';
          boxEl.style.height = nh + 'px';
          notepadApi.refreshLayout();
        };
        const onUp = () => {
          window.removeEventListener('pointermove', onMove, true);
          window.removeEventListener('pointerup', onUp, true);
          const r = boxEl.getBoundingClientRect();
          notepadApi.saveGeometry({ width: Math.round(r.width), height: Math.round(r.height) });
        };
        window.addEventListener('pointermove', onMove, true);
        window.addEventListener('pointerup', onUp, true);
      },
    });

    await notepadApi.ready;
    applyGeometry(notepadApi.getGeometry());
  }

  async function showOverlay() {
    await ensureMounted();
    if (!hostEl.isConnected) {
      (document.documentElement || document.body).appendChild(hostEl);
    }
    applyGeometry(notepadApi.getGeometry());
    isVisible = true;
    ignoreNextOutsideDown = true;
    setTimeout(() => {
      ignoreNextOutsideDown = false;
    }, 80);

    boxEl.style.display = 'block';
    updatePillVisibility();
    requestAnimationFrame(() => {
      boxEl.style.opacity = '1';
      boxEl.style.transform = 'translateY(0) scale(1)';
      notepadApi.refreshLayout();
      notepadApi.focusEditor();
    });
  }

  function hideOverlay() {
    if (!isVisible || !boxEl) return;
    isVisible = false;
    if (notepadApi) void notepadApi.flushSave();
    boxEl.style.opacity = '0';
    boxEl.style.transform = 'translateY(-6px) scale(0.99)';
    updatePillVisibility();
    setTimeout(() => {
      if (!isVisible && boxEl) {
        boxEl.style.display = 'none';
      }
    }, 130);
  }

  // Auto-hide when clicking anywhere outside the overlay (unless pinned)
  window.addEventListener(
    'pointerdown',
    (e) => {
      if (!isVisible || ignoreNextOutsideDown) return;
      if (notepadApi && notepadApi.isPinned()) return;
      const path = typeof e.composedPath === 'function' ? e.composedPath() : [];
      if (path.includes(boxEl) || path.includes(pillEl) || e.target === hostEl) return;
      hideOverlay();
    },
    true
  );

  window.addEventListener('resize', () => {
    if (isVisible && notepadApi) {
      applyGeometry(notepadApi.getGeometry());
      notepadApi.refreshLayout();
    }
  });

  chrome.runtime.onMessage.addListener((msg, _sender, sendResponse) => {
    if (!msg || !msg.type) return;
    if (msg.type === 'UWAISNOTE_TOGGLE') {
      if (isVisible) hideOverlay();
      else void showOverlay();
      sendResponse({ ok: true });
    } else if (msg.type === 'UWAISNOTE_SHOW') {
      void showOverlay();
      sendResponse({ ok: true });
    }
  });
})();
