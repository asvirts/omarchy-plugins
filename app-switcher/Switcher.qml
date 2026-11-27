import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// macOS-style app switcher. Hyprland drives it through
// `omarchy-shell shell call asvirts.app-switcher <method> x`:
//   next / prev  -- Alt+Tab / Alt+Shift+Tab: open, or step the selection
//   commit       -- Alt released: focus the selected window and close
//   cancel       -- close without switching
// Apps are listed most recently used first, one entry per app however many
// windows it has. A quick Alt+Tab switches to the previous app without the
// switcher ever appearing.
Item {
  id: root

  property var shell: null
  property var manifest: null

  readonly property var appLibrary: shell ? shell.appLibrary : null

  property bool active: false       // a switch is in progress
  property bool shown: false        // the overlay is on screen
  property bool loaded: false       // window list has arrived
  property bool commitPending: false
  property int pendingSteps: 0
  property int selectedIndex: 0
  property var windows: []

  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  property color selectedBackground: Commons.Color.menu.selectedBackground
  property color selectedText: Commons.Color.menu.selectedText
  readonly property int cornerRadius: Style.cornerRadius
  property string fontFamily: Style.font.menuFamily
  readonly property int iconSize: Style.space(72)
  readonly property int cellSize: iconSize + Style.space(28)
  readonly property int padding: Style.space(18)

  // ---- IPC entry points (called through shell.callIfLoaded) ----

  function next(arg) { root.step(1) }
  function prev(arg) { root.step(-1) }

  function commit(arg) {
    if (!root.active) return
    if (!root.loaded) { root.commitPending = true; return }
    var target = root.windows[root.selectedIndex]
    root.finish()
    if (target) root.focusWindow(target.address)
  }

  function cancel(arg) {
    if (root.active) root.finish()
  }

  // Overlay plugins are also opened through summon/toggle; treat that as next.
  function open(payloadJson) { root.step(1) }
  function close() { root.finish() }

  // ---- internals ----

  function step(delta) {
    if (!root.active) {
      root.active = true
      root.loaded = false
      root.commitPending = false
      root.pendingSteps = delta
      root.windows = []
      showTimer.restart()
      clientsProc.running = true
      return
    }
    if (!root.loaded) { root.pendingSteps += delta; return }
    root.move(delta)
    root.shown = true
  }

  function move(delta) {
    var count = root.windows.length
    if (count === 0) return
    root.selectedIndex = ((root.selectedIndex + delta) % count + count) % count
  }

  function finish() {
    showTimer.stop()
    root.active = false
    root.shown = false
    root.loaded = false
    root.commitPending = false
    root.pendingSteps = 0
  }

  function focusWindow(address) {
    var addr = String(address || "")
    if (!addr) return
    if (addr.indexOf("0x") !== 0) addr = "0x" + addr
    var target = "window = \"address:" + addr + "\""
    var steps = [
      "hl.dsp.focus({ " + target + " })",
      "hl.dsp.window.alter_zorder({ mode = \"top\", " + target + " })"
    ]
    Util.execDetached(steps.map(function(s) { return "hyprctl dispatch " + Util.shellQuote(s) }).join(" && "))
  }

  function iconFor(appClass) {
    var entry = DesktopEntries.heuristicLookup(appClass)
    var icon = entry && entry.icon ? entry.icon : appClass
    return root.appLibrary ? root.appLibrary.iconSource(icon) : Quickshell.iconPath(icon, true)
  }

  // Apps without a desktop entry (Omarchy's TUIs, terminals with custom app
  // ids) get a generic terminal or application icon instead of a blank cell.
  function fallbackIcon(appClass) {
    var cls = String(appClass || "").toLowerCase()
    var terminal = /terminal|alacritty|foot|kitty|ghostty|org\.omarchy\.|tui/.test(cls)
    var name = terminal ? "utilities-terminal" : "application-x-executable"
    return root.appLibrary ? root.appLibrary.iconSource(name) : Quickshell.iconPath(name, true)
  }

  // Apps without a desktop entry show a readable form of their class:
  // "org.omarchy.agent" becomes "Agent".
  function nameFor(appClass) {
    var entry = DesktopEntries.heuristicLookup(appClass)
    if (entry && entry.name) return String(entry.name)
    var parts = String(appClass || "").split(".")
    var last = parts[parts.length - 1].replace(/[-_]+/g, " ").trim()
    return last ? last.charAt(0).toUpperCase() + last.slice(1) : String(appClass || "")
  }

  function receive(raw) {
    if (!root.active) return
    var list = []
    try { list = JSON.parse(raw) } catch (e) { list = [] }
    if (!Array.isArray(list)) list = []

    var all = []
    for (var i = 0; i < list.length; i++) {
      var c = list[i]
      if (!c || c.mapped === false || c.hidden === true) continue
      // Skip special workspaces (scratchpad, minimized) and unnamed helpers.
      if (!c.workspace || !(c.workspace.id >= 1)) continue
      var cls = String(c.class || c.initialClass || "").slice(0, 200)
      if (!cls) continue
      all.push({
        address: String(c.address || ""),
        appClass: cls,
        history: typeof c.focusHistoryID === "number" ? c.focusHistoryID : 9999
      })
    }
    all.sort(function(a, b) { return a.history - b.history })

    // One entry per app, like macOS: apps are ordered by their most recently
    // used window, and picking an app brings that window forward.
    var out = []
    var seen = {}
    for (var j = 0; j < all.length && out.length < 40; j++) {
      var w = all[j]
      if (seen[w.appClass] !== undefined) {
        out[seen[w.appClass]].windowCount += 1
        continue
      }
      seen[w.appClass] = out.length
      out.push({
        address: w.address,
        appClass: w.appClass,
        windowCount: 1,
        icon: root.iconFor(w.appClass),
        name: root.nameFor(w.appClass)
      })
    }

    root.windows = out
    root.loaded = true
    if (out.length === 0) { root.finish(); return }

    // The first step lands on the previous app (index 1) going forward, or
    // the least recent one going back.
    var steps = root.pendingSteps
    root.selectedIndex = 0
    root.move(steps)
    root.pendingSteps = 0

    if (root.commitPending) root.commit("")
  }

  Process {
    id: clientsProc
    command: ["hyprctl", "clients", "-j"]
    stdout: StdioCollector {
      onStreamFinished: root.receive(this.text)
    }
  }

  // Show only if Alt is still held a moment later, so a quick Alt+Tab just
  // flips to the previous window without flashing the switcher.
  Timer {
    id: showTimer
    interval: 140
    onTriggered: if (root.active) root.shown = true
  }

  OverlayWindow {
    id: panel
    shown: root.shown && root.loaded && root.windows.length > 0
    WlrLayershell.namespace: "asvirts-app-switcher"

    MouseArea {
      anchors.fill: parent
      onClicked: root.cancel("")
    }

    Item {
      id: keyCatcher
      anchors.fill: parent
      focus: true
      Component.onCompleted: forceActiveFocus()

      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          root.cancel("")
          event.accepted = true
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          root.commit("")
          event.accepted = true
        } else if (Util.readingKey(event) === Qt.Key_Left) {
          root.move(-1)
          event.accepted = true
        } else if (Util.readingKey(event) === Qt.Key_Right) {
          root.move(1)
          event.accepted = true
        }
      }
      // Backup for the Hyprland release binding.
      Keys.onReleased: function(event) {
        if (event.key === Qt.Key_Alt || event.key === Qt.Key_AltGr) {
          root.commit("")
          event.accepted = true
        }
      }
    }

    BorderSurface {
      id: card
      anchors.centerIn: parent
      width: Math.min(Math.max(row.implicitWidth, titleText.implicitWidth) + root.padding * 2, parent.width - Style.gapsOut * 4)
      height: root.cellSize + titleText.implicitHeight + root.padding * 2 + Style.space(10)
      radius: root.cornerRadius
      color: root.background
      borderSpec: root.borderSpec
      padding: 0

      MouseArea { anchors.fill: parent; onClicked: {} }

      Column {
        anchors.centerIn: parent
        spacing: Style.space(10)
        width: parent.width - root.padding * 2

        Row {
          id: row
          anchors.horizontalCenter: parent.horizontalCenter

          Repeater {
            model: root.windows

            delegate: Item {
              required property var modelData
              required property int index
              width: root.cellSize
              height: root.cellSize

              Rectangle {
                anchors.fill: parent
                anchors.margins: Style.space(3)
                radius: root.cornerRadius
                color: index === root.selectedIndex ? root.selectedBackground : "transparent"
                border.width: index === root.selectedIndex ? Math.max(1, Style.space(2)) : 0
                border.color: root.selectedText
              }

              Image {
                anchors.centerIn: parent
                width: root.iconSize
                height: root.iconSize
                sourceSize.width: root.iconSize * 2
                sourceSize.height: root.iconSize * 2
                property bool failed: false
                source: failed || !modelData.icon ? root.fallbackIcon(modelData.appClass) : modelData.icon
                onStatusChanged: if (status === Image.Error && !failed) failed = true
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
              }

              // Click to pick; no hover selection, so a resting pointer
              // doesn't steal the selection when the switcher appears.
              MouseArea {
                anchors.fill: parent
                onClicked: { root.selectedIndex = index; root.commit("") }
              }
            }
          }
        }

        Text {
          id: titleText
          textFormat: Text.PlainText
          width: parent.width
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.title
          text: {
            var w = root.windows[root.selectedIndex]
            return w ? w.name : ""
          }
        }
      }
    }
  }
}
