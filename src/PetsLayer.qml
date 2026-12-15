import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import qs.Commons

// Pokémon that wander along the bar, behind the widgets.
//
// Finds the bar's own background gesture area and hangs a layer inside it,
// so the Pokémon draw above the bar's background but beneath every widget,
// and get clicks only where no widget covers them.
//
// This relies on how Omarchy's Bar.qml is built, not on a plugin API: if an
// update changes that, findHost() stops finding the layer's home and the
// Pokémon simply don't appear (a warning is logged).
//
// Built by PokePetsWidget.qml from this file's text; saving it rebuilds the
// layer within a second.
Item {
  id: root

  property string pluginDir: ""
  property Item host: null
  property int hostTries: 0

  // --- tunables --------------------------------------------------------------

  readonly property int maxPets: 3
  // Pokémon turn around this far from the screen edges.
  readonly property int edgeInset: 8
  // Roughly half a Pokémon's body width, for keeping inside the edges.
  readonly property int bodyHalf: 10
  // Two Pokémon this close (centre to centre) have met.
  readonly property int meetDistance: 22
  // Feet below the frame centre for Pokémon that don't stand 7 px below it
  // (floaters sit higher in their frames). Keyed by folder name.
  readonly property var feetOverride: ({ mew: 4, celebi: 4, gengar: 10, "mega-gengar": 12, shaymin: 9, ditto: 8 })
  // Out until a selection has been saved.
  readonly property var defaultPets: ["bulbasaur", "charmander", "squirtle"]
  readonly property real fightChance: 1 / 3
  // How long a step (a walk, standing, looking around, a gesture) lasts, ms.
  readonly property int stepMinMs: 3000
  readonly property int stepMaxMs: 12000
  readonly property int sleepMinMs: 20000
  readonly property int sleepMaxMs: 60000
  // How likely each step is to come next. Steps whose animation a Pokémon
  // lacks are never picked, and none comes up three times running.
  readonly property var stepWeights: ({ walk: 8, stand: 2, look: 2, gesture: 3, hop: 1, sleep: 0.25 })
  // Chance that a walk has a trip, tumble or faint partway.
  readonly property real mishapChance: 0.15
  // Hover over a Pokémon this long to pet it.
  readonly property int petHoverMs: 1000
  // Ditto transforms every dittoEvery* ms and stays changed for dittoForm* ms.
  readonly property int dittoEveryMinMs: 120000
  readonly property int dittoEveryMaxMs: 300000
  readonly property int dittoFormMinMs: 30000
  readonly property int dittoFormMaxMs: 90000
  // How far a hop may rise, in px; the drawn hop rises about 22.
  readonly property int maxHopRise: 2
  readonly property int cringeHoldMs: 667
  readonly property int faintHoldMs: 2000
  readonly property bool debug: false

  function log(msg) { if (debug) console.log("[poke-pets] " + msg) }

  // --- when to run -----------------------------------------------------------

  // PokePetsWidget.qml builds this with itself as the parent.
  readonly property var widget: parent
  readonly property bool paused: !!widget && (widget.underFullscreen === true
    || (!!widget.bar && (widget.bar.barHidden === true || widget.bar.sessionLocked === true)))
  readonly property bool onMainScreen: Quickshell.screens.length === 0 || petLayer.screenName === ""
    || petLayer.screenName === Quickshell.screens[0].name
  readonly property bool active: host !== null && !paused && onMainScreen

  // --- attaching to the bar ------------------------------------------------

  // The bar's gesture area: a MouseArea that fills the bar strip behind the
  // widget sections, recognised by the properties Bar.qml gives it.
  function hostIn(item, depth) {
    if (!item || depth < 0) return null
    if (item.suppressClick !== undefined && item.pressAndHoldInterval !== undefined) return item
    var kids = item.children
    for (var i = 0; i < kids.length; i++) {
      var found = hostIn(kids[i], depth - 1)
      if (found) return found
    }
    return null
  }

  // Walk up to the bar strip's layout (an item a Loader made), then look a
  // few levels down it for the gesture area.
  function findHost() {
    for (var p = root.parent; p; p = p.parent) {
      if (p.parent && p.parent.sourceComponent !== undefined) {
        var found = hostIn(p, 3)
        if (found) return found
      }
    }
    return null
  }

  Timer {
    interval: 500
    repeat: true
    triggeredOnStart: true
    running: root.host === null && root.hostTries < 20 && root.pluginDir !== ""
    onTriggered: {
      root.hostTries++
      var found = root.findHost()
      if (found) {
        root.host = found
        root.log("layer attached (" + Math.round(found.width) + "x" + Math.round(found.height) + ")")
      } else if (root.hostTries === 20) {
        console.warn("[poke-pets] could not find the bar's gesture area; Pokémon hidden")
      }
    }
  }

  onParentChanged: { host = null; hostTries = 0 }

  // The layer lives in the bar, not under this item; take it out with us.
  Component.onDestruction: {
    petLayer.visible = false
    petLayer.parent = null
  }

  // --- AnimData.xml ----------------------------------------------------------

  // Reads a PMD SpriteCollab AnimData.xml into
  //   { Name: { file, w, h, durations: [ticks...] } }
  // where file is the sheet's base name (Name-Anim.png). CopyOf entries point
  // at the sheet they copy. Durations are game ticks, 60 per second.
  function parseAnimData(xml) {
    var out = {}
    var copies = {}
    if (typeof xml !== "string" || xml.length > 200000) return out

    function tag(block, name) {
      var m = new RegExp("<" + name + ">([^<]*)</" + name + ">").exec(block)
      return m ? m[1].trim() : ""
    }

    var re = /<Anim>([\s\S]*?)<\/Anim>/g
    var m
    var count = 0
    while ((m = re.exec(xml)) && count < 100) {
      count++
      var block = m[1]
      var name = tag(block, "Name")
      if (!/^[A-Za-z]{1,32}$/.test(name)) continue

      var copy = tag(block, "CopyOf")
      if (copy) { copies[name] = copy; continue }

      var w = parseInt(tag(block, "FrameWidth"), 10)
      var h = parseInt(tag(block, "FrameHeight"), 10)
      if (!(w > 0 && w <= 512 && h > 0 && h <= 512)) continue

      var durations = []
      var dr = /<Duration>(\d+)<\/Duration>/g
      var d
      while ((d = dr.exec(block)) && durations.length < 128)
        durations.push(Math.max(1, parseInt(d[1], 10)))
      if (durations.length === 0) continue

      out[name] = { file: name, w: w, h: h, durations: durations }
    }

    for (var c in copies) {
      var src = out[copies[c]]
      if (src) out[c] = { file: src.file, w: src.w, h: src.h, durations: src.durations }
    }
    return out
  }

  // --- finding the Pokémon ---------------------------------------------------

  // Every assets/pokemon/<name>/AnimData.xml is a Pokémon, named after its folder:
  // [{ name, dir }], by name, so each <name>-shiny follows its <name>. The
  // tray menu (TrayButton.qml) reads this, chosenNames and maxPets, and calls
  // rescan() and setSelection().
  property var allPets: []

  function rescan() { if (pluginDir !== "" && !scan.running) scan.running = true }

  function buildRoster(output) {
    var prefix = root.pluginDir + "/assets/pokemon/"
    var lines = String(output || "").split("\n").slice(0, 500)
    var seen = {}
    var found = []
    for (var i = 0; i < lines.length; i++) {
      var path = lines[i]
      if (path.indexOf(prefix) !== 0) continue
      var parts = path.slice(prefix.length).split("/")
      if (parts.length !== 2) continue
      var name = parts[0]
      if (!/^[A-Za-z0-9_-]{1,40}$/.test(name)) continue
      if (seen[name.toLowerCase()]) continue
      seen[name.toLowerCase()] = true
      found.push({ name: name, dir: prefix + name })
    }
    found.sort(function(a, b) { return a.name < b.name ? -1 : a.name > b.name ? 1 : 0 })
    root.allPets = found
    root.scanDone = true
    root.log("found " + found.length + " Pokémon")
    root.syncPets()
  }

  readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/poke-pets"
  property var selected: []
  property bool selectionSaved: false
  // Both must be known before the first sync, or the default three would
  // appear and then be swapped out.
  property bool selectionKnown: false
  property bool scanDone: false
  // Pokémon put on the bar at startup just appear; later ones arrive by ball.
  property bool firstSyncDone: false
  // Set by PokePetsWidget.qml when the off switch is turned back on.
  property bool arriveByBall: false

  // Names on the bar, as the menu shows them.
  readonly property var chosenNames: wantedPets().map(function(p) { return p.name })

  function setSelection(names) {
    selected = names.slice(0, maxPets)
    selectionSaved = true
    syncPets()
    saveSelection.running = true
  }

  // The ball they arrive and leave in, saved alongside the selection.
  function setBall(name) {
    if (name === ball || !ballInfo(name)) return
    ball = name
    saveSelection.running = true
  }

  // Makes sure the folder exists, then writes. The selection is left out
  // until one has been made, so picking a ball keeps the default Pokémon.
  Process {
    id: saveSelection
    command: ["mkdir", "-p", root.stateDir]
    onExited: {
      var state = { ball: root.ball }
      if (root.selectionSaved) state.selected = root.selected
      selectionFile.setText(JSON.stringify(state) + "\n")
    }
  }

  FileView {
    id: selectionFile
    path: root.stateDir + "/selection.json"
    atomicWrites: true
    printErrors: false
    onLoaded: {
      var parsed = null
      try { parsed = JSON.parse(text()) } catch (e) { parsed = null }
      if (parsed && Array.isArray(parsed.selected)) {
        root.selected = parsed.selected.map(String).filter(function(n) { return /^[A-Za-z0-9_-]{1,40}$/.test(n) }).slice(0, root.maxPets)
        root.selectionSaved = true
      }
      if (parsed && root.ballInfo(parsed.ball)) root.ball = parsed.ball
      root.selectionKnown = true
      root.syncPets()
    }
    onLoadFailed: { root.selectionSaved = false; root.selectionKnown = true; root.syncPets() }
  }

  // The menu's off switch: every Pokémon goes back into its ball, then done()
  // is called and PokePetsWidget.qml throws this whole layer away.
  property var closingDone: null
  readonly property bool closing: closingDone !== null

  function leaveAll(done) {
    closingDone = done
    closeTimeout.start()
    syncPets()
    finishClosing()
  }

  // Switched back on while they were leaving: the ones still on the bar stay,
  // the ones already in their balls come back out.
  function cancelLeaveAll() {
    closingDone = null
    closeTimeout.stop()
    syncPets()
  }

  function finishClosing() {
    if (!closing || petModel.count > 0) return
    var cb = closingDone
    closingDone = function() {}
    closeTimeout.stop()
    Qt.callLater(cb)
  }

  // In case a ball can't finish (say the bar is hidden meanwhile).
  Timer {
    id: closeTimeout
    interval: 3000
    onTriggered: { petModel.clear(); root.finishClosing() }
  }

  // The Pokémon that should be on the bar: [{ name, dir }].
  function wantedPets() {
    if (closing) return []
    if (!selectionSaved) {
      // The defaults that are installed, topped up from the rest.
      var picks = allPets.filter(function(p) { return root.defaultPets.indexOf(p.name) !== -1 })
      for (var k = 0; k < allPets.length && picks.length < maxPets; k++)
        if (picks.indexOf(allPets[k]) === -1) picks.push(allPets[k])
      return picks.slice(0, maxPets)
    }
    var out = []
    for (var i = 0; i < selected.length; i++) {
      for (var j = 0; j < allPets.length; j++) {
        if (allPets[j].name === selected[i]) { out.push(allPets[j]); break }
      }
    }
    return out.slice(0, maxPets)
  }

  ListModel { id: petModel }

  function petItem(name) {
    for (var i = 0; i < pets.count; i++) {
      var p = pets.itemAt(i)
      if (p && p.petName === name) return p
    }
    return null
  }

  function removeFromModel(name) {
    for (var i = petModel.count - 1; i >= 0; i--)
      if (petModel.get(i).name === name) petModel.remove(i)
  }

  // Adds and removes Pokémon to match the selection, leaving the ones that
  // stay where they are. A removed one goes back into its ball first.
  function syncPets() {
    if (!scanDone || !selectionKnown) return
    var wanted = wantedPets()
    var names = wanted.map(function(p) { return p.name })
    for (var i = petModel.count - 1; i >= 0; i--) {
      var name = petModel.get(i).name
      if (names.indexOf(name) !== -1) continue
      var item = petItem(name)
      if (item && item.loaded && root.active) {
        if (!item.leaving) {
          log(name + " leaves")
          item.leave(function(n) { return function() { root.removeFromModel(n); root.syncPets(); root.finishClosing() } }(name))
        }
      } else {
        petModel.remove(i)
      }
    }
    for (var j = 0; j < wanted.length; j++) {
      var present = false
      for (var k = 0; k < petModel.count; k++) if (petModel.get(k).name === wanted[j].name) present = true
      if (!present) {
        log(wanted[j].name + " arrives")
        petModel.append({ name: wanted[j].name, dir: wanted[j].dir, byBall: firstSyncDone || arriveByBall })
      }
    }
    firstSyncDone = true
  }

  // Started once pluginDir is known (it's set just after this is built).
  onPluginDirChanged: if (pluginDir !== "") Qt.callLater(function() { scan.running = true })

  // --- the Poké Ball -----------------------------------------------------------

  // Each sheet in assets/pokeballs/ is one column of Anarlaurendil's "All
  // Pokeball Sprites for throw animation" (CC BY 3.0, see CREDITS.txt), cut
  // from the full sheet kept beside them: 32 frames of 64x64 stacked
  // vertically. The menu (TrayButton.qml) lists these in this order.
  readonly property var balls: [
    { name: "pokeball" },
    { name: "greatball" },
    { name: "ultraball" },
    { name: "masterball" }
  ]
  property string ball: "pokeball"

  function ballInfo(name) {
    for (var i = 0; i < balls.length; i++) if (balls[i].name === name) return balls[i]
    return null
  }

  function ballSheetFor(name) {
    return pluginDir && ballInfo(name) ? "file://" + pluginDir + "/assets/pokeballs/" + name + ".png" : ""
  }

  readonly property string ballSheet: ballSheetFor(ball)
  readonly property int ballFrame: 64
  // The closed ball, facing the viewer, for the menu.
  readonly property int ballRestFrame: 3

  // A ball drops at cx and opens; opened() is called as it bursts open.
  function dropBall(cx, opened) {
    if (!ballSheet) { opened(); return }
    var ball = ballComponent.createObject(petLayer, { cx: cx, groundY: petLayer.height, sheet: ballSheet })
    ball.drop(opened)
  }

  // A ball appears at cx and pulls a Pokémon in: pulling() is called as the
  // light starts drawing in, done() once it's caught and gone.
  function catchBall(cx, pulling, done) {
    if (!ballSheet) { pulling(); done(); return }
    var ball = ballComponent.createObject(petLayer, { cx: cx, groundY: petLayer.height, sheet: ballSheet })
    ball.capture(pulling, done)
  }

  Component {
    id: ballComponent

    Item {
      id: ball

      // Fixed when the ball is made, so changing balls doesn't swap one mid-throw.
      property string sheet: ""
      property real cx: 0
      property real groundY: 0
      property real dropY: 0
      property int frame: 0
      property real wobble: 0
      property var steps: []
      property int stepIndex: -1
      property var finished: null

      width: root.ballFrame
      height: root.ballFrame
      x: Math.round(cx - width / 2)
      // The ball (14 px across) sits in the middle of its frame.
      y: Math.round(groundY - 7 - height / 2 + dropY)
      z: 10

      Item {
        anchors.fill: parent
        clip: true
        rotation: ball.wobble

        Image {
          source: ball.sheet
          // Decoded once; frames slide past the window.
          smooth: false
          y: -ball.frame * root.ballFrame
        }
      }

      // steps: [{ f: frame, ms, r: rotation, call }]
      function run(list, after) {
        steps = list
        finished = after
        stepIndex = -1
        next()
      }

      function next() {
        stepIndex++
        if (stepIndex >= steps.length) { fadeOut.start(); return }
        var st = steps[stepIndex]
        frame = st.f
        wobble = st.r || 0
        if (st.call) st.call()
        stepTimer.interval = st.ms
        stepTimer.restart()
      }

      Timer { id: stepTimer; onTriggered: ball.next() }

      // Spins while it falls, bounces once, then bursts open.
      function drop(opened) {
        dropY = -groundY - 8
        spin.start()
        fall.start()
        fall.opened = opened
      }

      Timer {
        id: spin
        interval: 60
        repeat: true
        onTriggered: ball.frame = (ball.frame + 1) % 4
      }

      SequentialAnimation {
        id: fall
        property var opened: null
        // Falling speeds up, as things do.
        NumberAnimation { target: ball; property: "dropY"; to: 0; duration: Style.duration(320); easing.type: Easing.InQuad }
        NumberAnimation { target: ball; property: "dropY"; to: -3; duration: Style.duration(90); easing.type: Easing.OutQuad }
        NumberAnimation { target: ball; property: "dropY"; to: 0; duration: Style.duration(90); easing.type: Easing.InQuad }
        onFinished: {
          spin.stop()
          var opened = fall.opened
          ball.run([
            { f: 3, ms: 120 },
            { f: 20, ms: 80 },
            { f: 21, ms: 80, call: opened },
            { f: 22, ms: 90 }
          ], null)
        }
      }

      // Opens, draws the Pokémon in, shakes three times, sparkles.
      function capture(pulling, done) {
        var list = []
        for (var f = 4; f <= 14; f++) list.push({ f: f, ms: 70, call: f === 7 ? pulling : null })
        var shakes = [-18, 18, -12, 12, 0]
        for (var k = 0; k < 5; k++) list.push({ f: 15 + k, ms: 220, r: shakes[k] })
        for (var g = 27; g <= 31; g++) list.push({ f: g, ms: 90 })
        run(list, done)
      }

      NumberAnimation {
        id: fadeOut
        target: ball
        property: "opacity"
        to: 0
        duration: Style.duration(120)
        onFinished: {
          var after = ball.finished
          ball.destroy()
          if (after) after()
        }
      }
    }
  }

  Process {
    id: scan
    command: ["find", root.pluginDir + "/assets/pokemon", "-mindepth", "2", "-maxdepth", "2",
      "-name", "AnimData.xml", "-type", "f"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.buildRoster(text)
    }
  }

  // --- helpers -----------------------------------------------------------------

  function randBetween(a, b) { return Math.round(a + Math.random() * Math.max(0, b - a)) }

  // table: [[value, weight], ...]
  function weightedPick(table) {
    var total = 0
    for (var i = 0; i < table.length; i++) total += table[i][1]
    var r = Math.random() * total
    for (var j = 0; j < table.length; j++) {
      r -= table[j][1]
      if (r < 0) return table[j][0]
    }
    return table[table.length - 1][0]
  }

  // The drawn hop's rise above the ground on each of its 10 frames, the same
  // for every Pokémon PMD draws.
  readonly property var hopProfile: [0, 11, 17, 21, 22, 22, 21, 17, 11, 0]

  // --- one Pokémon -----------------------------------------------------------

  // Drawn from a PMD SpriteCollab sheet set, 1:1 with no smoothing so the
  // pixel art stays crisp. Each one runs its own clock.
  component Pet: Item {
    id: pet

    property string petName: ""
    property string spriteDir: ""
    property bool active: false
    property real minCx: 0
    property real maxCx: 0
    // y of the ground line in the parent; the feet stand on it.
    property real groundY: 0

    property var anims: ({})
    property bool loaded: false
    property bool started: false

    // What's drawn.
    property string anim: "Idle"
    property int frame: 0
    property bool looping: true
    property int holdMs: 0
    property bool holding: false
    property var onDone: null
    // Plays the animation faster (above 1) or slower; a run is a fast walk.
    property real animRate: 1
    property bool facingRight: true
    // Centre of the body along the bar.
    property real cx: 0
    // px/s while the current animation plays: + forward, - backward.
    property real moveSpeed: 0
    onMoveSpeedChanged: if (moveSpeed !== 0) root.moving = true

    // The step it's on: walk, stand, look, gesture, hop or sleep. Steps last
    // a few seconds and the next is picked at random when one ends.
    property string doing: ""
    // What the bar sees: walk, idle, hop, sleep, waking or leaving.
    property string mode: ""
    // The last two steps, so none comes up three times running.
    property var history: []
    property var gait: ({ speed: 1, rate: 1 })
    property string gesture: ""
    property bool gestureDone: false
    property int hopsLeft: 0
    // In a one-off (a trip, a flinch, a fight); the next step waits.
    property bool busy: false
    property bool pendingPick: false
    readonly property real walkSpeed: 16 + Math.random() * 8

    // Ditto's current form: the sheets drawn and whose height they use.
    readonly property bool isDitto: petName === "ditto" || petName === "ditto-shiny"
    property string drawDir: spriteDir
    property string formName: ""
    property var ownAnims: ({})
    property var pendingForm: null
    property bool transforming: false

    readonly property var info: anims[anim] || null
    readonly property int frameW: info ? info.w : 0
    readonly property int frameH: info ? info.h : 0
    // PMD frames are centred on the creature, with its feet a few px below
    // the centre (where its Shadow sheet sits).
    // A shiny shares its normal form's frames, so it shares its offset too.
    readonly property int feetBelowCentre: root.feetOverride[(formName || petName).replace(/-shiny$/, "")] || 7
    readonly property real hopDrop: anim === "Hop"
      ? (root.hopProfile[Math.min(frame, root.hopProfile.length - 1)] || 0) * (1 - Math.min(1, root.maxHopRise / 22))
      : 0

    width: frameW
    height: frameH
    x: Math.round(cx - frameW / 2)
    y: Math.round(groundY - frameH / 2 - feetBelowCentre + hopDrop)
    visible: loaded && !hiddenForBall

    // --- going into and coming out of the ball ---

    // Comes out of a ball instead of just appearing.
    property bool arriving: false
    property bool leaving: false
    property bool hiddenForBall: false
    property real popScale: 1
    property color tint: "white"
    property real tintAmount: 0
    property real pullTo: 0

    transform: Scale {
      origin.x: pet.frameW / 2
      origin.y: pet.frameH / 2 + pet.feetBelowCentre
      xScale: pet.popScale
      yScale: pet.popScale
    }

    // The tint only exists while it shows.
    layer.enabled: tintAmount > 0
    layer.effect: MultiEffect {
      colorization: pet.tintAmount
      colorizationColor: pet.tint
    }

    ParallelAnimation {
      id: appearAnim
      NumberAnimation { target: pet; property: "popScale"; from: 0.3; to: 1; duration: Style.duration(220); easing.type: Easing.OutCubic }
      NumberAnimation { target: pet; property: "opacity"; from: 0; to: 1; duration: Style.duration(160); easing.type: Easing.OutCubic }
      NumberAnimation { target: pet; property: "tintAmount"; from: 1; to: 0; duration: Style.duration(300); easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
      id: pullAnim
      NumberAnimation { target: pet; property: "tintAmount"; to: 1; duration: Style.duration(120); easing.type: Easing.OutCubic }
      ParallelAnimation {
        NumberAnimation { target: pet; property: "popScale"; to: 0.15; duration: Style.duration(280); easing.type: Easing.OutCubic }
        NumberAnimation { target: pet; property: "opacity"; to: 0; duration: Style.duration(280); easing.type: Easing.OutCubic }
        NumberAnimation { target: pet; property: "cx"; to: pet.pullTo; duration: Style.duration(280); easing.type: Easing.OutCubic }
      }
      onFinished: pet.hiddenForBall = true
    }

    function appear() {
      hiddenForBall = false
      tint = "white"
      appearAnim.restart()
      facingRight = Math.random() < 0.5
      nextStep("hop")
    }

    // Goes back into a ball dropped beside it, then calls done().
    function leave(done) {
      if (leaving) return
      leaving = true
      busy = true
      mode = "leaving"
      stopTimers()
      flashIn.stop()
      flashOut.stop()
      play("Idle", {})
      var dir = facingRight ? 1 : -1
      var bx = cx + dir * 18
      if (bx > maxCx || bx < minCx) { dir = -dir; bx = cx + dir * 18; facingRight = dir > 0 }
      pullTo = bx
      root.catchBall(bx, function() {
        pet.tint = "#ff4040"
        pullAnim.restart()
      }, done)
    }

    // --- drawing ---

    // opts: once (play through, then call `then` or go back to the step's
    // loop), hold (ms on the last frame), move (px/s), rate (speed-up),
    // then (function). A missing animation is skipped.
    function play(name, opts) {
      opts = opts || {}
      holdTimer.stop()
      holding = false
      if (!anims[name]) {
        if (opts.once) Qt.callLater(opts.then ? opts.then : endInterruption)
        return false
      }
      anim = name
      looping = !opts.once
      holdMs = opts.hold || 0
      onDone = opts.then || null
      moveSpeed = opts.move || 0
      animRate = opts.rate || 1
      frame = 0
      ticker.restart()
      return true
    }

    function finishOnce() {
      var next = onDone
      onDone = null
      moveSpeed = 0
      if (next) next()
      else endInterruption()
    }

    // The first of `names` this Pokémon has, or "".
    function firstAnim(names) {
      for (var i = 0; i < names.length; i++) if (anims[names[i]]) return names[i]
      return ""
    }

    // How long an animation takes to play once, in ms.
    function animMs(name) {
      var a = anims[name]
      if (!a) return 0
      var t = 0
      for (var i = 0; i < a.durations.length; i++) t += a.durations[i]
      return Math.round(t * 1000 / 60)
    }

    // The whole sheet is loaded once and slid behind a frame-sized window,
    // so changing frames costs nothing (cutting each frame out would decode
    // the PNG again every time).
    Item {
      width: pet.frameW
      height: pet.frameH
      clip: true

      Image {
        id: sheet
        source: pet.info && pet.drawDir ? "file://" + pet.drawDir + "/" + pet.info.file + "-Anim.png" : ""
        smooth: false
        // A sheet with 8 rows has one per direction (0 down, 2 right, 6 left);
        // a single-row sheet faces the viewer.
        readonly property bool directional: sourceSize.height >= pet.frameH * 8
        x: -pet.frame * pet.frameW
        y: -(directional ? (pet.facingRight ? 2 : 6) : 0) * pet.frameH
      }
    }

    Timer {
      id: ticker
      running: pet.active && pet.info !== null && !pet.holding
      repeat: true
      interval: pet.info ? Math.max(1, Math.round(pet.info.durations[Math.min(pet.frame, pet.info.durations.length - 1)] * 1000 / 60 / pet.animRate)) : 1000
      onTriggered: {
        var n = pet.info.durations.length
        if (pet.frame + 1 < n) { pet.frame++; return }
        if (pet.looping) { pet.frame = 0; return }
        if (pet.holdMs > 0) {
          pet.holding = true
          holdTimer.restart()
          return
        }
        pet.finishOnce()
      }
    }

    Timer {
      id: holdTimer
      interval: Math.max(1, pet.holdMs)
      onTriggered: {
        pet.holding = false
        pet.finishOnce()
      }
    }

    // --- steps ---

    readonly property var gestures: ["Eat", "Sit", "Pose", "Nod", "LookUp", "DeepBreath"]

    function availableGestures() {
      return gestures.filter(function(g) { return !!pet.anims[g] })
    }

    // [[step, weight], ...] this Pokémon can do next.
    function stepTable(exclude) {
      var w = root.stepWeights
      var have = {
        walk: true, stand: true, look: true,
        gesture: availableGestures().length > 0,
        hop: !!anims.Hop, sleep: !!anims.Sleep
      }
      var repeated = history.length === 2 && history[0] === history[1] ? history[0] : ""
      var out = []
      for (var s in have)
        if (have[s] && (w[s] || 0) > 0 && s !== exclude && s !== repeated) out.push([s, w[s]])
      return out.length ? out : [["stand", 1]]
    }

    // Ends the current step and starts a random next one (waking up first
    // if asleep). `exclude` is a step not to pick this time.
    function nextStep(exclude) {
      stopStepTimers()
      if (mode === "sleep") {
        mode = "waking"
        busy = true
        play("Wake", { once: true, then: function() { pet.busy = false; pet.beginStep(pet.pickStep("sleep")) } })
        return
      }
      beginStep(pickStep(exclude))
    }

    function pickStep(exclude) {
      var s = root.weightedPick(stepTable(exclude))
      history = [s].concat(history).slice(0, 2)
      return s
    }

    function beginStep(s) {
      doing = s
      gestureDone = false
      var ms = root.randBetween(root.stepMinMs, root.stepMaxMs)
      if (s === "walk") {
        mode = "walk"
        if (Math.random() < 0.4) facingRight = !facingRight
        // Mostly a walk; sometimes a stroll, now and then a run.
        gait = root.weightedPick([[{ speed: 1, rate: 1 }, 5], [{ speed: 0.5, rate: 0.6 }, 2], [{ speed: 2.2, rate: 1.8 }, 1]])
        if (Math.random() < root.mishapChance) {
          mishapTimer.interval = Math.round(ms * (0.2 + Math.random() * 0.6))
          mishapTimer.restart()
        }
      } else if (s === "hop") {
        mode = "hop"
        hopsLeft = 1 + Math.floor(Math.random() * 3)
        ms = 0
      } else if (s === "sleep") {
        mode = "sleep"
        ms = root.randBetween(root.sleepMinMs, root.sleepMaxMs)
      } else {
        mode = "idle"
        if (s === "look") {
          lookTimer.interval = 800 + Math.random() * 1600
          lookTimer.restart()
        } else if (s === "gesture") {
          var g = availableGestures()
          gesture = g[Math.floor(Math.random() * g.length)]
          ms = animMs(gesture) + root.randBetween(1000, 3000)
        }
      }
      root.log(petName + ": " + s + (s === "gesture" ? " (" + gesture + ")" : "")
        + (s === "walk" ? " at " + gait.speed + "x" : "") + (ms ? " for " + Math.round(ms / 1000) + "s" : ""))
      if (ms > 0) {
        stepTimer.interval = ms
        stepTimer.restart()
      }
      resume()
    }

    // Plays the current step (again, after an interruption).
    function resume() {
      if (doing === "walk") play("Walk", { move: walkSpeed * gait.speed, rate: gait.rate })
      else if (doing === "hop") hopOnce()
      else if (doing === "sleep") play("Sleep", {})
      else if (doing === "gesture" && !gestureDone)
        play(gesture, { once: true, then: function() { pet.gestureDone = true; pet.play("Idle", {}) } })
      else play("Idle", {})
    }

    function hopOnce() {
      if (hopsLeft <= 0) { nextStep(); return }
      hopsLeft--
      play("Hop", { once: true, then: hopOnce })
    }

    function endInterruption() {
      busy = false
      if (pendingPick) {
        pendingPick = false
        nextStep()
      } else {
        resume()
      }
    }

    function stopStepTimers() {
      stepTimer.stop()
      lookTimer.stop()
      mishapTimer.stop()
    }

    function stopTimers() {
      stopStepTimers()
      holdTimer.stop()
      petTimer.stop()
      dittoTimer.stop()
    }

    // The end of the current step.
    Timer {
      id: stepTimer
      onTriggered: {
        if (pet.busy) pet.pendingPick = true
        else pet.nextStep()
      }
    }

    // Looking around: turns this way and that.
    Timer {
      id: lookTimer
      repeat: true
      onTriggered: {
        if (!pet.busy && pet.doing === "look") pet.facingRight = !pet.facingRight
        interval = 800 + Math.random() * 1600
      }
    }

    // Partway through some walks: a trip, tumble or faint.
    Timer {
      id: mishapTimer
      onTriggered: {
        if (pet.busy || pet.doing !== "walk") return
        var options = ["Trip", "Tumble", "Faint"].filter(function(n) { return !!pet.anims[n] })
        if (options.length === 0) return
        var mishap = options[Math.floor(Math.random() * options.length)]
        root.log(pet.petName + ": " + mishap)
        pet.busy = true
        if (mishap === "Faint") {
          pet.play("Faint", { once: true, hold: root.faintHoldMs, then: function() {
            pet.play("Wake", { once: true })
          } })
        } else {
          pet.play(mishap, { once: true })
        }
      }
    }

    // --- being poked, fighting, being petted ---

    // Clicked: flinch (waking up first if asleep). Without a flinch it's
    // hurt, and without that it hops.
    function poke() {
      if (!active || !loaded || mode === "" || leaving || hiddenForBall || transforming) return
      var wasAsleep = mode === "sleep"
      busy = true
      var flinch = function() {
        var name = pet.firstAnim(["Cringe", "Hurt", "Hop"]) || "Idle"
        pet.play(name, { once: true, hold: name === "Hop" ? 0 : root.cringeHoldMs, then: function() {
          if (wasAsleep) {
            pet.busy = false
            pet.pendingPick = false
            pet.nextStep("sleep")
          } else {
            pet.endInterruption()
          }
        } })
      }
      if (wasAsleep) {
        stopStepTimers()
        mode = "waking"
        play("Wake", { once: true, then: flinch })
      } else {
        flinch()
      }
    }

    function canMeet() {
      return active && loaded && !busy && (mode === "walk" || mode === "idle")
    }

    // Met `other` and they're fighting: face it and attack, get knocked
    // back, then the winner celebrates and the loser goes down. Both end up
    // facing away so they don't walk straight back into each other.
    function fight(other, wins) {
      busy = true
      facingRight = other.cx > cx
      var after = wins ? celebrate : collapse
      play("Shoot", { once: true, then: function() {
        var knock = pet.firstAnim(["TumbleBack", "Hurt"])
        if (!knock) { after(); return }
        pet.play(knock, { once: true, move: wins ? -20 : -40, then: after })
      } })
    }

    function celebrate() {
      play(firstAnim(["Pose", "Hop"]) || "Idle", { once: true, then: function() {
        pet.facingRight = !pet.facingRight
        pet.endInterruption()
      } })
    }

    function collapse() {
      play(firstAnim(["Faint", "Tumble", "Hurt", "Cringe"]) || "Idle", { once: true, hold: root.faintHoldMs, then: function() {
        pet.play("Wake", { once: true, then: function() {
          pet.facingRight = !pet.facingRight
          pet.endInterruption()
        } })
      } })
    }

    // Hovered: stops walking so it can be petted, and after petHoverMs does
    // something happy, once per hover. A sleeping one doesn't notice.
    property bool hovered: false
    property bool stoppedForHover: false

    onHoveredChanged: {
      root.log(petName + ": hovered " + hovered + " (busy " + busy + ", mode " + mode + ", transforming " + transforming + ")")
      if (hovered) {
        petTimer.restart()
        if (doing === "walk" && !busy && !transforming && active) {
          stoppedForHover = true
          play("Idle", {})
        }
      } else {
        petTimer.stop()
        if (stoppedForHover) {
          stoppedForHover = false
          if (!busy && doing === "walk") resume()
        }
      }
    }

    Timer {
      id: petTimer
      interval: root.petHoverMs
      onTriggered: pet.petted()
    }

    function petted() {
      if (!active || !loaded || busy || leaving || hiddenForBall || transforming
          || mode === "sleep" || mode === "waking" || mode === "") return
      var choices = ["Pose", "Nod", "Hop"].filter(function(n) { return !!pet.anims[n] })
      var name = choices.length ? choices[Math.floor(Math.random() * choices.length)] : "Idle"
      root.log(petName + ": petted, " + name)
      stoppedForHover = false
      busy = true
      play(name, { once: true, then: function() { pet.endInterruption() } })
    }

    // --- Ditto ---

    // Now and then Ditto wobbles, flashes white and becomes a random Pokémon
    // from assets/pokemon/ (shiny Ditto picks only shinies), then later
    // changes back the same way.
    function scheduleDitto(minMs, maxMs) {
      if (!isDitto) return
      dittoTimer.interval = root.randBetween(minMs, maxMs)
      dittoTimer.restart()
    }

    Timer {
      id: dittoTimer
      onTriggered: pet.dittoTick()
    }

    function dittoTick() {
      // Busy or asleep: try again shortly.
      if (!active || busy || leaving || hiddenForBall || mode === "sleep" || mode === "waking") {
        dittoTimer.interval = 5000
        dittoTimer.restart()
        return
      }
      if (formName) changeBack()
      else transformInto(pickForm())
    }

    function pickForm() {
      var shiny = /-shiny$/.test(petName)
      var choices = root.allPets.filter(function(p) {
        return /-shiny$/.test(p.name) === shiny && !/^ditto(-shiny)?$/.test(p.name)
      })
      return choices.length ? choices[Math.floor(Math.random() * choices.length)] : null
    }

    function transformInto(target) {
      if (!target) { scheduleDitto(root.dittoEveryMinMs, root.dittoEveryMaxMs); return }
      root.log(petName + ": transforms into " + target.name)
      transforming = true
      busy = true
      stopStepTimers()
      play("Charge", { once: true, then: function() {
        pet.flash(function() { pet.pendingForm = target })
      } })
    }

    // The new form's AnimData.xml has loaded (or failed to).
    function formLoaded(xml) {
      if (!transforming || !pendingForm) return
      var parsed = root.parseAnimData(xml)
      if (!parsed.Idle || !parsed.Walk) {
        console.warn("[poke-pets] " + petName + ": can't become " + pendingForm.name)
        pendingForm = null
        unflash(function() { pet.finishTransform(root.dittoEveryMinMs, root.dittoEveryMaxMs) })
        return
      }
      anims = parsed
      drawDir = pendingForm.dir
      formName = pendingForm.name
      play("Idle", {})
      unflash(function() { pet.finishTransform(root.dittoFormMinMs, root.dittoFormMaxMs) })
    }

    function changeBack() {
      root.log(petName + ": changes back")
      transforming = true
      busy = true
      stopStepTimers()
      flash(function() {
        pet.pendingForm = null
        pet.anims = pet.ownAnims
        pet.drawDir = pet.spriteDir
        pet.formName = ""
        pet.play("Idle", {})
        pet.unflash(function() {
          pet.play("Charge", { once: true, then: function() {
            pet.finishTransform(root.dittoEveryMinMs, root.dittoEveryMaxMs)
          } })
        })
      })
    }

    function finishTransform(minMs, maxMs) {
      transforming = false
      busy = false
      pendingPick = false
      nextStep()
      scheduleDitto(minMs, maxMs)
    }

    FileView {
      id: formView
      path: pet.pendingForm ? pet.pendingForm.dir + "/AnimData.xml" : ""
      printErrors: true
      onLoaded: pet.formLoaded(text())
      onLoadFailed: pet.formLoaded("")
    }

    function flash(then) {
      tint = "white"
      flashIn.then = then
      flashIn.restart()
    }

    function unflash(then) {
      flashOut.then = then
      flashOut.restart()
    }

    NumberAnimation {
      id: flashIn
      property var then: null
      target: pet; property: "tintAmount"; to: 1
      duration: Style.duration(180); easing.type: Easing.OutCubic
      onFinished: { var t = then; then = null; if (t) t() }
    }

    NumberAnimation {
      id: flashOut
      property var then: null
      target: pet; property: "tintAmount"; to: 0
      duration: Style.duration(260); easing.type: Easing.OutCubic
      onFinished: { var t = then; then = null; if (t) t() }
    }

    // --- moving ---

    // Called by the layer about 30 times a second.
    function step(dt) {
      if (!active || holding || moveSpeed === 0) return
      var dir = facingRight ? 1 : -1
      cx += dir * moveSpeed * dt
      var turnable = doing === "walk" && !busy
      if (cx < minCx) { cx = minCx; if (turnable) facingRight = true }
      else if (cx > maxCx) { cx = maxCx; if (turnable) facingRight = false }
      // Now and then turn around for no reason.
      if (turnable && Math.random() < dt / 25) facingRight = !facingRight
    }

    function start() {
      if (isDitto) scheduleDitto(root.dittoEveryMinMs, root.dittoEveryMaxMs)
      if (arriving) {
        hiddenForBall = true
        cx = minCx + Math.random() * Math.max(0, maxCx - minCx)
        root.dropBall(cx, function() { pet.appear() })
        return
      }
      cx = minCx + Math.random() * Math.max(0, maxCx - minCx)
      facingRight = Math.random() < 0.5
      nextStep("hop")
    }

    onActiveChanged: {
      if (!loaded || leaving || mode === "") return
      if (active) {
        // Hops end on their own; every other step gets a fresh timer.
        if (doing !== "hop") stepTimer.restart()
        if (doing === "look") lookTimer.restart()
        if (holding) holdTimer.restart()
        if (isDitto && !transforming) dittoTimer.restart()
      } else {
        stopTimers()
      }
    }

    FileView {
      path: pet.spriteDir ? pet.spriteDir + "/AnimData.xml" : ""
      printErrors: true
      onLoaded: {
        if (pet.started) return
        pet.ownAnims = root.parseAnimData(text())
        pet.anims = pet.ownAnims
        pet.loaded = !!pet.anims.Idle && !!pet.anims.Walk
        if (!pet.loaded) { console.warn("[poke-pets] " + pet.petName + ": no Idle/Walk animation"); return }
        pet.started = true
        pet.start()
      }
    }

    // Clicks and hovers land on the body, not the whole (mostly empty) frame.
    MouseArea {
      x: pet.frameW / 2 - 12
      y: pet.frameH / 2 + pet.feetBelowCentre - 22
      width: 24
      height: 22
      acceptedButtons: Qt.LeftButton
      hoverEnabled: true
      onContainsMouseChanged: pet.hovered = containsMouse
      onClicked: pet.poke()
    }
  }

  // --- the layer -------------------------------------------------------------

  // Pairs that have met and not yet moved apart.
  property var engaged: ({})
  // Whether anyone is moving; the movement timer runs only while so.
  property bool moving: false

  function checkMeetings(pets) {
    for (var i = 0; i < pets.length; i++) {
      for (var j = i + 1; j < pets.length; j++) {
        var a = pets[i], b = pets[j]
        if (!a || !b) continue
        var key = a.petName + "|" + b.petName
        var d = Math.abs(a.cx - b.cx)
        if (d > meetDistance * 2) { if (engaged[key]) delete engaged[key]; continue }
        if (d >= meetDistance || engaged[key]) continue
        engaged[key] = true
        if (!a.canMeet() || !b.canMeet()) continue
        var approaching = (a.mode === "walk" && a.facingRight === (b.cx > a.cx))
          || (b.mode === "walk" && b.facingRight === (a.cx > b.cx))
        if (!approaching) continue
        if (Math.random() < fightChance) {
          var aWins = Math.random() < 0.5
          log(a.petName + " and " + b.petName + " fight; " + (aWins ? a.petName : b.petName) + " wins")
          a.fight(b, aWins)
          b.fight(a, !aWins)
        } else {
          log(a.petName + " and " + b.petName + " pass")
        }
      }
    }
  }

  Item {
    id: petLayer
    readonly property string screenName: Screen.name
    parent: root.host
    visible: root.active
    width: parent ? parent.width : 0
    height: parent ? parent.height : 0

    Repeater {
      id: pets
      model: root.host ? petModel : null
      delegate: Pet {
        required property string name
        required property string dir
        required property bool byBall
        petName: name
        spriteDir: dir
        arriving: byBall
        active: root.active
        minCx: root.edgeInset + root.bodyHalf
        maxCx: petLayer.width - root.edgeInset - root.bodyHalf
        groundY: petLayer.height
      }
    }

    // Moves everyone and notices meetings.
    Timer {
      interval: 33
      repeat: true
      running: root.active && root.moving && pets.count > 0
      property real last: 0
      onRunningChanged: last = 0
      onTriggered: {
        var now = Date.now()
        var dt = last ? Math.min(0.1, (now - last) / 1000) : interval / 1000
        last = now
        var list = []
        var anyMoving = false
        for (var i = 0; i < pets.count; i++) {
          var p = pets.itemAt(i)
          if (!p) continue
          p.step(dt)
          if (p.moveSpeed !== 0) anyMoving = true
          list.push(p)
        }
        root.checkMeetings(list)
        if (!anyMoving) root.moving = false
      }
    }
  }
}
