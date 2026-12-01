import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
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
  readonly property color contentMuted: Qt.darker(contentForeground, 1.55)
  readonly property color accentColor: Commons.Color.accent
  readonly property color urgentColor: bar ? bar.urgent : Commons.Color.urgent
  readonly property string contentFontFamily: bar ? bar.fontFamily : Style.font.resolvedFamily
  readonly property string monoFontFamily: Style.font.resolvedFamily !== "" ? Style.font.resolvedFamily : "JetBrainsMono Nerd Font"

  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/uwaisnote"
  readonly property string statePath: stateDir + "/notes.json"

  property var tabs: [Engine.createTab("Note 1", "")]
  property string activeTabId: tabs.length > 0 ? tabs[0].id : ""
  property real fontSize: 13
  property bool wordWrap: false
  property bool quickCopy: false

  property bool stateLoaded: false
  property bool dirtySave: false
  property bool findOpen: false
  property bool findCaseSensitive: false
  property bool caseMenuOpen: false
  property string renamingTabId: ""
  property string pendingCloseTabId: ""
  property string toastText: ""

  property int hoveredGutterLine: -1
  property int dragAnchorLine: -1
  property int selectedLineA: -1
  property int selectedLineB: -1
  property var lineMetrics: [{ line: 0, y: 0, height: 20 }]

  property int cursorLine: 1
  property int cursorCol: 1
  property int selectionCount: 0
  property int totalLineCount: 1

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

  function showToast(msg) {
    toastText = String(msg || "")
    toastTimer.restart()
  }

  function open() {
    if (!stateLoaded) stateFile.reload()
    root.controller.show()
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
    renamingTabId = ""
    pendingCloseTabId = ""
    root.controller.hide()
  }

  function closeForPopoutSwitch() {
    syncActiveTabContentFromEditor()
    flushSave()
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { popoutSwitchClosing = false })
  }

  function toggleQuickCopy() {
    quickCopy = !quickCopy
    scheduleSave()
    showToast(quickCopy ? strings.t("toast.quickOn") : strings.t("toast.quickOff"))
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
        quickCopy: quickCopy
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
    syncEditorFromActiveTab()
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
    syncEditorFromActiveTab()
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
    }
    scheduleSave()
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
    showToast(strings.t("toast.savedTxt").arg(filename))
  }

  function applyCaseMode(mode) {
    caseMenuOpen = false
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
      showToast(strings.t("toast.notFound"))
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
    var baseH = Math.max(16, Math.round(fontSize * 1.5))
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
  }

  Component.onCompleted: {
    Quickshell.execDetached(["mkdir", "-p", stateDir])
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

  Timer {
    id: quickCloseTimer
    interval: 120
    onTriggered: root.close()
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

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    bar: root.bar
    owner: root.barIdentity
    open: root.opened
    margin: Style.gapsOut
    padding: Style.spacing.popupPadding
    contentWidth: panel.fittedContentWidth(Style.space(560))
    contentHeight: panel.cappedContentHeight(Style.space(460))
    focusTarget: editor

    Item {
      anchors.fill: parent

      // ---- Header Bar ----
      Item {
        id: headerBar
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        height: Math.max(Style.space(28), headerBtns.implicitHeight)

        Text {
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          text: strings.t("header.title")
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
          spacing: Style.space(4)

          Button {
            text: "⚡ " + strings.t("header.quick")
            tooltipText: strings.t("header.quickTooltip")
            active: root.quickCopy
            bordered: true
            fontSize: Style.font.caption
            horizontalPadding: Style.space(7)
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
            horizontalPadding: Style.space(7)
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
            horizontalPadding: Style.space(7)
            verticalPadding: Style.space(4)
            foreground: root.contentForeground
            accent: root.accentColor
            onClicked: root.toggleFind()
          }

          Button {
            text: strings.t("header.save")
            bordered: true
            fontSize: Style.font.caption
            horizontalPadding: Style.space(7)
            verticalPadding: Style.space(4)
            foreground: root.contentForeground
            accent: root.accentColor
            onClicked: root.saveActiveTabTxt()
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

      // ---- Case Transform Strip (AA) ----
      Row {
        id: caseStrip
        visible: root.caseMenuOpen
        anchors.top: headerBar.bottom
        anchors.topMargin: visible ? Style.space(6) : 0
        anchors.left: parent.left
        anchors.right: parent.right
        height: visible ? implicitHeight : 0
        spacing: Style.space(4)

        Button {
          text: strings.t("case.upper")
          bordered: true
          fontSize: Style.font.caption
          horizontalPadding: Style.space(8)
          verticalPadding: Style.space(3)
          foreground: root.contentForeground
          accent: root.accentColor
          onClicked: root.applyCaseMode("upper")
        }
        Button {
          text: strings.t("case.lower")
          bordered: true
          fontSize: Style.font.caption
          horizontalPadding: Style.space(8)
          verticalPadding: Style.space(3)
          foreground: root.contentForeground
          accent: root.accentColor
          onClicked: root.applyCaseMode("lower")
        }
        Button {
          text: strings.t("case.title")
          bordered: true
          fontSize: Style.font.caption
          horizontalPadding: Style.space(8)
          verticalPadding: Style.space(3)
          foreground: root.contentForeground
          accent: root.accentColor
          onClicked: root.applyCaseMode("title")
        }
        Button {
          text: strings.t("case.trim")
          bordered: true
          fontSize: Style.font.caption
          horizontalPadding: Style.space(8)
          verticalPadding: Style.space(3)
          foreground: root.contentForeground
          accent: root.accentColor
          onClicked: root.applyCaseMode("trim")
        }
      }

      // ---- Multi-Tab Bar ----
      Item {
        id: tabBar
        anchors.top: caseStrip.bottom
        anchors.topMargin: Style.space(6)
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
                color: isActive ? Util.alpha(root.accentColor, 0.16) : Util.alpha(root.contentForeground, 0.05)
                border.width: Style.spacing.hairline
                border.color: isActive ? Util.alpha(root.accentColor, 0.55) : Util.alpha(root.contentForeground, 0.14)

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
                  renderType: Text.NativeRendering
                  text: tabItem.modelData.title
                  color: tabItem.isActive ? root.contentForeground : root.contentMuted
                  font.family: root.contentFontFamily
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
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(6)
                  anchors.verticalCenter: parent.verticalCenter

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
        anchors.topMargin: visible ? Style.space(6) : 0
        anchors.left: parent.left
        anchors.right: parent.right
        height: visible ? Style.space(30) : 0
        radius: Math.min(4, Style.cornerRadius)
        color: Util.alpha(root.urgentColor, 0.14)
        border.width: Style.spacing.hairline
        border.color: Util.alpha(root.urgentColor, 0.45)

        Text {
          textFormat: Text.PlainText
          renderType: Text.NativeRendering
          text: {
            var name = ""
            for (var i = 0; i < root.tabs.length; i++) {
              if (root.tabs[i].id === root.pendingCloseTabId) { name = root.tabs[i].title; break }
            }
            return strings.t("tab.closeConfirm").arg(name)
          }
          color: root.contentForeground
          font.family: root.contentFontFamily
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

          Button {
            text: strings.t("action.cancel")
            bordered: true
            fontSize: Style.font.caption
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(2)
            foreground: root.contentForeground
            onClicked: root.pendingCloseTabId = ""
          }

          Button {
            text: strings.t("action.close")
            bordered: true
            fontSize: Style.font.caption
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(2)
            foreground: root.urgentColor
            accent: root.urgentColor
            onClicked: root.confirmCloseTab(root.pendingCloseTabId)
          }
        }
      }

      // ---- Inline Find Bar (Ctrl+F) ----
      Item {
        id: findBar
        visible: root.findOpen
        anchors.top: confirmBar.bottom
        anchors.topMargin: visible ? Style.space(6) : 0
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

          Button {
            text: strings.t("find.case")
            active: root.findCaseSensitive
            bordered: true
            fontSize: Style.font.caption
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(3)
            foreground: root.contentForeground
            accent: root.accentColor
            onClicked: root.findCaseSensitive = !root.findCaseSensitive
          }
          Button {
            text: "↑"
            bordered: true
            fontSize: Style.font.caption
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(3)
            foreground: root.contentForeground
            onClicked: root.runFind(true)
          }
          Button {
            text: "↓"
            bordered: true
            fontSize: Style.font.caption
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(3)
            foreground: root.contentForeground
            onClicked: root.runFind(false)
          }
          Button {
            text: "✕"
            bordered: true
            fontSize: Style.font.caption
            horizontalPadding: Style.space(6)
            verticalPadding: Style.space(3)
            foreground: root.contentForeground
            onClicked: root.toggleFind(false)
          }
        }
      }

      // ---- Main Editor + Windows-Style Left Margin Gutter ----
      Rectangle {
        id: editorBox
        anchors.top: findBar.bottom
        anchors.topMargin: Style.space(6)
        anchors.bottom: statusBar.top
        anchors.bottomMargin: Style.space(6)
        anchors.left: parent.left
        anchors.right: parent.right
        radius: Math.min(6, Style.cornerRadius)
        color: Util.alpha(Commons.Color.background, 0.72)
        border.width: Style.spacing.hairline
        border.color: editor.activeFocus ? Util.alpha(root.accentColor, 0.65) : Util.alpha(root.contentForeground, 0.16)
        clip: true

        Row {
          anchors.fill: parent

          // Left Selection Gutter (hover shows ↗; click selects entire line)
          Item {
            id: gutterClip
            width: Style.space(48)
            height: parent.height
            clip: true

            Rectangle {
              anchors.fill: parent
              color: Util.alpha(root.contentForeground, 0.04)
            }

            Rectangle {
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              width: Style.spacing.hairline
              color: Util.alpha(root.contentForeground, 0.14)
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
                color: (isSel || isHot) ? Util.alpha(root.accentColor, isSel ? 0.24 : 0.14) : "transparent"

                Text {
                  textFormat: Text.PlainText
                  renderType: Text.NativeRendering
                  text: gutterRow.isHot ? "↗ " + (gutterRow.lineIdx + 1) : String(gutterRow.lineIdx + 1)
                  color: (gutterRow.isSel || gutterRow.isHot) ? root.accentColor : root.contentMuted
                  font.family: root.monoFontFamily
                  font.pixelSize: Math.max(9, root.fontSize - 2)
                  font.bold: gutterRow.isSel || gutterRow.isHot
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(6)
                  anchors.top: parent.top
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
                var idx = root.lineFromGutterY(mouse.y)
                root.hoveredGutterLine = idx
                root.dragAnchorLine = idx
                root.selectLines(idx, idx)
              }

              onReleased: function(mouse) {
                if (root.dragAnchorLine < 0) return
                var idx = root.lineFromGutterY(mouse.y)
                var copied = root.selectLines(root.dragAnchorLine, idx)
                root.dragAnchorLine = -1
                if (root.quickCopy && copied.length > 0) {
                  root.copyToClipboard(copied)
                  root.showToast(strings.t("toast.copied"))
                  quickCloseTimer.restart()
                }
              }

              onCanceled: root.dragAnchorLine = -1

              onDoubleClicked: function(mouse) {
                var idx = root.lineFromGutterY(mouse.y)
                var copied = root.selectLines(idx, idx)
                if (copied.length > 0) {
                  root.copyToClipboard(copied)
                  root.showToast(strings.t("toast.lineCopied"))
                }
              }
            }
          }

          // Scrollable Multi-Line Editor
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
              selectionColor: Util.alpha(root.accentColor, 0.35)
              selectedTextColor: root.contentForeground
              font.family: root.monoFontFamily
              font.pixelSize: root.fontSize
              renderType: TextEdit.NativeRendering
              wrapMode: root.wordWrap ? TextEdit.Wrap : TextEdit.NoWrap
              selectByMouse: true
              focus: true

              Text {
                textFormat: Text.PlainText
                renderType: Text.NativeRendering
                visible: editor.text.length === 0
                text: strings.t("editor.placeholder")
                color: root.contentMuted
                opacity: 0.65
                font: editor.font
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.margins: editor.padding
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
                  if (root.pendingCloseTabId !== "") {
                    root.pendingCloseTabId = ""
                  } else if (root.caseMenuOpen) {
                    root.caseMenuOpen = false
                  } else if (root.findOpen) {
                    root.toggleFind(false)
                  } else {
                    root.close()
                  }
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

        // Transient Toast inside Editor
        Rectangle {
          visible: root.toastText !== ""
          anchors.right: parent.right
          anchors.bottom: parent.bottom
          anchors.margins: Style.space(8)
          width: toastLabel.implicitWidth + Style.space(16)
          height: toastLabel.implicitHeight + Style.space(8)
          radius: Math.min(5, Style.cornerRadius)
          color: Commons.Color.popups.background
          border.width: Style.spacing.hairline
          border.color: root.accentColor

          Text {
            id: toastLabel
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            anchors.centerIn: parent
            text: root.toastText
            color: root.accentColor
            font.family: root.contentFontFamily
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
            text: "· " + strings.tn("status.lines", root.totalLineCount).arg(root.totalLineCount)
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
            onClicked: {
              root.fontSize = Math.max(10, root.fontSize - 1)
              root.scheduleSave()
              Qt.callLater(root.recomputeLineMetrics)
            }
          }

          Button {
            text: "A+"
            bordered: true
            fontSize: Style.font.caption
            horizontalPadding: Style.space(5)
            verticalPadding: Style.space(2)
            foreground: root.contentForeground
            onClicked: {
              root.fontSize = Math.min(24, root.fontSize + 1)
              root.scheduleSave()
              Qt.callLater(root.recomputeLineMetrics)
            }
          }

          Text {
            textFormat: Text.PlainText
            renderType: Text.NativeRendering
            text: root.dirtySave ? strings.t("status.saving") : strings.t("status.saved")
            color: root.dirtySave ? root.accentColor : Commons.Color.accent
            font.family: root.contentFontFamily
            font.pixelSize: Style.font.caption
            font.bold: true
            anchors.verticalCenter: parent.verticalCenter
          }
        }
      }
    }
  }
}
