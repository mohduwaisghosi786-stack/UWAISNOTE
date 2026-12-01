.pragma library

function countLines(text) {
  if (!text || text.length === 0) return 1
  var lines = 1
  for (var i = 0; i < text.length; i++) {
    if (text.charCodeAt(i) === 10) lines++
  }
  return lines
}

function countWords(text) {
  if (!text) return 0
  var trimmed = String(text).trim()
  if (trimmed.length === 0) return 0
  return trimmed.split(/\s+/).length
}

function lineRange(text, lineA, lineB) {
  var len = text ? text.length : 0
  if (len === 0) return { start: 0, end: 0 }

  var targetStart = Math.min(lineA, lineB)
  var targetEnd = Math.max(lineA, lineB)
  if (targetStart < 0) targetStart = 0

  var curLine = 0
  var rangeStart = len
  var lineStart = 0

  for (var i = 0; i < len; i++) {
    if (text.charCodeAt(i) === 10) {
      if (curLine === targetStart) rangeStart = lineStart
      if (curLine === targetEnd) {
        var rangeEnd = i > lineStart && text.charCodeAt(i - 1) === 13 ? i - 1 : i
        return { start: Math.min(rangeStart, rangeEnd), end: rangeEnd }
      }
      curLine++
      lineStart = i + 1
    }
  }

  if (curLine <= targetStart) {
    return { start: lineStart, end: len }
  }
  if (curLine > targetStart && rangeStart === len) {
    rangeStart = 0
  }
  return { start: Math.min(rangeStart, len), end: len }
}

function cursorLineCol(text, pos) {
  var len = text ? text.length : 0
  var clamped = Math.max(0, Math.min(pos || 0, len))
  var line = 1
  var lastLfNext = 0
  for (var i = 0; i < clamped; i++) {
    if (text.charCodeAt(i) === 10) {
      line++
      lastLfNext = i + 1
    }
  }
  return { line: line, col: clamped - lastLfNext + 1 }
}

function findNext(text, query, from, caseSensitive) {
  if (!text || !query) return null
  var haystack = caseSensitive ? text : text.toLowerCase()
  var needle = caseSensitive ? query : query.toLowerCase()
  var start = Math.max(0, Math.min(from || 0, haystack.length))
  var idx = haystack.indexOf(needle, start)
  if (idx === -1 && start > 0) {
    idx = haystack.indexOf(needle, 0)
  }
  return idx === -1 ? null : { start: idx, end: idx + needle.length }
}

function findPrev(text, query, before, caseSensitive) {
  if (!text || !query) return null
  var haystack = caseSensitive ? text : text.toLowerCase()
  var needle = caseSensitive ? query : query.toLowerCase()
  var limit = typeof before === "number" ? Math.max(0, before) : haystack.length
  var idx = haystack.lastIndexOf(needle, limit)
  if (idx === -1) {
    idx = haystack.lastIndexOf(needle)
  }
  return idx === -1 ? null : { start: idx, end: idx + needle.length }
}

function transformText(text, mode) {
  if (!text) return ""
  if (mode === "upper") return text.toUpperCase()
  if (mode === "lower") return text.toLowerCase()
  if (mode === "title") {
    return text.replace(/\S+/g, function(w) {
      return w.charAt(0).toUpperCase() + w.slice(1).toLowerCase()
    })
  }
  if (mode === "trim") {
    return text
      .split("\n")
      .map(function(line) { return line.replace(/^[ \t]+|[ \t\r]+$/g, "") })
      .join("\n")
  }
  return text
}

function sanitizeFilename(name) {
  var clean = String(name || "uwaisnote")
    .trim()
    .replace(/[\\/:*?"<>|\s]+/g, "_")
    .replace(/^_+|_+$/g, "")
  return (clean || "uwaisnote") + ".txt"
}

function createTab(title, content) {
  return {
    id: "tab_" + Math.random().toString(36).slice(2, 10) + Date.now().toString(36),
    title: String(title || "Note 1"),
    content: typeof content === "string" ? content : "",
    updatedAt: Date.now()
  }
}

function createDefaultState() {
  var first = createTab("Note 1", "")
  return {
    tabs: [first],
    activeTabId: first.id,
    settings: {
      fontSize: 13.5,
      wordWrap: false,
      quickCopy: false,
      useSansFont: true,
      bgOpacity: 0.30,
      cardX: -1,
      cardY: -1,
      cardWidth: 600,
      cardHeight: 465
    }
  }
}

function normalizeState(raw) {
  var def = createDefaultState()
  if (!raw || typeof raw !== "object") return def

  var tabs = []
  if (Array.isArray(raw.tabs) && raw.tabs.length > 0) {
    for (var i = 0; i < raw.tabs.length; i++) {
      var t = raw.tabs[i] || {}
      tabs.push({
        id: String(t.id || ("tab_" + i)),
        title: String(t.title || ("Note " + (i + 1))).slice(0, 40),
        content: typeof t.content === "string" ? t.content : "",
        updatedAt: Number(t.updatedAt) || Date.now()
      })
    }
  } else {
    tabs = def.tabs
  }

  var activeId = String(raw.activeTabId || "")
  var found = false
  for (var j = 0; j < tabs.length; j++) {
    if (tabs[j].id === activeId) {
      found = true
      break
    }
  }

  var s = raw.settings || {}
  var fontSize = Number(s.fontSize)
  if (!isFinite(fontSize) || fontSize < 10 || fontSize > 24) fontSize = def.settings.fontSize

  var bgOpacity = Number(s.bgOpacity)
  if (!isFinite(bgOpacity) || bgOpacity < 0.15 || bgOpacity > 0.95) bgOpacity = def.settings.bgOpacity

  var cardWidth = Number(s.cardWidth)
  if (!isFinite(cardWidth) || cardWidth < 360 || cardWidth > 1400) cardWidth = def.settings.cardWidth

  var cardHeight = Number(s.cardHeight)
  if (!isFinite(cardHeight) || cardHeight < 280 || cardHeight > 1100) cardHeight = def.settings.cardHeight

  var cardX = Number(s.cardX)
  var cardY = Number(s.cardY)
  if (!isFinite(cardX)) cardX = -1
  if (!isFinite(cardY)) cardY = -1

  return {
    tabs: tabs,
    activeTabId: found ? activeId : tabs[0].id,
    settings: {
      fontSize: fontSize,
      wordWrap: Boolean(s.wordWrap),
      quickCopy: Boolean(s.quickCopy),
      useSansFont: Boolean(s.useSansFont),
      bgOpacity: bgOpacity,
      cardX: cardX,
      cardY: cardY,
      cardWidth: cardWidth,
      cardHeight: cardHeight
    }
  }
}
