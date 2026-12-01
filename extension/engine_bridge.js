'use strict';

/**
 * UWAISNOTE Engine Bridge
 * Loads the compiled Rust WebAssembly module (`uwaisnote_core.wasm`) when
 * permitted by page CSP, and provides an exact-parity pure-JS fallback so
 * restricted-CSP portals never fail.
 */
(function (root, factory) {
  if (typeof module === 'object' && module.exports) {
    module.exports = factory();
  } else {
    root.UwaisEngine = factory();
  }
})(typeof globalThis !== 'undefined' ? globalThis : this, function () {
  let wasmExports = null;
  let wasmInitPromise = null;

  // --- Pure JS exact-parity implementation (instant startup & CSP fallback) ---
  function jsCountLines(text) {
    if (!text) return 1;
    let lines = 1;
    for (let i = 0; i < text.length; i++) {
      if (text.charCodeAt(i) === 10) lines++;
    }
    return lines;
  }

  function jsLineRange(text, lineA, lineB) {
    const len = text ? text.length : 0;
    if (len === 0) return { start: 0, end: 0 };
    const targetStart = Math.min(lineA, lineB);
    const targetEnd = Math.max(lineA, lineB);

    let curLine = 0;
    let rangeStart = len;
    let lineStart = 0;

    for (let i = 0; i < len; i++) {
      if (text.charCodeAt(i) === 10) {
        if (curLine === targetStart) rangeStart = lineStart;
        if (curLine === targetEnd) {
          const rangeEnd = i > lineStart && text.charCodeAt(i - 1) === 13 ? i - 1 : i;
          return { start: Math.min(rangeStart, rangeEnd), end: rangeEnd };
        }
        curLine++;
        lineStart = i + 1;
      }
    }

    if (curLine <= targetStart) {
      return { start: lineStart, end: len };
    }
    if (curLine > targetStart && rangeStart === len) {
      rangeStart = 0;
    }
    return { start: Math.min(rangeStart, len), end: len };
  }

  function jsCursorLineCol(text, pos) {
    const len = text ? text.length : 0;
    const clamped = Math.max(0, Math.min(pos, len));
    let line = 1;
    let lastLfNext = 0;
    for (let i = 0; i < clamped; i++) {
      if (text.charCodeAt(i) === 10) {
        line++;
        lastLfNext = i + 1;
      }
    }
    return { line, col: clamped - lastLfNext + 1 };
  }

  function jsFindNext(text, query, from, caseSensitive) {
    if (!text || !query) return null;
    const haystack = caseSensitive ? text : text.toLowerCase();
    const needle = caseSensitive ? query : query.toLowerCase();
    const start = Math.max(0, Math.min(from || 0, haystack.length));
    let idx = haystack.indexOf(needle, start);
    if (idx === -1 && start > 0) {
      idx = haystack.indexOf(needle, 0);
    }
    return idx === -1 ? null : { start: idx, end: idx + needle.length };
  }

  function jsFindPrev(text, query, before, caseSensitive) {
    if (!text || !query) return null;
    const haystack = caseSensitive ? text : text.toLowerCase();
    const needle = caseSensitive ? query : query.toLowerCase();
    const limit = typeof before === 'number' ? Math.max(0, before) : haystack.length;
    let idx = haystack.lastIndexOf(needle, limit);
    if (idx === -1) {
      idx = haystack.lastIndexOf(needle);
    }
    return idx === -1 ? null : { start: idx, end: idx + needle.length };
  }

  function jsTransformText(text, mode) {
    if (!text) return '';
    switch (mode) {
      case 'upper':
        return text.toUpperCase();
      case 'lower':
        return text.toLowerCase();
      case 'title':
        return text.replace(/\S+/g, (w) => w.charAt(0).toUpperCase() + w.slice(1).toLowerCase());
      case 'trim':
        return text
          .split('\n')
          .map((line) => line.replace(/^[ \t]+|[ \t\r]+$/g, ''))
          .join('\n');
      default:
        return text;
    }
  }

  // --- WASM memory helpers ---
  function writeU16(str) {
    const len = str.length;
    const ptr = wasmExports.uwais_alloc_u16(len);
    const view = new Uint16Array(wasmExports.memory.buffer, ptr, len);
    for (let i = 0; i < len; i++) {
      view[i] = str.charCodeAt(i);
    }
    return { ptr, len };
  }

  function unpackPairU64(val) {
    const big = typeof val === 'bigint' ? val : BigInt(val);
    const hi = Number((big >> 32n) & 0xffffffffn);
    const lo = Number(big & 0xffffffffn);
    return { hi, lo };
  }

  async function initWasm(wasmInput) {
    if (wasmExports) return true;
    if (wasmInitPromise) return wasmInitPromise;

    wasmInitPromise = (async () => {
      try {
        let bytes = wasmInput;
        if (!bytes) {
          if (typeof chrome !== 'undefined' && chrome.runtime && chrome.runtime.getURL) {
            const url = chrome.runtime.getURL('wasm/uwaisnote_core.wasm');
            const resp = await fetch(url);
            bytes = await resp.arrayBuffer();
          } else {
            return false;
          }
        }
        const result = await WebAssembly.instantiate(bytes, {});
        wasmExports = result.instance.exports;
        return Boolean(wasmExports && wasmExports.uwais_line_range);
      } catch {
        wasmExports = null;
        return false;
      }
    })();

    return wasmInitPromise;
  }

  function isWasmReady() {
    return Boolean(wasmExports);
  }

  function countLines(text) {
    if (!wasmExports || !text) return jsCountLines(text);
    const { ptr, len } = writeU16(text);
    try {
      return Number(wasmExports.uwais_count_lines(ptr, len));
    } finally {
      wasmExports.uwais_free_u16(ptr, len);
    }
  }

  function getLineRange(text, lineA, lineB) {
    if (!wasmExports || !text) return jsLineRange(text, lineA, lineB);
    const { ptr, len } = writeU16(text);
    try {
      const packed = wasmExports.uwais_line_range(ptr, len, lineA, lineB);
      const { hi, lo } = unpackPairU64(packed);
      return { start: hi, end: lo };
    } finally {
      wasmExports.uwais_free_u16(ptr, len);
    }
  }

  function getCursorLineCol(text, pos) {
    if (!wasmExports || !text) return jsCursorLineCol(text, pos);
    const { ptr, len } = writeU16(text);
    try {
      const packed = wasmExports.uwais_cursor_line_col(ptr, len, Math.max(0, pos));
      const { hi, lo } = unpackPairU64(packed);
      return { line: hi, col: lo };
    } finally {
      wasmExports.uwais_free_u16(ptr, len);
    }
  }

  function findNext(text, query, from, caseSensitive) {
    if (!wasmExports || !text || !query) {
      return jsFindNext(text, query, from, caseSensitive);
    }
    const t = writeU16(text);
    const q = writeU16(query);
    try {
      const packed = wasmExports.uwais_find_next(
        t.ptr,
        t.len,
        q.ptr,
        q.len,
        Math.max(0, from || 0),
        caseSensitive ? 1 : 0
      );
      if (BigInt(packed) < 0n) return null;
      const { hi, lo } = unpackPairU64(packed);
      return { start: hi, end: lo };
    } finally {
      wasmExports.uwais_free_u16(t.ptr, t.len);
      wasmExports.uwais_free_u16(q.ptr, q.len);
    }
  }

  function findPrev(text, query, before, caseSensitive) {
    if (!wasmExports || !text || !query) {
      return jsFindPrev(text, query, before, caseSensitive);
    }
    const t = writeU16(text);
    const q = writeU16(query);
    try {
      const lim = typeof before === 'number' ? Math.max(0, before) : t.len;
      const packed = wasmExports.uwais_find_prev(
        t.ptr,
        t.len,
        q.ptr,
        q.len,
        lim,
        caseSensitive ? 1 : 0
      );
      if (BigInt(packed) < 0n) return null;
      const { hi, lo } = unpackPairU64(packed);
      return { start: hi, end: lo };
    } finally {
      wasmExports.uwais_free_u16(t.ptr, t.len);
      wasmExports.uwais_free_u16(q.ptr, q.len);
    }
  }

  function transformText(text, mode) {
    // Use WASM for fast ASCII/trim transforms when ready & ASCII-only;
    // JS handles full Unicode case conversions cleanly too.
    if (wasmExports && text && /^[\x00-\x7F]*$/.test(text)) {
      const modeMap = { upper: 0, lower: 1, title: 2, trim: 3 };
      const code = modeMap[mode];
      if (typeof code === 'number') {
        const { ptr, len } = writeU16(text);
        try {
          const newLen = Number(wasmExports.uwais_transform_u16(ptr, len, code));
          const view = new Uint16Array(wasmExports.memory.buffer, ptr, newLen);
          let out = '';
          const CHUNK = 4096;
          for (let i = 0; i < newLen; i += CHUNK) {
            out += String.fromCharCode.apply(null, view.subarray(i, Math.min(newLen, i + CHUNK)));
          }
          return out;
        } finally {
          wasmExports.uwais_free_u16(ptr, len);
        }
      }
    }
    return jsTransformText(text, mode);
  }

  return {
    initWasm,
    isWasmReady,
    countLines,
    getLineRange,
    getCursorLineCol,
    findNext,
    findPrev,
    transformText,
  };
});
