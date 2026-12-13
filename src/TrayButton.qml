import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The Poke Pets button in the tray drawer. Its card lists every Pokémon in
// assets/, grouped by generation; tick up to maxPets to put them on the bar.
// The roster and the selection belong to the copy running the Pokémon
// (PetsLayer.qml); this is only the menu over them.
//
// Built by PokePetsWidget.qml from this file's text; saving it rebuilds the
// button within a second.
Item {
  id: root

  property string pluginDir: ""
  // PokePetsWidget.qml builds this with itself as the parent.
  readonly property var widget: parent

  anchors.fill: parent
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool popupOpen: false
  function open() { popupOpen = true }
  function close() { popupOpen = false }

  Commons.Translations {
    id: strings
    directory: root.pluginDir ? "file://" + root.pluginDir + "/i18n" : ""
  }

  // Every Poke Pets copy on the bar (PokePetsWidget.qml), this one included.
  function copies() {
    var bar = root.widget ? root.widget.bar : null
    return bar && typeof bar.moduleWidgets === "function" ? bar.moduleWidgets("ddrill.poke-pets") : []
  }

  // The off switch. Off, the Pokémon copy builds nothing (see
  // PokePetsWidget.qml).
  readonly property bool petsOn: root.widget ? root.widget.wantOn !== false : true

  function setOn(on) {
    var all = copies()
    for (var i = 0; i < all.length; i++)
      if (all[i] && typeof all[i].setOn === "function") all[i].setOn(on)
  }

  // The PetsLayer.qml of the copy running the Pokémon, looked up only while
  // the card is open and the switch is on.
  readonly property var petsLayer: {
    if (!popupOpen || !petsOn) return null
    var all = copies()
    for (var i = 0; i < all.length; i++) {
      var item = all[i] ? all[i].layerItem : null
      if (item && typeof item.setSelection === "function") return item
    }
    return null
  }

  // Looked up again each time, so Pokémon added meanwhile show up.
  onPopupOpenChanged: if (popupOpen && petsLayer) petsLayer.rescan()

  readonly property int maxPets: petsLayer ? petsLayer.maxPets : 0
  readonly property var chosen: petsLayer ? petsLayer.chosenNames : []

  // [{ genNumber, pets: [...] }] for the card.
  readonly property var generations: {
    var all = petsLayer ? petsLayer.allPets : []
    var out = []
    for (var i = 0; i < all.length; i++) {
      var p = all[i]
      if (out.length === 0 || out[out.length - 1].genNumber !== p.genNumber)
        out.push({ genNumber: p.genNumber, pets: [] })
      out[out.length - 1].pets.push(p)
    }
    return out
  }

  function isSelected(name) { return chosen.indexOf(name) !== -1 }

  function toggle(name) {
    if (!petsLayer) return
    var next = chosen.slice()
    var at = next.indexOf(name)
    if (at !== -1) next.splice(at, 1)
    else if (next.length < maxPets) next.push(name)
    else return
    petsLayer.setSelection(next)
  }

  // --- the button and card -------------------------------------------------

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.widget ? root.widget.bar : null
    text: "󰐝"
    tooltipText: strings.t("tooltip")
    onPressed: function(mouseButton) { root.popupOpen = !root.popupOpen }
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.widget ? root.widget.bar : null
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(312))
    contentHeight: popup.fittedContentHeight(cardContent.item ? cardContent.item.implicitHeight : 0)

    // Built when the card opens and dropped once it has faded out, so the
    // sprites aren't loaded while it's closed.
    Loader {
      id: cardContent
      width: parent.width
      active: root.popupOpen || popup.visible
      sourceComponent: Component {
        Column {
          id: column
          width: parent.width
          spacing: Style.space(10)

          Column {
            width: parent.width
            spacing: Style.space(2)

            Item {
              width: parent.width
              height: Math.max(title.implicitHeight, onSwitch.implicitHeight)

              Text {
                id: title
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                textFormat: Text.PlainText
                text: strings.t("title")
                color: Commons.Color.popups.text
                font.family: Style.font.family
                font.pixelSize: Style.font.subtitle
                font.bold: true
              }

              ToggleSwitch {
                id: onSwitch
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                checked: root.petsOn
                onToggled: root.setOn(!root.petsOn)
              }
            }

            Text {
              visible: root.petsOn
              textFormat: Text.PlainText
              text: strings.tn("chosen", root.chosen.length)
                .arg(Commons.I18n.formatNumber(root.chosen.length))
                .arg(Commons.I18n.formatNumber(root.maxPets))
              color: Commons.Color.popups.text
              opacity: 0.7
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }
          }

          Text {
            visible: !root.petsOn
            textFormat: Text.PlainText
            text: strings.t("off")
            color: Commons.Color.popups.text
            opacity: 0.7
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          // The ball they arrive and leave in.
          Column {
            visible: root.petsOn && root.petsLayer !== null
            width: column.width
            spacing: Style.space(6)

            Text {
              textFormat: Text.PlainText
              text: strings.t("ball")
              color: Commons.Color.popups.text
              opacity: 0.7
              font.family: Style.font.family
              font.pixelSize: Style.font.bodySmall
            }

            Row {
              spacing: Style.space(6)

              Repeater {
                model: root.petsLayer ? root.petsLayer.balls : []
                delegate: BallTile {
                  required property var modelData
                  ballName: modelData.name
                }
              }
            }
          }

          Text {
            visible: root.petsLayer !== null && root.petsLayer.scanDone && root.generations.length === 0
            textFormat: Text.PlainText
            text: strings.t("empty")
            color: Commons.Color.popups.text
            font.family: Style.font.family
            font.pixelSize: Style.font.body
          }

          Repeater {
            model: root.generations

            delegate: Column {
              id: genBlock
              required property var modelData
              width: column.width
              spacing: Style.space(6)

              Text {
                textFormat: Text.PlainText
                text: strings.t("generation").arg(Commons.I18n.formatNumber(genBlock.modelData.genNumber))
                color: Commons.Color.popups.text
                opacity: 0.7
                font.family: Style.font.family
                font.pixelSize: Style.font.bodySmall
              }

              Flow {
                width: parent.width
                spacing: Style.space(6)

                Repeater {
                  model: genBlock.modelData.pets
                  delegate: Tile {
                    required property var modelData
                    petName: modelData.name
                    spriteDir: modelData.dir
                  }
                }
              }
            }
          }
        }
      }
    }
  }


  // --- one ball in the card -----------------------------------------------

  component BallTile: Item {
    id: ballTile

    property string ballName: ""
    readonly property bool chosen: root.petsLayer !== null && root.petsLayer.ball === ballName
    readonly property int frameSize: root.petsLayer ? root.petsLayer.ballFrame : 64

    width: Style.space(72)
    height: Style.space(52)

    Rectangle {
      anchors.fill: parent
      radius: Style.cornerRadius
      color: ballTile.chosen ? Commons.Color.menu.selectedBackground : "transparent"
      border.width: Math.max(1, Style.space(1))
      border.color: ballTile.chosen ? Commons.Color.accent : Qt.alpha(Commons.Color.popups.text, ballHover.hovered ? 0.35 : 0.12)
    }

    // The closed ball at 1x, as on the bar, from the middle of its frame.
    Item {
      anchors.horizontalCenter: parent.horizontalCenter
      y: Style.space(6)
      width: 20
      height: 20
      clip: true

      Image {
        source: root.petsLayer ? root.petsLayer.ballSheetFor(ballTile.ballName) : ""
        smooth: false
        x: -(ballTile.frameSize / 2 - parent.width / 2)
        y: -((root.petsLayer ? root.petsLayer.ballRestFrame : 3) * ballTile.frameSize + ballTile.frameSize / 2 - parent.height / 2)
      }
    }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Style.space(6)
      width: parent.width - Style.space(8)
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
      textFormat: Text.PlainText
      text: strings.t("ball_" + ballTile.ballName)
      color: ballTile.chosen ? Commons.Color.menu.selectedText : Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }

    HoverHandler { id: ballHover }

    TapHandler {
      onTapped: if (root.petsLayer) root.petsLayer.setBall(ballTile.ballName)
    }
  }

  // --- one Pokémon in the card ---------------------------------------------

  component Tile: Item {
    id: tile

    property string petName: ""
    property string spriteDir: ""
    readonly property bool chosen: root.isSelected(petName)
    readonly property bool full: !chosen && root.chosen.length >= root.maxPets

    // Idle, facing the viewer.
    property var idle: null
    property int frame: 0

    // Where the feet go in the frame, as on the bar (PetsLayer.qml):
    // floaters like Mew sit higher in their frames.
    readonly property int feetBelowCentre: root.petsLayer && root.petsLayer.feetOverride[petName] !== undefined
      ? root.petsLayer.feetOverride[petName] : 7

    width: Style.space(72)
    height: Style.space(64)
    opacity: full ? 0.4 : 1

    Rectangle {
      anchors.fill: parent
      radius: Style.cornerRadius
      color: tile.chosen ? Commons.Color.menu.selectedBackground : "transparent"
      border.width: Math.max(1, Style.space(1))
      border.color: tile.chosen ? Commons.Color.accent : Qt.alpha(Commons.Color.popups.text, hover.hovered && !tile.full ? 0.35 : 0.12)
    }

    Item {
      id: stage
      anchors.horizontalCenter: parent.horizontalCenter
      y: Style.space(4)
      width: parent.width
      height: Style.space(36)
      clip: true

      // Every Pokémon stands on this line, so they line up however tall
      // their frames are.
      readonly property real ground: height - Style.space(4)

      // The whole sheet at 1x, as on the bar, behind a frame-sized window;
      // the first row faces the viewer.
      Item {
        anchors.horizontalCenter: parent.horizontalCenter
        y: tile.idle ? Math.round(stage.ground - tile.idle.h / 2 - tile.feetBelowCentre) : 0
        visible: tile.idle !== null
        width: tile.idle ? tile.idle.w : 0
        height: tile.idle ? tile.idle.h : 0
        clip: true

        Image {
          source: tile.idle ? "file://" + tile.spriteDir + "/" + tile.idle.file + "-Anim.png" : ""
          smooth: false
          x: tile.idle ? -tile.frame * tile.idle.w : 0
        }
      }
    }

    Text {
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.bottom: parent.bottom
      anchors.bottomMargin: Style.space(6)
      width: parent.width - Style.space(8)
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
      textFormat: Text.PlainText
      text: tile.petName.charAt(0).toUpperCase() + tile.petName.slice(1)
      color: tile.chosen ? Commons.Color.menu.selectedText : Commons.Color.popups.text
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }

    HoverHandler { id: hover }

    TapHandler {
      enabled: !tile.full
      onTapped: root.toggle(tile.petName)
    }

    // Animates only while the card is open (it only exists then).
    Timer {
      running: tile.idle !== null
      repeat: true
      interval: tile.idle ? Math.round(tile.idle.durations[Math.min(tile.frame, tile.idle.durations.length - 1)] * 1000 / 60) : 1000
      onTriggered: tile.frame = (tile.frame + 1) % tile.idle.durations.length
    }

    FileView {
      path: tile.spriteDir ? tile.spriteDir + "/AnimData.xml" : ""
      printErrors: false
      onLoaded: tile.idle = root.petsLayer ? root.petsLayer.parseAnimData(text()).Idle || null : null
    }
  }
}
