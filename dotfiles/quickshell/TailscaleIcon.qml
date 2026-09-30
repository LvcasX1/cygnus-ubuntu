import QtQuick

// The Tailscale mark: a 3×3 grid of dots, the middle row and centre column
// solid and the four corners faded.
//
// Taken from TailscaleIcon.qml in basecamp/omarchy's omarchy.tailscale plugin
// (MIT), with its palette imports dropped so the colour comes from whatever
// draws it — the same treatment AirPodsIcon.qml gets. Upstream draws the mark
// rather than loading the SVG because Qt's SVG renderer is unreliable at bar
// sizes; the silhouette is the official one either way.
//
// JetBrainsMono Nerd Font has no Tailscale glyph at all, so unlike every other
// module in the right section this one cannot simply be typed.
Item {
  id: root

  property real iconSize: 16
  property color color: "#cacccc"
  property color badgeColor: "#de6145"
  property color badgeTextColor: "#101315"
  // The slash across the mark: Tailscale is installed but switched off.
  property bool crossed: false
  // The corner badge: this node has never been authorised.
  property bool warning: false

  implicitWidth: iconSize
  implicitHeight: iconSize

  readonly property real dotSize: Math.max(2, root.iconSize * 0.24)
  readonly property real mid: (root.iconSize - dotSize) / 2
  readonly property real end: root.iconSize - dotSize

  Dot { x: 0;         y: 0;         opacity: 0.24 }
  Dot { x: root.mid;  y: 0;         opacity: 0.24 }
  Dot { x: root.end;  y: 0;         opacity: 0.24 }
  Dot { x: 0;         y: root.mid;  opacity: 1.0  }
  Dot { x: root.mid;  y: root.mid;  opacity: 1.0  }
  Dot { x: root.end;  y: root.mid;  opacity: 1.0  }
  Dot { x: 0;         y: root.end;  opacity: 0.24 }
  Dot { x: root.mid;  y: root.end;  opacity: 1.0  }
  Dot { x: root.end;  y: root.end;  opacity: 0.24 }

  Rectangle {
    visible: root.crossed
    anchors.centerIn: parent
    width: parent.width * 1.22
    height: Math.max(2, parent.height * 0.14)
    radius: height / 2
    color: root.color
    rotation: -45
  }

  Rectangle {
    visible: root.warning
    width: Math.max(7, parent.width * 0.42)
    height: width
    radius: width / 2
    color: root.badgeColor
    // Punched out of the mark rather than laid over it, so the badge reads as
    // a badge at 15px instead of as a tenth dot.
    border.width: 1
    border.color: root.badgeTextColor
    anchors.right: parent.right
    anchors.bottom: parent.bottom

    Text {
      anchors.centerIn: parent
      text: "!"
      color: root.badgeTextColor
      font.family: "JetBrainsMono Nerd Font"
      font.pixelSize: Math.max(6, parent.height * 0.72)
      font.bold: true
      renderType: Text.NativeRendering
    }
  }

  component Dot: Rectangle {
    width: root.dotSize
    height: root.dotSize
    radius: width / 2
    color: root.color
  }
}
