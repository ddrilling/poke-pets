import QtQuick
import Quickshell
import Quickshell.Io
import qs.Ui

// Poke Pets goes on the bar twice: the copy in the tray drawer is the menu
// button (src/TrayButton.qml), and any other copy runs the Pokémon
// (src/PetsLayer.qml). This file reads the right one as text and builds it
// with Qt.createQmlObject. Saving anything in the plugin folder makes the
// shell recreate this widget, which reads the file afresh.
//
// Why not a Loader: the shell serves a plugin's QML files from a copy it
// takes when it starts, so edits to them only show after
// `omarchy restart shell`. Reading the text directly skips that copy. Keep
// this file small and stable; a change here still needs a shell restart.
//
// The menu's off switch: while ~/.local/state/poke-pets/off exists, the
// Pokémon copy builds nothing at all; only the menu button stays.
BarWidget {
  id: root
  moduleName: "ddrill.poke-pets"
  implicitWidth: layerItem ? layerItem.implicitWidth : 0
  implicitHeight: layerItem ? layerItem.implicitHeight : 0

  readonly property string pluginDir: decodeURIComponent(Qt.resolvedUrl(".").toString()
    .replace(/^file:\/\//, "").replace(/\/$/, ""))
  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/poke-pets"

  // wantOn is the switch; petsOn is whether the Pokémon are built, which
  // stays true while they go back into their balls.
  property bool onKnown: false
  property bool wantOn: true
  property bool petsOn: false

  readonly property string srcFile: inTraySection ? "TrayButton.qml"
    : (onKnown && petsOn ? "PetsLayer.qml" : "")

  property Item layerItem: null
  // Set when the switch turns the Pokémon on, so they come out of balls
  // instead of just appearing as they do at startup.
  property bool arriveByBall: false

  // The bar asks widgets to open and close their popups.
  function open() { if (layerItem && typeof layerItem.open === "function") layerItem.open() }
  function close() { if (layerItem && typeof layerItem.close === "function") layerItem.close() }

  // Called by the menu on every copy.
  function setOn(on) {
    if (on === wantOn) return
    wantOn = on
    offWriter.command = on ? ["rm", "-f", stateDir + "/off"]
      : ["sh", "-c", "mkdir -p \"$1\" && echo off > \"$1/off\"", "sh", stateDir]
    offWriter.running = true
    if (on) {
      // Still going into their balls: call that off, so they come back out.
      if (petsOn && layerItem && typeof layerItem.cancelLeaveAll === "function") {
        layerItem.cancelLeaveAll()
      } else {
        arriveByBall = true
        petsOn = true
      }
    } else if (layerItem && typeof layerItem.leaveAll === "function") {
      layerItem.leaveAll(function() { if (!root.wantOn) root.petsOn = false })
    } else {
      petsOn = false
    }
  }

  function unbuild() {
    if (layerItem) {
      layerItem.destroy()
      layerItem = null
    }
  }

  onSrcFileChanged: if (srcFile === "") unbuild()

  function build(code) {
    unbuild()
    try {
      var item = Qt.createQmlObject(code, root, "file://" + root.pluginDir + "/src/" + root.srcFile)
      if ("arriveByBall" in item) item.arriveByBall = root.arriveByBall
      arriveByBall = false
      item.pluginDir = root.pluginDir
      layerItem = item
    } catch (e) {
      var detail = e && e.qmlErrors
        ? e.qmlErrors.map(function(x) { return x.lineNumber + ":" + x.columnNumber + " " + x.message }).join("; ")
        : String(e)
      console.warn("[poke-pets] src/" + root.srcFile + " failed: " + detail)
    }
  }

  Process { id: offWriter }

  FileView {
    path: root.stateDir + "/off"
    printErrors: false
    onLoaded: { root.wantOn = false; root.petsOn = false; root.onKnown = true }
    onLoadFailed: { root.wantOn = true; root.petsOn = true; root.onKnown = true }
  }

  FileView {
    path: root.srcFile ? root.pluginDir + "/src/" + root.srcFile : ""
    printErrors: true
    onLoaded: root.build(text())
  }

  Component.onDestruction: unbuild()
}
