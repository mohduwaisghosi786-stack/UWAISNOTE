import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "NoteEngine.js" as Engine

Panel {
  id: root
  moduleName: "uwais.uwaisnote"
  ipcTarget: "uwais.uwaisnote"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  readonly property color contentForeground: bar ? bar.foreground : Commons.Color.popups.text
  readonly property color contentMuted: Qt.darker(contentForeground, 1.45)
  readonly property color accentColor: Commons.Color.accent
  readonly property color urgentColor: bar ? bar.urgent : Commons.Color.urgent
  readonly property string contentFontFamily: bar ? bar.fontFamily : Style.font.resolvedFamily
  readonly property string editorFontFamily: useSansFont ? "Noto Sans Devanagari" : "JetBrainsMono Nerd Font"

  // Color-coded feedback tokens
  readonly property color copyTint: "#38bdf8"
  readonly property color cutTint: "#fbbf24"
  readonly property color pasteTint: "#34d399"
  readonly property color deleteTint: "#f87171"

  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/uwaisnote"
  readonly property string statePath: stateDir + "/notes.json"

  property var tabs: [Engine.createTab("Note 1", "")]
  property string activeTabId: tabs.length > 0 ? tabs[0].id : ""
  property real fontSize: 13.5
  property bool wordWrap: false
  property bool quickCopy: false
  property bool useSansFont: true
  property real bgOpacity: 0.30
  property real cardX: -1
  property real cardY: -1
  property real cardWidth: 600
  property real cardHeight: 465

  property bool stateLoaded: false
  property bool dirtySave: false
  property bool findOpen: false
  property bool findCaseSensitive: false
  property bool caseMenuOpen: false
  property bool guideOpen: false
  property bool dropHovering: false
  property bool contextMenuOpen: false
  property real contextMenuX: 0
  property real contextMenuY: 0
  property string renamingTabId: ""
  property string pendingCloseTabId: ""

  // Distinct per-action animation states
  property string toastText: ""
  property color toastColor: accentColor
  property color actionFlashColor: accentColor
  property real actionFlashStrength: 0
  property real sweepProgress: 0
  property real sweepDir: 1
  property real toastOffsetX: 0
  property real toastScalePop: 1.0
  property real editorSwitchOpacity: 1.0
  property bool focusPrimed: false
  property bool draggingOut: false
  property int pasteInsertPos: -1
  property int nextLineCursor: -1

  property int hoveredGutterLine: -1
  property int dragAnchorLine: -1
  property int selectedLineA: -1
  property int selectedLineB: -1
  property var lineMetrics: [{ line: 0, y: 0, height: 20 }]

  property int cursorLine: 1
  property int cursorCol: 1
  property int selectionCount: 0
  property int totalLineCount: 1
  property int totalWordCount: 0
  property int totalCharCount: 0

  readonly property var anchorWindow: anchorItem ? anchorItem.QsWindow.window : null
  readonly property var targetScreen: (anchorWindow && anchorWindow.screen)
    ? anchorWindow.screen
    : (Quickshell.screens.length > 0 ? Quickshell.screens[0] : null)

  function activeTabIndex() {
    for (var i = 0; i < tabs.length; i++) {
      if (tabs[i].id === activeTabId) return i
    }
    return tabs.length > 0 ? 0 : -1
  }

  function activeTab() {
    var idx = activeTabIndex()
    return idx >= 0 ? tabs[idx] : null
  }

  function resolvedExportDir() {
    var raw = String(setting("exportDir", "~/Documents/UWAISNOTE") || "~/Documents/UWAISNOTE").trim()
    if (raw.indexOf("~/") === 0) return Quickshell.env("HOME") + raw.slice(1)
    if (raw === "~") return Quickshell.env("HOME")
    return raw
  }

  function triggerActionFeedback(msg, tintColor, kind) {
    toastColor = tintColor || root.accentColor
    toastText = String(msg || "")
    actionFlashColor = toastColor
    sweepDir = (kind === "cut" || kind === "delete") ? -1 : 1
    flashAnim.restart()
    sweepAnim.restart()
    if (kind === "cut") cutShakeAnim.restart()
    else if (kind === "paste" || kind === "copy" || kind === "drop") popToastAnim.restart()
    toastTimer.restart()
  }

  function open() {
    if (!stateLoaded) stateFile.reload()
    focusPrimed = false
    root.controller.show()
    focusPrimeTimer.restart()
    Qt.callLater(function() {
      syncEditorFromActiveTab()
      recomputeLineMetrics()
      editor.forceActiveFocus()
    })
  }

  function close() {
    syncActiveTabContentFromEditor()
    flushSave()
    caseMenuOpen = false
    contextMenuOpen = false
    guideOpen = false
    renamingTabId = ""
    pendingCloseTabId = ""
    focusPrimeTimer.stop()
    focusPrimed = false
    root.controller.hide()
  }

  function closeForPopoutSwitch() {
    // Always-on-top notepad stays open when sibling bar popouts open.
  }

  function toggleQuickCopy() {
    quickCopy = !quickCopy
    scheduleSave()
    triggerActionFeedback(quickCopy ? strings.t("toast.quickOn") : strings.t("toast.quickOff"), root.accentColor, "copy")
  }

  function cycleOpacity() {
    var steps = [0.22, 0.30, 0.48, 0.72, 0.90]
    var next = steps[0]
    for (var i = 0; i < steps.length; i++) {
      if (bgOpacity < steps[i] - 0.03) {
        next = steps[i]
        break
      }
      if (i === steps.length - 1) next = steps[0]
    }
    bgOpacity = next
    scheduleSave()
    triggerActionFeedback(strings.t("toast.opacity").arg(Math.round(next * 100)), root.accentColor, "copy")
  }

  function toggleSansFont() {
    useSansFont = !useSansFont
    scheduleSave()
    Qt.callLater(recomputeLineMetrics)
    triggerActionFeedback(useSansFont ? strings.t("toast.fontHindi") : strings.t("toast.fontMono"), root.accentColor, "copy")
  }

  function loadState(rawText) {
    var parsed = null
    if (rawText && String(rawText).trim() !== "") {
      try {
        parsed = JSON.parse(rawText)
      } catch (e) {
        parsed = null
      }
    }
    var normalized = Engine.normalizeState(parsed)
    tabs = normalized.tabs
    activeTabId = normalized.activeTabId
    fontSize = normalized.settings.fontSize
    wordWrap = normalized.settings.wordWrap
    useSansFont = normalized.settings.useSansFont
    bgOpacity = normalized.settings.bgOpacity
    cardX = normalized.settings.cardX
    cardY = normalized.settings.cardY
    cardWidth = normalized.settings.cardWidth
    cardHeight = normalized.settings.cardHeight
    if (parsed && parsed.settings && parsed.settings.quickCopy !== undefined) {
      quickCopy = normalized.settings.quickCopy
    } else {
      quickCopy = Boolean(setting("quickCopyDefault", false))
    }
    stateLoaded = true
    syncEditorFromActiveTab()
    Qt.callLater(recomputeLineMetrics)
  }

  function syncEditorFromActiveTab() {
    var tab = activeTab()
    var targetText = tab ? tab.content : ""
    if (editor.text !== targetText) {
      editor.text = targetText
    }
    selectedLineA = -1
    selectedLineB = -1
    nextLineCursor = -1
    updateCursorStats()
  }

  function syncActiveTabContentFromEditor() {
    var idx = activeTabIndex()
    if (idx < 0) return
    var nextTabs = tabs.slice()
    if (nextTabs[idx].content !== editor.text) {
      nextTabs[idx] = {
        id: nextTabs[idx].id,
        title: nextTabs[idx].title,
        content: editor.text,
        updatedAt: Date.now()
      }
      tabs = nextTabs
    }
  }

  function scheduleSave() {
    dirtySave = true
    saveTimer.restart()
  }

  function flushSave() {
    saveTimer.stop()
    var payload = JSON.stringify({
      tabs: tabs,
      activeTabId: activeTabId,
      settings: {
        fontSize: fontSize,
        wordWrap: wordWrap,
        quickCopy: quickCopy,
        useSansFont: useSansFont,
        bgOpacity: bgOpacity,
        cardX: cardX,
        cardY: cardY,
        cardWidth: cardWidth,
        cardHeight: cardHeight
      }
    }, null, 2) + "\n"
    Quickshell.execDetached(["mkdir", "-p", stateDir])
    stateFile.setText(payload)
    dirtySave = false
  }

  function switchTab(tabId) {
    if (tabId === activeTabId) return
    syncActiveTabContentFromEditor()
    activeTabId = tabId
    pendingCloseTabId = ""
    renamingTabId = ""
    contextMenuOpen = false
    syncEditorFromActiveTab()
    tabFadeAnim.restart()
    scheduleSave()
    Qt.callLater(function() {
      recomputeLineMetrics()
      editor.forceActiveFocus()
    })
  }

  function addTab() {
    syncActiveTabContentFromEditor()
    var nextNum = tabs.length + 1
    var tab = Engine.createTab(strings.t("tab.default").arg(nextNum), "")
    var nextTabs = tabs.slice()
    nextTabs.push(tab)
    tabs = nextTabs
    activeTabId = tab.id
    pendingCloseTabId = ""
    renamingTabId = ""
    contextMenuOpen = false
    syncEditorFromActiveTab()
    tabFadeAnim.restart()
    scheduleSave()
    Qt.callLater(function() {
      recomputeLineMetrics()
      editor.forceActiveFocus()
    })
  }

  function requestCloseTab(tabId) {
    if (tabs.length <= 1) return
    syncActiveTabContentFromEditor()
    var target = null
    for (var i = 0; i < tabs.length; i++) {
      if (tabs[i].id === tabId) { target = tabs[i]; break }
    }
    if (!target) return
    if (target.content.trim().length > 0 && pendingCloseTabId !== tabId) {
      pendingCloseTabId = tabId
      return
    }
    confirmCloseTab(tabId)
  }

  function confirmCloseTab(tabId) {
    if (tabs.length <= 1) return
    var nextTabs = []
    var removedIdx = 0
    for (var i = 0; i < tabs.length; i++) {
      if (tabs[i].id === tabId) {
        removedIdx = i
      } else {
        nextTabs.push(tabs[i])
      }
    }
    tabs = nextTabs
    pendingCloseTabId = ""
    if (activeTabId === tabId) {
      var fallback = nextTabs[Math.max(0, removedIdx - 1)]
      activeTabId = fallback.id
      syncEditorFromActiveTab()
      tabFadeAnim.restart()
    }
    scheduleSave()
    triggerActionFeedback(strings.t("toast.deleted"), root.deleteTint, "delete")
    Qt.callLater(function() {
      recomputeLineMetrics()
      editor.forceActiveFocus()
    })
  }

  function commitRenameTab(tabId, newTitle) {
    var clean = String(newTitle || "").trim().slice(0, 40)
    renamingTabId = ""
    if (clean !== "") {
      var nextTabs = tabs.slice()
      for (var i = 0; i < nextTabs.length; i++) {
        if (nextTabs[i].id === tabId) {
          nextTabs[i] = {
            id: nextTabs[i].id,
            title: clean,
            content: nextTabs[i].content,
            updatedAt: Date.now()
          }
          break
        }
      }
      tabs = nextTabs
      scheduleSave()
    }
    Qt.callLater(function() { editor.forceActiveFocus() })
  }

  function copyToClipboard(text) {
    if (!text || text.length === 0) return
    Quickshell.execDetached(["wl-copy", "--", text])
  }

  function currentLineRange() {
    var idx = Math.max(0, cursorLine - 1)
    return Engine.lineRange(editor.text, idx, idx)
  }

  function textForDragOrCopy() {
    if (editor.selectionEnd > editor.selectionStart) {
      return editor.text.slice(editor.selectionStart, editor.selectionEnd)
    }
    var r = currentLineRange()
    return editor.text.slice(r.start, r.end)
  }

  function actionCopy() {
    contextMenuOpen = false
    var txt = textForDragOrCopy()
    if (!txt || txt.length === 0) return
    copyToClipboard(txt)
    triggerActionFeedback(strings.t("toast.copied"), root.copyTint, "copy")
    editor.forceActiveFocus()
  }

  function actionCut() {
    contextMenuOpen = false
    var s = editor.selectionStart
    var e = editor.selectionEnd
    if (e <= s) {
      var r = currentLineRange()
      s = r.start
      e = r.end
    }
    if (e <= s) return
    var txt = editor.text.slice(s, e)
    copyToClipboard(txt)
    editor.remove(s, e)
    syncActiveTabContentFromEditor()
    scheduleSave()
    triggerActionFeedback(strings.t("toast.cut"), root.cutTint, "cut")
    editor.forceActiveFocus()
  }

  function actionPasteAt(insertPos, usePrimary) {
    contextMenuOpen = false
    pasteInsertPos = typeof insertPos === "number" ? insertPos : -1
    if (usePrimary) {
      if (primaryPasteProc.running) return
      primaryPasteProc.running = true
      return
    }
    if (pasteProc.running) return
    pasteProc.running = true
  }

  function insertDroppedText(payload, insertPos) {
    if (!payload || payload.length === 0) return
    var pos = typeof insertPos === "number" ? Math.max(0, Math.min(insertPos, editor.text.length)) : editor.cursorPosition
    editor.insert(pos, payload)
    editor.cursorPosition = pos + payload.length
    syncActiveTabContentFromEditor()
    scheduleSave()
    recomputeLineMetrics()
    triggerActionFeedback(strings.t("toast.droppedIn"), root.pasteTint, "paste")
    editor.forceActiveFocus()
  }

  function changeFontSize(delta) {
    var next = Math.max(10, Math.min(24, fontSize + delta))
    if (next === fontSize) return
    fontSize = next
    scheduleSave()
    Qt.callLater(recomputeLineMetrics)
    triggerActionFeedback(strings.t("toast.fontSize").arg(Math.round(fontSize * 10) / 10), root.accentColor, "copy")
  }

  function actionClearTab() {
    contextMenuOpen = false
    if (editor.text.length === 0) return
    editor.selectAll()
    editor.remove(0, editor.text.length)
    syncActiveTabContentFromEditor()
    scheduleSave()
    recomputeLineMetrics()
    triggerActionFeedback(strings.t("toast.cleared"), root.deleteTint, "delete")
    editor.forceActiveFocus()
  }

  function applyPastedText(clipText) {
    if (!clipText || clipText.length === 0) return
    if (pasteInsertPos >= 0) {
      var pos = Math.max(0, Math.min(pasteInsertPos, editor.text.length))
      editor.insert(pos, clipText)
      editor.cursorPosition = pos + clipText.length
    } else {
      var s = editor.selectionStart
      var e = editor.selectionEnd
      if (e > s) editor.remove(s, e)
      editor.insert(s, clipText)
      editor.cursorPosition = s + clipText.length
    }
    pasteInsertPos = -1
    syncActiveTabContentFromEditor()
    scheduleSave()
    recomputeLineMetrics()
    triggerActionFeedback(strings.t("toast.pasted"), root.pasteTint, "paste")
    editor.forceActiveFocus()
  }

  function actionDelete() {
    contextMenuOpen = false
    var s = editor.selectionStart
    var e = editor.selectionEnd
    if (e <= s) {
      var r = currentLineRange()
      s = r.start
      e = r.end
      if (e < editor.text.length && editor.text.charAt(e) === "\n") e += 1
      else if (s > 0 && editor.text.charAt(s - 1) === "\n") s -= 1
    }
    if (e <= s) return
    editor.remove(s, e)
    syncActiveTabContentFromEditor()
    scheduleSave()
    recomputeLineMetrics()
    triggerActionFeedback(strings.t("toast.deleted"), root.deleteTint, "delete")
    editor.forceActiveFocus()
  }

  function actionNextLine() {
    var total = Engine.countLines(editor.text)
    if (total <= 0) return
    var startIdx = (nextLineCursor >= 0) ? (nextLineCursor + 1) % total : 0
    for (var step = 0; step < total; step++) {
      var idx = (startIdx + step) % total
      var r = Engine.lineRange(editor.text, idx, idx)
      var lineStr = editor.text.slice(r.start, r.end)
      if (lineStr.trim().length > 0) {
        nextLineCursor = idx
        var copied = selectLines(idx, idx)
        copyToClipboard(copied)
        ensureCursorVisible()
        triggerActionFeedback(strings.t("toast.nextLine").arg(idx + 1), root.copyTint, "copy")
        return
      }
    }
  }

  function actionSelectCurrentLine() {
    contextMenuOpen = false
    selectLines(Math.max(0, cursorLine - 1), Math.max(0, cursorLine - 1))
  }

  function saveActiveTabTxt() {
    syncActiveTabContentFromEditor()
    var tab = activeTab()
    var filename = Engine.sanitizeFilename(tab ? tab.title : "uwaisnote")
    var dir = resolvedExportDir()
    var outPath = dir + "/" + filename
    var b64 = Qt.btoa(unescape(encodeURIComponent(editor.text)))
    Quickshell.execDetached([
      "bash", "-c",
      "mkdir -p " + Util.shellQuote(dir) +
      " && printf %s " + Util.shellQuote(b64) + " | base64 -d > " + Util.shellQuote(outPath)
    ])
    triggerActionFeedback(strings.t("toast.savedTxt").arg(filename), root.pasteTint, "paste")
  }

  function applyCaseMode(mode) {
    caseMenuOpen = false
    contextMenuOpen = false
    var s = editor.selectionStart
    var e = editor.selectionEnd
    var hasSel = e > s
    if (hasSel) {
      var replaced = Engine.transformText(editor.text.slice(s, e), mode)
      editor.remove(s, e)
      editor.insert(s, replaced)
      editor.select(s, s + replaced.length)
    } else {
      editor.text = Engine.transformText(editor.text, mode)
    }
    syncActiveTabContentFromEditor()
    scheduleSave()
    recomputeLineMetrics()
    triggerActionFeedback(mode.toUpperCase() + " ✓", root.accentColor, "copy")
    editor.forceActiveFocus()
  }

  function toggleFind(forceOpen) {
    findOpen = (forceOpen !== undefined) ? forceOpen : !findOpen
    if (findOpen) {
      if (editor.selectionEnd > editor.selectionStart && (editor.selectionEnd - editor.selectionStart) < 80) {
        findField.text = editor.text.slice(editor.selectionStart, editor.selectionEnd)
      }
      Qt.callLater(function() {
        findField.forceActiveFocus()
        findField.selectAll()
      })
    } else {
      Qt.callLater(function() { editor.forceActiveFocus() })
    }
  }

  function runFind(prev) {
    var q = findField.text
    if (!q) return
    var hit = prev
      ? Engine.findPrev(editor.text, q, Math.max(0, editor.selectionStart - 1), findCaseSensitive)
      : Engine.findNext(editor.text, q, editor.selectionEnd, findCaseSensitive)
    if (!hit) {
      triggerActionFeedback(strings.t("toast.notFound"), root.cutTint, "cut")
      return
    }
    editor.forceActiveFocus()
    editor.select(hit.start, hit.end)
    ensureCursorVisible()
  }

  function selectLines(lineA, lineB) {
    var range = Engine.lineRange(editor.text, lineA, lineB)
    selectedLineA = lineA
    selectedLineB = lineB
    editor.forceActiveFocus()
    editor.select(range.start, range.end)
    updateCursorStats()
    return editor.text.slice(range.start, range.end)
  }

  function lineFromGutterY(localY) {
    var targetY = localY + editorFlick.contentY
    var list = lineMetrics
    if (!list || list.length === 0) return 0
    for (var i = 0; i < list.length; i++) {
      var item = list[i]
      if (targetY < item.y + item.height) return i
    }
    return list.length - 1
  }

  function recomputeLineMetrics() {
    if (!editor || editor.width <= 0) return
    var txt = editor.text
    var count = Engine.countLines(txt)
    var baseH = Math.max(18, Math.round(fontSize * 1.55))
    var out = []
    for (var i = 0; i < count; i++) {
      var r = Engine.lineRange(txt, i, i)
      var rectStart = editor.positionToRectangle(r.start)
      var rectEnd = editor.positionToRectangle(r.end)
      var h = Math.max(baseH, Math.round((rectEnd.y + rectEnd.height) - rectStart.y))
      out.push({ line: i, y: rectStart.y, height: h })
    }
    lineMetrics = out
  }

  function ensureCursorVisible() {
    var r = editor.cursorRectangle
    if (r.y < editorFlick.contentY) {
      editorFlick.contentY = Math.max(0, r.y)
    } else if (r.y + r.height > editorFlick.contentY + editorFlick.height) {
      editorFlick.contentY = Math.max(0, r.y + r.height - editorFlick.height)
    }
  }

  function updateCursorStats() {
    var pos = editor.cursorPosition
    var lc = Engine.cursorLineCol(editor.text, pos)
    cursorLine = lc.line
    cursorCol = lc.col
    selectionCount = Math.max(0, editor.selectionEnd - editor.selectionStart)
    totalLineCount = Engine.countLines(editor.text)
    totalWordCount = Engine.countWords(editor.text)
    totalCharCount = editor.text.length
  }

  Component.onCompleted: {
    Quickshell.execDetached(["mkdir", "-p", stateDir])
  }

  Timer {
    id: focusPrimeTimer
    interval: 75
    onTriggered: if (root.opened) root.focusPrimed = true
  }

  Timer {
    id: saveTimer
    interval: 150
    onTriggered: root.flushSave()
  }

  Timer {
    id: toastTimer
    interval: 1400
    onTriggered: root.toastText = ""
  }

  SequentialAnimation {
    id: flashAnim
    NumberAnimation {
      target: root
      property: "actionFlashStrength"
      from: 0
      to: 1
      duration: Style.duration(90)
      easing.type: Easing.OutCubic
    }
    NumberAnimation {
      target: root
      property: "actionFlashStrength"
      from: 1
      to: 0
      duration: Style.duration(260)
      easing.type: Easing.OutCubic
    }
  }

  SequentialAnimation {
    id: sweepAnim
    NumberAnimation {
      target: root
      property: "sweepProgress"
      from: 0
      to: 1
      duration: Style.duration(240)
      easing.type: Easing.OutCubic
    }
    PropertyAction {
      target: root
      property: "sweepProgress"
      value: 0
    }
  }

  SequentialAnimation {
    id: cutShakeAnim
    NumberAnimation { target: root; property: "toastOffsetX"; to: -6; duration: Style.duration(50) }
    NumberAnimation { target: root; property: "toastOffsetX"; to: 5; duration: Style.duration(60) }
    NumberAnimation { target: root; property: "toastOffsetX"; to: -3; duration: Style.duration(50) }
    NumberAnimation { target: root; property: "toastOffsetX"; to: 0; duration: Style.duration(50) }
  }

  SequentialAnimation {
    id: popToastAnim
    NumberAnimation { target: root; property: "toastScalePop"; from: 0.84; to: 1.08; duration: Style.duration(110); easing.type: Easing.OutCubic }
    NumberAnimation { target: root; property: "toastScalePop"; to: 1.0; duration: Style.duration(110); easing.type: Easing.OutCubic }
  }

  NumberAnimation {
    id: tabFadeAnim
    target: root
    property: "editorSwitchOpacity"
    from: 0.58
    to: 1.0
    duration: Style.duration(140)
    easing.type: Easing.OutCubic
  }

  Process {
    id: pasteProc
    command: ["wl-paste", "-n"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyPastedText(text)
    }
  }

  Process {
    id: primaryPasteProc
    command: ["bash", "-c", "wl-paste -p -n 2>/dev/null || wl-paste -n 2>/dev/null"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.applyPastedText(text)
    }
  }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: false
    atomicWrites: true
    printErrors: false
    onLoaded: root.loadState(text())
    onLoadFailed: root.loadState("")
  }

  // Always-On-Top Click-Through Translucent Wayland Overlay
  PanelWindow {
    id: overlayWin
    screen: root.targetScreen
    visible: root.opened || card.opacity > 0.01
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore

    WlrLayershell.namespace: "uwaisnote-overlay"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: root.opened && !root.draggingOut
      ? (root.focusPrimed ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.Exclusive)
      : WlrKeyboardFocus.None

    anchors {
      top: true
      bottom: true
      left: true
      right: true
    }

    // Everything outside `card` passes 100% of clicks/typing straight to Chrome!
    mask: Region {
      item: root.opened ? card : null
    }

    readonly property real screenW: screen ? screen.width : 1280
    readonly property real screenH: screen ? screen.height : 720
    readonly property real barThickness: root.bar ? root.bar.barSize : 28
    readonly property real clampedW: Math.max(380, Math.min(screenW - Style.gapsOut * 2, root.cardWidth))
    readonly property real clampedH: Math.max(300, Math.min(screenH - barThickness - Style.gapsOut * 2, root.cardHeight))
    readonly property real defaultX: Math.max(Style.gapsOut, screenW - clampedW - Style.gapsOut)
    readonly property real defaultY: barThickness + Style.gapsOut
    readonly property real clampedX: Math.max(8, Math.min(screenW - clampedW - 8, root.cardX >= 0 ? root.cardX : defaultX))
    readonly property real clampedY: Math.max(8, Math.min(screenH - clampedH - 8, root.cardY >= 0 ? root.cardY : defaultY))

    Rectangle {
      id: card
      x: overlayWin.clampedX
      y: overlayWin.clampedY + (1 - shown) * -10
      width: overlayWin.clampedW
      height: overlayWin.clampedH
      radius: Style.cornerRadius
      clip: true

      color: Util.alpha(Commons.Color.popups.background, root.bgOpacity)
      Behavior on color {
        ColorAnimation {
          duration: Style.duration(180)
          easing.type: Easing.OutCubic
        }
      }

      border.width: Math.max(1, Style.space(1.5) + root.actionFlashStrength * 1.2)
      border.color: Qt.tint(
        Util.alpha(root.accentColor, 0.55),
        Util.alpha(root.actionFlashColor, root.actionFlashStrength * 0.90)
      )

      property real shown: root.opened ? 1 : 0
      Behavior on shown {
        NumberAnimation {
          duration: Style.duration(root.opened ? 180 : 120)
          easing.type: Easing.Bezier
          easing.bezierCurve: Style.easeOut
        }
      }
      opacity: shown
      transform: Scale {
        origin.x: card.width / 2
        origin.y: 0
        xScale: 0.96 + 0.04 * card.shown
        yScale: 0.96 + 0.04 * card.shown
      }

      // Top & bottom color-coded animated shimmer sweep
      Rectangle {
        visible: root.sweepProgress > 0
        anchors.top: parent.top
        x: root.sweepDir > 0 ? 0 : parent.width * (1 - root.sweepProgress)
        width: parent.width * root.sweepProgress
        height: 2
        color: root.actionFlashColor
        opacity: 1 - root.sweepProgress * 0.35
        z: 30
      }

      Rectangle {
        visible: root.sweepProgress > 0
        anchors.bottom: parent.bottom
        x: root.sweepDir > 0 ? parent.width * (1 - root.sweepProgress) : 0
        width: parent.width * root.sweepProgress
        height: 2
        color: root.actionFlashColor
        opacity: 1 - root.sweepProgress * 0.35
        z: 30
      }

      Item {
        id: cardInner
        anchors.fill: parent
        anchors.margins: Style.spacing.popupPadding

        // ---- Header Bar (Draggable to reposition anywhere on screen) ----
        Item {
          id: headerBar
          anchors.top: parent.top
          anchors.left: parent.left
          anchors.right: parent.right
          height: Math.max(Style.space(28), headerBtns.implicitHeight)

          MouseArea {
            anchors.left: parent.left
            anchors.right: headerBtns.left
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            cursorShape: Qt.SizeAllCursor
            property real startGlobalX: 0
            property real startGlobalY: 0
            property real origCardX: 0
            property real origCardY: 0

            onPressed: function(mouse) {
              var pt = mapToItem(overlayWin.contentItem, mouse.x, mouse.y)
              startGlobalX = pt.x
              startGlobalY = pt.y
              origCardX = overlayWin.clampedX
              origCardY = overlayWin.clampedY
            }
            onPositionChanged: function(mouse) {
              if (!pressed) return
              var pt = mapToItem(overlayWin.contentItem, mouse.x, mouse.y)
              root.cardX = Math.max(8, Math.min(overlayWin.screenW - card.width - 8, origCardX + (pt.x - startGlobalX)))
              root.cardY = Math.max(8, Math.min(overlayWin.screenH - card.height - 8, origCardY + (pt.y - startGlobalY)))
            }
            onReleased: root.scheduleSave()
          }

          Text {
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            text: "⠿ " + strings.t("header.title")
            color: root.accentColor
            font.family: root.contentFontFamily
            font.pixelSize: Style.font.subtitle
            font.bold: true
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Row {
            id: headerBtns
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(3)

            Button {
              text: "◐ " + Math.round(root.bgOpacity * 100) + "%"
              tooltipText: strings.t("header.opacityTooltip")
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(4)
              foreground: root.contentForeground
              accent: root.accentColor
              onClicked: root.cycleOpacity()
            }

            Button {
              text: "⚡ " + strings.t("header.quick")
              tooltipText: strings.t("header.quickTooltip")
              active: root.quickCopy
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(4)
              foreground: root.contentForeground
              accent: root.accentColor
              onClicked: root.toggleQuickCopy()
            }

            Button {
              text: "AA"
              tooltipText: strings.t("header.case")
              active: root.caseMenuOpen
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(4)
              foreground: root.contentForeground
              accent: root.accentColor
              onClicked: root.caseMenuOpen = !root.caseMenuOpen
            }

            Button {
              text: strings.t("header.find")
              active: root.findOpen
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(4)
              foreground: root.contentForeground
              accent: root.accentColor
              onClicked: root.toggleFind()
            }

            Button {
              text: strings.t("header.save")
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(4)
              foreground: root.contentForeground
              accent: root.accentColor
              onClicked: root.saveActiveTabTxt()
            }

            Button {
              text: "?"
              tooltipText: strings.t("header.guideTooltip")
              active: root.guideOpen
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(4)
              foreground: root.accentColor
              accent: root.accentColor
              onClicked: root.guideOpen = !root.guideOpen
            }

            PanelActionButton {
              iconText: "󰅖"
              tooltipText: strings.t("header.close")
              foreground: root.contentForeground
              hoverColor: root.urgentColor
              onClicked: root.close()
            }
          }
        }

        // ---- Mouse Edit, Next-Line & Wayland Drag-to-Browser Strip ----
        Item {
          id: editStrip
          anchors.top: headerBar.bottom
          anchors.topMargin: Style.space(5)
          anchors.left: parent.left
          anchors.right: parent.right
          height: Math.max(Style.space(26), editBtnsRow.implicitHeight)

          Row {
            id: editBtnsRow
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(3)

            Button {
              text: "↶"
              tooltipText: strings.t("edit.undo")
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(3)
              foreground: root.contentForeground
              onClicked: { editor.undo(); root.triggerActionFeedback(strings.t("toast.undo"), root.accentColor, "copy"); editor.forceActiveFocus() }
            }

            Button {
              text: "↷"
              tooltipText: strings.t("edit.redo")
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(3)
              foreground: root.contentForeground
              onClicked: { editor.redo(); root.triggerActionFeedback(strings.t("toast.redo"), root.accentColor, "copy"); editor.forceActiveFocus() }
            }

            Button {
              text: "❐ " + strings.t("edit.copy")
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(3)
              foreground: root.copyTint
              accent: root.copyTint
              onClicked: root.actionCopy()
            }

            Button {
              text: "✂ " + strings.t("edit.cut")
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(3)
              foreground: root.cutTint
              accent: root.cutTint
              onClicked: root.actionCut()
            }

            Button {
              text: "📋 " + strings.t("edit.paste")
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(3)
              foreground: root.pasteTint
              accent: root.pasteTint
              onClicked: root.actionPasteAt(-1, false)
            }

            Button {
              text: "✕ " + strings.t("edit.delete")
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(3)
              foreground: root.deleteTint
              accent: root.deleteTint
              onClicked: root.actionDelete()
            }

            Button {
              text: strings.t("edit.all")
              tooltipText: strings.t("edit.allTooltip")
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(3)
              foreground: root.contentForeground
              accent: root.accentColor
              onClicked: { editor.selectAll(); root.triggerActionFeedback(strings.t("toast.selectAll"), root.copyTint, "copy"); editor.forceActiveFocus() }
            }

            Button {
              text: "⏭ " + strings.t("edit.nextLine")
              tooltipText: strings.t("edit.nextLineTooltip")
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(3)
              foreground: root.accentColor
              accent: root.accentColor
              onClicked: root.actionNextLine()
            }
          }

          // Toolbar Wayland Drag Handle (plus direct drag from selected text inside editor!)
          Rectangle {
            id: dragPill
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: editBtnsRow.implicitHeight
            width: dragLabel.implicitWidth + Style.space(14)
            radius: Math.min(5, Style.cornerRadius)
            color: dragMouse.containsMouse || root.draggingOut
              ? Util.alpha(root.accentColor, 0.30)
              : Util.alpha(root.accentColor, 0.14)
            border.width: Style.spacing.hairline
            border.color: root.accentColor
            scale: dragMouse.pressed ? 0.94 : 1.0

            Behavior on scale {
              NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic }
            }
            Behavior on color {
              ColorAnimation { duration: Style.duration(120); easing.type: Easing.OutCubic }
            }

            Text {
              id: dragLabel
              textFormat: Text.PlainText
              renderType: Text.NativeRendering
              anchors.centerIn: parent
              text: root.selectionCount > 0
                ? strings.t("edit.drag") + " (" + root.selectionCount + ")"
                : strings.t("edit.drag")
              color: root.contentForeground
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            // Shared Wayland Drag proxy (used by both toolbar pill AND direct selection drag!)
            Item {
              id: dragProxy
              anchors.fill: parent
              Drag.dragType: Drag.Automatic
              Drag.supportedActions: Qt.CopyAction
              Drag.proposedAction: Qt.CopyAction
              Drag.onDragFinished: {
                dragProxy.Drag.active = false
                root.draggingOut = false
                root.triggerActionFeedback(strings.t("toast.dropped"), root.pasteTint, "drop")
              }
            }

            MouseArea {
              id: dragMouse
              anchors.fill: parent
              hoverEnabled: true
              acceptedButtons: Qt.LeftButton
              cursorShape: Qt.OpenHandCursor
              property bool armed: false
              property real pressX: 0
              property real pressY: 0

              onPressed: function(mouse) {
                armed = true
                pressX = mouse.x
                pressY = mouse.y
              }

              onPositionChanged: function(mouse) {
                if (!armed || !pressed) return
                if (Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) < 6) return
                armed = false
                var payload = root.textForDragOrCopy()
                if (!payload || payload.length === 0) return
                dragProxy.Drag.mimeData = ({ "text/plain": payload })
                root.draggingOut = true
                dragProxy.Drag.active = true
              }

              onReleased: armed = false
              onCanceled: {
                armed = false
                root.draggingOut = false
              }
            }
          }
        }

        // ---- Case Transform Strip (AA) ----
        Row {
          id: caseStrip
          visible: root.caseMenuOpen
          anchors.top: editStrip.bottom
          anchors.topMargin: visible ? Style.space(5) : 0
          anchors.left: parent.left
          anchors.right: parent.right
          height: visible ? implicitHeight : 0
          spacing: Style.space(4)

          Button { text: strings.t("case.upper"); bordered: true; fontSize: Style.font.caption; horizontalPadding: Style.space(8); verticalPadding: Style.space(3); foreground: root.contentForeground; accent: root.accentColor; onClicked: root.applyCaseMode("upper") }
          Button { text: strings.t("case.lower"); bordered: true; fontSize: Style.font.caption; horizontalPadding: Style.space(8); verticalPadding: Style.space(3); foreground: root.contentForeground; accent: root.accentColor; onClicked: root.applyCaseMode("lower") }
          Button { text: strings.t("case.title"); bordered: true; fontSize: Style.font.caption; horizontalPadding: Style.space(8); verticalPadding: Style.space(3); foreground: root.contentForeground; accent: root.accentColor; onClicked: root.applyCaseMode("title") }
          Button { text: strings.t("case.trim"); bordered: true; fontSize: Style.font.caption; horizontalPadding: Style.space(8); verticalPadding: Style.space(3); foreground: root.contentForeground; accent: root.accentColor; onClicked: root.applyCaseMode("trim") }
        }

        // ---- Multi-Tab Bar ----
        Item {
          id: tabBar
          anchors.top: caseStrip.bottom
          anchors.topMargin: Style.space(5)
          anchors.left: parent.left
          anchors.right: parent.right
          height: Style.space(28)

          Flickable {
            id: tabsFlick
            anchors.left: parent.left
            anchors.right: addTabBtn.left
            anchors.rightMargin: Style.space(4)
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            contentWidth: tabsRow.implicitWidth
            clip: true
            interactive: contentWidth > width

            Row {
              id: tabsRow
              height: tabsFlick.height
              spacing: Style.space(4)

              Repeater {
                model: root.tabs

                Rectangle {
                  id: tabItem
                  required property var modelData
                  readonly property bool isActive: modelData.id === root.activeTabId
                  readonly property bool isRenaming: modelData.id === root.renamingTabId

                  height: tabsRow.height
                  width: isRenaming
                    ? Style.space(115)
                    : Math.max(Style.space(76), Math.min(Style.space(150), tabLabel.implicitWidth + (root.tabs.length > 1 ? Style.space(34) : Style.space(20))))
                  radius: Math.min(4, Style.cornerRadius)
                  color: isActive ? Util.alpha(root.accentColor, 0.22) : Util.alpha(root.contentForeground, 0.06)
                  border.width: Style.spacing.hairline
                  border.color: isActive ? Util.alpha(root.accentColor, 0.70) : Util.alpha(root.contentForeground, 0.16)

                  Behavior on color {
                    ColorAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
                  }

                  Rectangle {
                    anchors.bottom: parent.bottom
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: tabItem.isActive ? parent.width - Style.space(10) : 0
                    height: 2
                    radius: 1
                    color: root.accentColor
                    Behavior on width {
                      NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
                    }
                  }

                  MouseArea {
                    anchors.fill: parent
                    acceptedButtons: Qt.LeftButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.switchTab(tabItem.modelData.id)
                    onDoubleClicked: {
                      root.renamingTabId = tabItem.modelData.id
                      Qt.callLater(function() {
                        renameInput.forceActiveFocus()
                        renameInput.selectAll()
                      })
                    }
                  }

                  Text {
                    id: tabLabel
                    visible: !tabItem.isRenaming
                    textFormat: Text.PlainText
                    renderType: Text.QtRendering
                    text: tabItem.modelData.title
                    color: tabItem.isActive ? root.contentForeground : root.contentMuted
                    font.family: root.editorFontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: tabItem.isActive
                    elide: Text.ElideRight
                    anchors.left: parent.left
                    anchors.leftMargin: Style.space(8)
                    anchors.right: closeTabBtn.visible ? closeTabBtn.left : parent.right
                    anchors.rightMargin: Style.space(4)
                    anchors.verticalCenter: parent.verticalCenter
                  }

                  TextField {
                    id: renameInput
                    visible: tabItem.isRenaming
                    anchors.fill: parent
                    anchors.margins: Style.space(2)
                    text: tabItem.modelData.title
                    font.pixelSize: Style.font.caption
                    horizontalPadding: Style.space(4)
                    verticalPadding: Style.space(1)
                    foreground: root.contentForeground
                    accent: root.accentColor
                    onAccepted: root.commitRenameTab(tabItem.modelData.id, text)
                    Keys.onEscapePressed: {
                      root.renamingTabId = ""
                      editor.forceActiveFocus()
                    }
                    onActiveFocusChanged: {
                      if (!activeFocus && tabItem.isRenaming) root.commitRenameTab(tabItem.modelData.id, text)
                    }
                  }

                  Text {
                    id: closeTabBtn
                    visible: !tabItem.isRenaming && root.tabs.length > 1
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    text: "×"
                    color: closeMouse.containsMouse ? root.urgentColor : root.contentMuted
                    font.pixelSize: Style.font.body
                    scale: closeMouse.containsMouse ? 1.15 : 1.0
                    anchors.right: parent.right
                    anchors.rightMargin: Style.space(6)
                    anchors.verticalCenter: parent.verticalCenter
                    Behavior on scale {
                      NumberAnimation { duration: Style.duration(100); easing.type: Easing.OutCubic }
                    }

                    MouseArea {
                      id: closeMouse
                      anchors.fill: parent
                      anchors.margins: -Style.space(4)
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: root.requestCloseTab(tabItem.modelData.id)
                    }
                  }
                }
              }
            }
          }

          PanelActionButton {
            id: addTabBtn
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            iconText: "󰐕"
            tooltipText: strings.t("tab.add")
            foreground: root.accentColor
            onClicked: root.addTab()
          }
        }

        // ---- Inline Close-Tab Confirmation ----
        Rectangle {
          id: confirmBar
          visible: root.pendingCloseTabId !== ""
          anchors.top: tabBar.bottom
          anchors.topMargin: visible ? Style.space(5) : 0
          anchors.left: parent.left
          anchors.right: parent.right
          height: visible ? Style.space(30) : 0
          radius: Math.min(4, Style.cornerRadius)
          color: Util.alpha(root.urgentColor, 0.22)
          border.width: Style.spacing.hairline
          border.color: Util.alpha(root.urgentColor, 0.55)

          Text {
            textFormat: Text.PlainText
            renderType: Text.QtRendering
            text: {
              var name = ""
              for (var i = 0; i < root.tabs.length; i++) {
                if (root.tabs[i].id === root.pendingCloseTabId) { name = root.tabs[i].title; break }
              }
              return strings.t("tab.closeConfirm").arg(name)
            }
            color: root.contentForeground
            font.family: root.editorFontFamily
            font.pixelSize: Style.font.caption
            anchors.left: parent.left
            anchors.leftMargin: Style.space(8)
            anchors.right: confirmBtns.left
            anchors.rightMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
          }

          Row {
            id: confirmBtns
            anchors.right: parent.right
            anchors.rightMargin: Style.space(6)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(4)

            Button { text: strings.t("action.cancel"); bordered: true; fontSize: Style.font.caption; horizontalPadding: Style.space(6); verticalPadding: Style.space(2); foreground: root.contentForeground; onClicked: root.pendingCloseTabId = "" }
            Button { text: strings.t("action.close"); bordered: true; fontSize: Style.font.caption; horizontalPadding: Style.space(6); verticalPadding: Style.space(2); foreground: root.urgentColor; accent: root.urgentColor; onClicked: root.confirmCloseTab(root.pendingCloseTabId) }
          }
        }

        // ---- Inline Find Bar (Ctrl+F) ----
        Item {
          id: findBar
          visible: root.findOpen
          anchors.top: confirmBar.bottom
          anchors.topMargin: visible ? Style.space(5) : 0
          anchors.left: parent.left
          anchors.right: parent.right
          height: visible ? Math.max(Style.space(28), findField.implicitHeight) : 0

          TextField {
            id: findField
            anchors.left: parent.left
            anchors.right: findBtns.left
            anchors.rightMargin: Style.space(4)
            anchors.verticalCenter: parent.verticalCenter
            placeholderText: strings.t("find.placeholder")
            font.pixelSize: Style.font.caption
            verticalPadding: Style.space(3)
            foreground: root.contentForeground
            accent: root.accentColor
            onAccepted: root.runFind(false)
            Keys.onEscapePressed: root.toggleFind(false)
          }

          Row {
            id: findBtns
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(3)

            Button { text: strings.t("find.case"); active: root.findCaseSensitive; bordered: true; fontSize: Style.font.caption; horizontalPadding: Style.space(6); verticalPadding: Style.space(3); foreground: root.contentForeground; accent: root.accentColor; onClicked: root.findCaseSensitive = !root.findCaseSensitive }
            Button { text: "↑"; bordered: true; fontSize: Style.font.caption; horizontalPadding: Style.space(6); verticalPadding: Style.space(3); foreground: root.contentForeground; onClicked: root.runFind(true) }
            Button { text: "↓"; bordered: true; fontSize: Style.font.caption; horizontalPadding: Style.space(6); verticalPadding: Style.space(3); foreground: root.contentForeground; onClicked: root.runFind(false) }
            Button { text: "✕"; bordered: true; fontSize: Style.font.caption; horizontalPadding: Style.space(6); verticalPadding: Style.space(3); foreground: root.contentForeground; onClicked: root.toggleFind(false) }
          }
        }

        // ---- Main Editor + Windows-Style Left Margin Gutter ----
        Rectangle {
          id: editorBox
          anchors.top: findBar.bottom
          anchors.topMargin: Style.space(5)
          anchors.bottom: statusBar.top
          anchors.bottomMargin: Style.space(5)
          anchors.left: parent.left
          anchors.right: parent.right
          radius: Math.min(6, Style.cornerRadius)
          color: Util.alpha(Commons.Color.background, Math.min(0.82, root.bgOpacity * 0.72))
          border.width: Style.spacing.hairline
          border.color: editor.activeFocus
            ? Qt.tint(Util.alpha(root.accentColor, 0.65), Util.alpha(root.actionFlashColor, root.actionFlashStrength * 0.85))
            : Util.alpha(root.contentForeground, 0.22)
          clip: true

          Behavior on color {
            ColorAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic }
          }

          Row {
            anchors.fill: parent
            opacity: root.editorSwitchOpacity

            // Left Selection Gutter (hover shows ↗; click selects entire line)
            Item {
              id: gutterClip
              width: Style.space(48)
              height: parent.height
              clip: true

              Rectangle {
                anchors.fill: parent
                color: Util.alpha(Commons.Color.background, Math.min(0.85, root.bgOpacity * 0.45))
              }

              Rectangle {
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                width: Style.spacing.hairline
                color: Util.alpha(root.contentForeground, 0.16)
              }

              Repeater {
                model: root.lineMetrics

                Rectangle {
                  id: gutterRow
                  required property var modelData
                  readonly property int lineIdx: modelData.line
                  readonly property int selMin: root.selectedLineA < 0 ? -1 : Math.min(root.selectedLineA, root.selectedLineB)
                  readonly property int selMax: root.selectedLineA < 0 ? -1 : Math.max(root.selectedLineA, root.selectedLineB)
                  readonly property bool isSel: selMin >= 0 && lineIdx >= selMin && lineIdx <= selMax
                  readonly property bool isHot: root.hoveredGutterLine === lineIdx

                  x: 0
                  y: modelData.y - editorFlick.contentY
                  width: gutterClip.width - Style.spacing.hairline
                  height: modelData.height
                  color: (isSel || isHot) ? Util.alpha(root.accentColor, isSel ? 0.30 : 0.16) : "transparent"

                  Behavior on color {
                    ColorAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic }
                  }

                  Text {
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    text: gutterRow.isHot ? "↗ " + (gutterRow.lineIdx + 1) : String(gutterRow.lineIdx + 1)
                    color: (gutterRow.isSel || gutterRow.isHot) ? root.accentColor : root.contentMuted
                    font.family: root.contentFontFamily
                    font.pixelSize: Math.max(9, root.fontSize - 2)
                    font.bold: gutterRow.isSel || gutterRow.isHot
                    anchors.right: parent.right
                    anchors.rightMargin: gutterRow.isHot ? Style.space(4) : Style.space(6)
                    anchors.top: parent.top
                    Behavior on anchors.rightMargin {
                      NumberAnimation { duration: Style.duration(90); easing.type: Easing.OutCubic }
                    }
                  }
                }
              }

              MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton
                cursorShape: Qt.ArrowCursor

                onExited: root.hoveredGutterLine = -1

                onPositionChanged: function(mouse) {
                  var idx = root.lineFromGutterY(mouse.y)
                  root.hoveredGutterLine = idx
                  if (pressed && root.dragAnchorLine >= 0) {
                    root.selectLines(root.dragAnchorLine, idx)
                  }
                }

                onPressed: function(mouse) {
                  root.contextMenuOpen = false
                  var idx = root.lineFromGutterY(mouse.y)
                  root.hoveredGutterLine = idx
                  root.dragAnchorLine = idx
                  root.nextLineCursor = idx
                  root.selectLines(idx, idx)
                }

                onReleased: function(mouse) {
                  if (root.dragAnchorLine < 0) return
                  var idx = root.lineFromGutterY(mouse.y)
                  var copied = root.selectLines(root.dragAnchorLine, idx)
                  root.dragAnchorLine = -1
                  if (root.quickCopy && copied.length > 0) {
                    root.copyToClipboard(copied)
                    root.triggerActionFeedback(strings.t("toast.copied"), root.copyTint, "copy")
                  }
                }

                onCanceled: root.dragAnchorLine = -1

                onDoubleClicked: function(mouse) {
                  var idx = root.lineFromGutterY(mouse.y)
                  var copied = root.selectLines(idx, idx)
                  if (copied.length > 0) {
                    root.copyToClipboard(copied)
                    root.triggerActionFeedback(strings.t("toast.lineCopied"), root.copyTint, "copy")
                  }
                }
              }
            }

            // Scrollable Multi-Line Editor (Hindi/Urdu HarfBuzz QtRendering + Direct Selection Drag!)
            Flickable {
              id: editorFlick
              width: parent.width - gutterClip.width
              height: parent.height
              contentWidth: root.wordWrap ? width : Math.max(width, editor.contentWidth + Style.space(20))
              contentHeight: Math.max(height, editor.contentHeight + Style.space(20))
              clip: true
              boundsBehavior: Flickable.StopAtBounds

              TextEdit {
                id: editor
                width: root.wordWrap ? editorFlick.width : Math.max(editorFlick.width, contentWidth + Style.space(20))
                height: Math.max(editorFlick.height, contentHeight + Style.space(20))
                padding: Style.space(8)
                color: root.contentForeground
                opacity: 1.0
                selectionColor: Util.alpha(root.accentColor, 0.38)
                selectedTextColor: root.contentForeground
                font.family: root.editorFontFamily
                font.pixelSize: root.fontSize
                font.hintingPreference: Font.PreferNoHinting
                // QtRendering uses HarfBuzz OpenType shaping so Devanagari matras & Urdu join cleanly!
                renderType: TextEdit.QtRendering
                wrapMode: root.wordWrap ? TextEdit.Wrap : TextEdit.NoWrap
                selectByMouse: true
                focus: true

                Text {
                  textFormat: Text.PlainText
                  renderType: Text.QtRendering
                  visible: editor.text.length === 0
                  text: strings.t("editor.placeholder")
                  color: root.contentMuted
                  opacity: 0.72
                  font: editor.font
                  anchors.left: parent.left
                  anchors.top: parent.top
                  anchors.margins: editor.padding
                }

                // Direct Drag-From-Selection + Right-click Menu + Middle-click Paste
                MouseArea {
                  anchors.fill: parent
                  hoverEnabled: true
                  propagateComposedEvents: true
                  acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

                  property bool hoveringSelection: false
                  property bool selDragArmed: false
                  property bool selDragStarted: false
                  property real pressX: 0
                  property real pressY: 0
                  property string selDragPayload: ""

                  cursorShape: hoveringSelection ? Qt.OpenHandCursor : Qt.IBeamCursor

                  function isInsideSelection(pos) {
                    return editor.selectionEnd > editor.selectionStart && pos >= editor.selectionStart && pos < editor.selectionEnd
                  }

                  onExited: hoveringSelection = false

                  onPositionChanged: function(mouse) {
                    if (!pressed) {
                      hoveringSelection = isInsideSelection(editor.positionAt(mouse.x, mouse.y))
                      mouse.accepted = false
                      return
                    }
                    if (!selDragArmed) {
                      mouse.accepted = false
                      return
                    }
                    if (Math.abs(mouse.x - pressX) + Math.abs(mouse.y - pressY) < 6) return
                    selDragArmed = false
                    selDragStarted = true
                    if (selDragPayload.length > 0) {
                      dragProxy.Drag.mimeData = ({ "text/plain": selDragPayload })
                      root.draggingOut = true
                      dragProxy.Drag.active = true
                    }
                  }

                  onPressed: function(mouse) {
                    root.contextMenuOpen = false
                    if (mouse.button === Qt.MiddleButton) {
                      root.actionPasteAt(editor.positionAt(mouse.x, mouse.y), true)
                      mouse.accepted = true
                      return
                    }
                    if (mouse.button === Qt.RightButton) {
                      root.contextMenuX = Math.max(4, Math.min(editorBox.width - Style.space(148), gutterClip.width + mouse.x - editorFlick.contentX))
                      root.contextMenuY = Math.max(4, Math.min(editorBox.height - Style.space(215), mouse.y - editorFlick.contentY))
                      root.contextMenuOpen = true
                      mouse.accepted = true
                      return
                    }
                    if (mouse.button === Qt.LeftButton) {
                      var pos = editor.positionAt(mouse.x, mouse.y)
                      if (isInsideSelection(pos)) {
                        selDragArmed = true
                        selDragStarted = false
                        pressX = mouse.x
                        pressY = mouse.y
                        selDragPayload = editor.selectedText
                        mouse.accepted = true
                        return
                      }
                      selDragArmed = false
                      mouse.accepted = false
                    }
                  }

                  onReleased: function(mouse) {
                    if (selDragArmed && !selDragStarted) {
                      editor.cursorPosition = editor.positionAt(mouse.x, mouse.y)
                      editor.forceActiveFocus()
                    }
                    selDragArmed = false
                    selDragStarted = false
                  }

                  onCanceled: {
                    selDragArmed = false
                    selDragStarted = false
                  }
                }

                onTextChanged: {
                  if (!root.stateLoaded) return
                  root.selectedLineA = -1
                  root.selectedLineB = -1
                  root.syncActiveTabContentFromEditor()
                  root.updateCursorStats()
                  root.scheduleSave()
                  Qt.callLater(root.recomputeLineMetrics)
                }

                onWidthChanged: Qt.callLater(root.recomputeLineMetrics)
                onCursorPositionChanged: root.updateCursorStats()
                onSelectionStartChanged: root.updateCursorStats()
                onSelectionEndChanged: root.updateCursorStats()
                onCursorRectangleChanged: root.ensureCursorVisible()

                Keys.onPressed: function(event) {
                  if (event.key === Qt.Key_Escape) {
                    if (root.guideOpen) root.guideOpen = false
                    else if (root.contextMenuOpen) root.contextMenuOpen = false
                    else if (root.pendingCloseTabId !== "") root.pendingCloseTabId = ""
                    else if (root.caseMenuOpen) root.caseMenuOpen = false
                    else if (root.findOpen) root.toggleFind(false)
                    else root.close()
                    event.accepted = true
                    return
                  }
                  if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_Z) {
                    if (event.modifiers & Qt.ShiftModifier) {
                      editor.redo()
                      root.triggerActionFeedback(strings.t("toast.redo"), root.accentColor, "copy")
                    } else {
                      editor.undo()
                      root.triggerActionFeedback(strings.t("toast.undo"), root.accentColor, "copy")
                    }
                    event.accepted = true
                    return
                  }
                  if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_R || event.key === Qt.Key_Y)) {
                    editor.redo()
                    root.triggerActionFeedback(strings.t("toast.redo"), root.accentColor, "copy")
                    event.accepted = true
                    return
                  }
                  if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_D) {
                    root.actionDelete()
                    event.accepted = true
                    return
                  }
                  if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_A) {
                    editor.selectAll()
                    root.triggerActionFeedback(strings.t("toast.selectAll"), root.copyTint, "copy")
                    event.accepted = true
                    return
                  }
                  if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal)) {
                    root.changeFontSize(1)
                    event.accepted = true
                    return
                  }
                  if ((event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_Minus || event.key === Qt.Key_Underscore)) {
                    root.changeFontSize(-1)
                    event.accepted = true
                    return
                  }
                  if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_0) {
                    root.fontSize = 13.5
                    root.scheduleSave()
                    Qt.callLater(root.recomputeLineMetrics)
                    root.triggerActionFeedback(strings.t("toast.fontSize").arg("13.5"), root.accentColor, "copy")
                    event.accepted = true
                    return
                  }
                  if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_S) {
                    root.saveActiveTabTxt()
                    event.accepted = true
                    return
                  }
                  if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_F) {
                    root.toggleFind(true)
                    event.accepted = true
                    return
                  }
                  if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_C && editor.selectionEnd > editor.selectionStart) {
                    root.actionCopy()
                    event.accepted = true
                    return
                  }
                  if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_X && editor.selectionEnd > editor.selectionStart) {
                    root.actionCut()
                    event.accepted = true
                    return
                  }
                  if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_V) {
                    root.actionPasteAt(-1, false)
                    event.accepted = true
                    return
                  }
                  if (event.key === Qt.Key_Tab) {
                    var s = editor.selectionStart
                    var e = editor.selectionEnd
                    if (e > s) editor.remove(s, e)
                    editor.insert(s, "    ")
                    event.accepted = true
                  }
                }
              }
            }
          }

          // Two-way Drag & Drop target (accepts text/URLs dragged from Terminal, Chrome, or Files)
          DropArea {
            id: externalDropArea
            anchors.fill: parent
            z: 12

            onEntered: function(drag) {
              if (root.draggingOut) return
              if (drag.hasText || drag.hasUrls || (drag.formats && drag.formats.length > 0)) {
                drag.acceptProposedAction()
                root.dropHovering = true
              }
            }
            onPositionChanged: function(drag) {
              if (root.draggingOut) return
              if (drag.hasText || drag.hasUrls || (drag.formats && drag.formats.length > 0)) {
                drag.acceptProposedAction()
              }
            }
            onExited: root.dropHovering = false
            onDropped: function(drop) {
              root.dropHovering = false
              if (root.draggingOut) return
              var payload = ""
              if (drop.hasText && drop.text) {
                payload = String(drop.text)
              } else if (typeof drop.getDataAsString === "function") {
                payload = String(drop.getDataAsString("text/plain") || "")
              }
              if ((!payload || payload.length === 0) && drop.hasUrls && drop.urls && drop.urls.length > 0) {
                var urls = []
                for (var i = 0; i < drop.urls.length; i++) {
                  urls.push(String(drop.urls[i]).replace(/^file:\/\//, ""))
                }
                payload = urls.join("\n")
              }
              if (!payload || payload.length === 0) return
              drop.acceptProposedAction()
              var pt = externalDropArea.mapToItem(editor, drop.x, drop.y)
              var dropPos = editor.positionAt(pt.x, pt.y)
              root.insertDroppedText(payload, dropPos)
            }
          }

          // Animated Drop-In Overlay Indicator
          Rectangle {
            visible: opacity > 0.01
            opacity: root.dropHovering ? 1 : 0
            anchors.fill: parent
            anchors.margins: 2
            radius: Math.min(5, Style.cornerRadius)
            color: Util.alpha(root.pasteTint, 0.16)
            border.width: 2
            border.color: root.pasteTint
            z: 27
            Behavior on opacity {
              NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic }
            }

            Rectangle {
              anchors.centerIn: parent
              width: dropBannerTxt.implicitWidth + Style.space(22)
              height: dropBannerTxt.implicitHeight + Style.space(10)
              radius: Math.min(6, Style.cornerRadius)
              color: Util.alpha(Commons.Color.popups.background, 0.94)
              border.width: 1
              border.color: root.pasteTint

              Text {
                id: dropBannerTxt
                textFormat: Text.PlainText
                renderType: Text.QtRendering
                anchors.centerIn: parent
                text: strings.t("drop.banner")
                color: root.pasteTint
                font.family: root.editorFontFamily
                font.pixelSize: Style.font.body
                font.bold: true
              }
            }
          }

          // Built-in User Guide Overlay (? button)
          Rectangle {
            id: guideOverlay
            visible: opacity > 0.01
            opacity: root.guideOpen ? 1 : 0
            anchors.fill: parent
            color: Util.alpha(Commons.Color.popups.background, 0.96)
            z: 28

            Behavior on opacity {
              NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
            }

            Flickable {
              anchors.fill: parent
              anchors.margins: Style.space(12)
              contentHeight: guideCol.implicitHeight
              clip: true

              Column {
                id: guideCol
                width: parent.width
                spacing: Style.space(6)

                Row {
                  width: parent.width
                  Text {
                    textFormat: Text.PlainText
                    renderType: Text.NativeRendering
                    text: strings.t("guide.title")
                    color: root.accentColor
                    font.family: root.contentFontFamily
                    font.pixelSize: Style.font.subtitle
                    font.bold: true
                    width: parent.width - guideCloseBtn.width
                    anchors.verticalCenter: parent.verticalCenter
                  }
                  Button {
                    id: guideCloseBtn
                    text: strings.t("guide.close")
                    bordered: true
                    fontSize: Style.font.caption
                    horizontalPadding: Style.space(8)
                    verticalPadding: Style.space(3)
                    foreground: root.accentColor
                    accent: root.accentColor
                    onClicked: root.guideOpen = false
                  }
                }

                Text { width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.PlainText; renderType: Text.QtRendering; font.family: root.editorFontFamily; font.pixelSize: Style.font.caption; color: root.contentForeground; text: "• Esc / Super+Q / Super+W / Super+N / Bar Icon (󰠮): Toggle or close UWAISNOTE cleanly. Clicking outside never hides it!" }
                Text { width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.PlainText; renderType: Text.QtRendering; font.family: root.editorFontFamily; font.pixelSize: Style.font.caption; color: root.copyTint; text: "• Two-Way Drag & Drop: Drag selected text directly into Chrome, OR drag text/URLs from Chrome or Terminal straight into UWAISNOTE!" }
                Text { width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.PlainText; renderType: Text.QtRendering; font.family: root.editorFontFamily; font.pixelSize: Style.font.caption; color: root.contentForeground; text: "• Left Margin (↗): Click line numbers to select a whole line, drag for multi-line, double-click to copy, or toggle ⚡ Quick for 1-click copy." }
                Text { width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.PlainText; renderType: Text.QtRendering; font.family: root.editorFontFamily; font.pixelSize: Style.font.caption; color: root.accentColor; text: "• ⏭ Next Button: Steps down line-by-line and copies each non-empty field (PAN / Name / DOB) one by one." }
                Text { width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.PlainText; renderType: Text.QtRendering; font.family: root.editorFontFamily; font.pixelSize: Style.font.caption; color: root.pasteTint; text: "• Middle-Click Primary Paste & Shortcuts: Select text in any terminal/browser -> Middle-Click in UWAISNOTE to paste! Ctrl+Z Undo, Ctrl+R Redo, Ctrl+D Delete, Ctrl+A Select All, Ctrl +/-/0 Font Size." }
                Text { width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.PlainText; renderType: Text.QtRendering; font.family: root.editorFontFamily; font.pixelSize: Style.font.caption; color: root.contentForeground; text: "• Move, Resize & Glass: Drag ⠿ UWAISNOTE header to move anywhere, drag ◢ corner to resize, click ◐ to change transparency, or अ/A to switch Hindi/Mono font." }
                Text { width: parent.width; wrapMode: Text.WordWrap; textFormat: Text.PlainText; renderType: Text.QtRendering; font.family: root.editorFontFamily; font.pixelSize: Style.font.caption; color: root.contentMuted; text: "• Tabs & Save: + adds tabs, double-click tab to rename, Ctrl+S saves .txt to ~/Documents/UWAISNOTE/, Ctrl+F opens Find." }
              }
            }
          }

          // Floating Right-Click Context Menu inside Editor
          Rectangle {
            visible: root.contextMenuOpen
            x: root.contextMenuX
            y: root.contextMenuY
            width: Style.space(142)
            height: ctxCol.implicitHeight + Style.space(8)
            radius: Math.min(6, Style.cornerRadius)
            color: Util.alpha(Commons.Color.popups.background, 0.96)
            border.width: Style.spacing.hairline
            border.color: root.accentColor
            z: 25

            Column {
              id: ctxCol
              anchors.fill: parent
              anchors.margins: Style.space(4)
              spacing: Style.space(2)

              Button { width: parent.width; leftAlign: true; text: "❐ " + strings.t("edit.copy"); fontSize: Style.font.caption; verticalPadding: Style.space(3); foreground: root.copyTint; onClicked: root.actionCopy() }
              Button { width: parent.width; leftAlign: true; text: "✂ " + strings.t("edit.cut"); fontSize: Style.font.caption; verticalPadding: Style.space(3); foreground: root.cutTint; onClicked: root.actionCut() }
              Button { width: parent.width; leftAlign: true; text: "📋 " + strings.t("edit.paste"); fontSize: Style.font.caption; verticalPadding: Style.space(3); foreground: root.pasteTint; onClicked: root.actionPasteAt(-1, false) }
              Button { width: parent.width; leftAlign: true; text: "✕ " + strings.t("edit.delete"); fontSize: Style.font.caption; verticalPadding: Style.space(3); foreground: root.deleteTint; onClicked: root.actionDelete() }
              Button { width: parent.width; leftAlign: true; text: "↗ " + strings.t("edit.selectLine"); fontSize: Style.font.caption; verticalPadding: Style.space(3); foreground: root.contentForeground; onClicked: root.actionSelectCurrentLine() }
              Button {
                width: parent.width; leftAlign: true; text: strings.t("edit.selectAll"); fontSize: Style.font.caption; verticalPadding: Style.space(3); foreground: root.contentForeground
                onClicked: { root.contextMenuOpen = false; editor.selectAll(); root.triggerActionFeedback(strings.t("toast.selectAll"), root.copyTint, "copy"); editor.forceActiveFocus() }
              }
              Button { width: parent.width; leftAlign: true; text: strings.t("case.upper"); fontSize: Style.font.caption; verticalPadding: Style.space(3); foreground: root.accentColor; onClicked: root.applyCaseMode("upper") }
              Button { width: parent.width; leftAlign: true; text: "🗑 " + strings.t("edit.clearTab"); fontSize: Style.font.caption; verticalPadding: Style.space(3); foreground: root.deleteTint; onClicked: root.actionClearTab() }
            }
          }

          // Animated Color-Coded Toast Notification (with per-action shake/pop!)
          Rectangle {
            id: toastPill
            visible: opacity > 0.01
            opacity: root.toastText !== "" ? 1 : 0
            scale: (root.toastText !== "" ? 1.0 : 0.90) * root.toastScalePop
            anchors.right: parent.right
            anchors.rightMargin: Style.space(8) - root.toastOffsetX
            anchors.bottom: parent.bottom
            anchors.margins: Style.space(8)
            width: toastLabel.implicitWidth + Style.space(18)
            height: toastLabel.implicitHeight + Style.space(8)
            radius: Math.min(5, Style.cornerRadius)
            color: Util.alpha(Commons.Color.popups.background, 0.94)
            border.width: Style.spacing.hairline
            border.color: root.toastColor
            z: 20

            Behavior on opacity {
              NumberAnimation { duration: Style.duration(140); easing.type: Easing.OutCubic }
            }
            Behavior on scale {
              NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic }
            }

            Text {
              id: toastLabel
              textFormat: Text.PlainText
              renderType: Text.QtRendering
              anchors.centerIn: parent
              text: root.toastText
              color: root.toastColor
              font.family: root.editorFontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }
          }
        }

        // ---- Bottom Status Bar ----
        Item {
          id: statusBar
          anchors.bottom: parent.bottom
          anchors.left: parent.left
          anchors.right: parent.right
          height: Math.max(Style.space(22), statusRight.implicitHeight)

          Row {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(6)

            Text {
              textFormat: Text.PlainText
              renderType: Text.NativeRendering
              text: strings.t("status.lineCol").arg(root.cursorLine).arg(root.cursorCol)
              color: root.contentMuted
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.caption
            }

            Text {
              visible: root.selectionCount > 0
              textFormat: Text.PlainText
              renderType: Text.NativeRendering
              text: "· " + strings.t("status.selected").arg(root.selectionCount)
              color: root.accentColor
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
            }

            Text {
              textFormat: Text.PlainText
              renderType: Text.NativeRendering
              text: "· " + strings.tn("status.lines", root.totalLineCount).arg(root.totalLineCount) + " · " + strings.t("status.words").arg(root.totalWordCount) + " · " + strings.t("status.chars").arg(root.totalCharCount)
              color: root.contentMuted
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.caption
            }
          }

          Row {
            id: statusRight
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(4)

            Button {
              text: root.useSansFont ? strings.t("status.fontHindi") : strings.t("status.fontMono")
              active: root.useSansFont
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(2)
              foreground: root.contentForeground
              accent: root.accentColor
              onClicked: root.toggleSansFont()
            }

            Button {
              text: strings.t("status.wrap")
              active: root.wordWrap
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(6)
              verticalPadding: Style.space(2)
              foreground: root.contentForeground
              accent: root.accentColor
              onClicked: {
                root.wordWrap = !root.wordWrap
                root.scheduleSave()
                Qt.callLater(root.recomputeLineMetrics)
              }
            }

            Button {
              text: "A-"
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(2)
              foreground: root.contentForeground
              onClicked: root.changeFontSize(-1)
            }

            Button {
              text: "A+"
              bordered: true
              fontSize: Style.font.caption
              horizontalPadding: Style.space(5)
              verticalPadding: Style.space(2)
              foreground: root.contentForeground
              onClicked: root.changeFontSize(1)
            }

            Text {
              textFormat: Text.PlainText
              renderType: Text.NativeRendering
              text: root.dirtySave ? strings.t("status.saving") : strings.t("status.saved")
              color: root.dirtySave ? root.cutTint : root.pasteTint
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              anchors.verticalCenter: parent.verticalCenter
              Behavior on color {
                ColorAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic }
              }
            }
          }
        }
      }

      // Bottom-Right Resize Grip
      Item {
        id: resizeGrip
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        width: Style.space(16)
        height: Style.space(16)
        z: 30

        Text {
          textFormat: Text.PlainText
          text: "◢"
          color: resizeMouse.containsMouse ? root.accentColor : root.contentMuted
          font.pixelSize: 10
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.margins: 2
        }

        MouseArea {
          id: resizeMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.SizeFDiagCursor
          property real startX: 0
          property real startY: 0
          property real origW: 0
          property real origH: 0

          onPressed: function(mouse) {
            var pt = mapToItem(overlayWin.contentItem, mouse.x, mouse.y)
            startX = pt.x
            startY = pt.y
            origW = card.width
            origH = card.height
          }
          onPositionChanged: function(mouse) {
            if (!pressed) return
            var pt = mapToItem(overlayWin.contentItem, mouse.x, mouse.y)
            root.cardWidth = Math.max(380, Math.min(overlayWin.screenW - card.x - 8, origW + (pt.x - startX)))
            root.cardHeight = Math.max(300, Math.min(overlayWin.screenH - card.y - 8, origH + (pt.y - startY)))
          }
          onReleased: {
            root.scheduleSave()
            Qt.callLater(root.recomputeLineMetrics)
          }
        }
      }
    }
  }
}
