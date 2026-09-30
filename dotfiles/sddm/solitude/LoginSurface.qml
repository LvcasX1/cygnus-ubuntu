// Every pixel of the Solitude login screen, and no SDDM dependency anywhere in
// it. Main.qml wires the greeter's `sddm`/`userModel`/`config` objects into the
// plain properties below, which is what lets this file be rendered standalone
// in a harness (see ../README.md) instead of only inside a live greeter.
import QtQuick
import QtQuick.Effects

Item {
    id: surface

    // ---- inputs, all overridden from theme.conf via Main.qml --------------
    property url    backgroundSource
    // The desktop runs `monitor = , preferred, auto, 1.6`; SDDM has no such
    // scaling, so every size here is authored at 1x and multiplied to land at
    // the same *apparent* size as the session it precedes.
    property real   uiScale: 1.6
    property real   backgroundBlur: 0.30
    property real   frostBlur: 1.0
    property real   scrimOpacity: 0.18
    property real   promptWidth: 320
    // Fraction of screen height for the card's centre. 0.38 puts it in the
    // empty sky of 2-wreakage.jpg, above the skyline and clear of the figure.
    property real   promptCenterY: 0.38
    property string placeholder: "Password"
    property bool   busy: false

    signal submitted(string password)

    // ---- Solitude palette, verbatim from hypr-solitude/README.md ----------
    readonly property color cBackground: "#101315"
    readonly property color cDarker:     "#080a0b"
    readonly property color cForeground: "#cacccc"
    readonly property color cAccent:     "#798186"
    readonly property color cSelection:  "#343d41"
    readonly property color cMuted:      "#4b4e55"
    readonly property color cUrgent:     "#de6145"

    // Blurring an item fades its edges toward transparent, which would draw a
    // dark frame around the screen. The wallpaper layer is oversized by this
    // much — a little past blurMax — so that fade happens off screen instead.
    readonly property real bleed: 28 * uiScale

    readonly property real strokeWidth: 1.5 * uiScale
    readonly property real cardRadius:  10 * uiScale
    readonly property real fontSize:    12 * uiScale
    readonly property real pad:         14 * uiScale

    // Card geometry lives here so the frost mask and the card itself cannot
    // drift apart.
    readonly property real cardW: promptWidth * uiScale
    readonly property real cardH: 44 * uiScale
    readonly property real cardX: (width - cardW) / 2
    readonly property real cardY: height * promptCenterY - cardH / 2

    function focusInput() { input.forceActiveFocus() }
    function reset() { input.text = ""; surface.busy = false }
    function clearError() { errorLabel.text = "" }
    function showError(message) { errorLabel.text = message; shake.restart() }
    function submit() {
        if (surface.busy || input.text.length === 0)
            return
        surface.busy = true
        surface.clearError()
        surface.submitted(input.text)
    }

    // The wallpaper exists only as a texture for the two effects below, so it
    // is never drawn directly. `layer.enabled` makes it a texture provider;
    // `visible: false` keeps the sharp copy off screen. Every layer that the
    // effects touch shares this one oversized geometry, so the frost mask
    // cannot land in a different coordinate space than its source.
    Item {
        id: bgLayer
        x: -surface.bleed
        y: -surface.bleed
        width: surface.width + 2 * surface.bleed
        height: surface.height + 2 * surface.bleed
        visible: false
        layer.enabled: true

        Rectangle { anchors.fill: parent; color: surface.cBackground }

        Image {
            anchors.fill: parent
            source: surface.backgroundSource
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 2560
            asynchronous: false
            cache: true
        }
    }

    // The wallpaper as the user sees it: softened just enough that the card is
    // the only sharp thing on screen. This is the whole "blur" of the theme —
    // the frost below cannot do it, because the sky the card sits in is flat.
    MultiEffect {
        x: bgLayer.x
        y: bgLayer.y
        width: bgLayer.width
        height: bgLayer.height
        source: bgLayer
        // Auto-padding grows the effect's geometry to fit the blur and would
        // put every layer here on a different origin. The bleed above already
        // buys the room it was trying to add.
        autoPaddingEnabled: false
        blurEnabled: surface.backgroundBlur > 0
        blur: surface.backgroundBlur
        blurMax: Math.min(64, Math.round(24 * surface.uiScale))
    }

    // Frosted glass, clipped to the card. One MultiEffect does both the blur
    // and the rounded clip; maskThresholdMin has to be raised off 0 or the
    // mask's transparent area passes straight through and nothing is clipped.
    MultiEffect {
        x: bgLayer.x
        y: bgLayer.y
        width: bgLayer.width
        height: bgLayer.height
        source: bgLayer
        visible: surface.frostBlur > 0
        autoPaddingEnabled: false
        blurEnabled: surface.frostBlur > 0
        blur: surface.frostBlur
        // MultiEffect supports blurMax up to 64. Past that its downsampled blur
        // levels break up, and the card fills with vertical bands of whatever
        // wallpaper colours sit under it instead of an even frost — which is
        // what 64 * uiScale (102 at 1.6) produced.
        blurMax: 64
        maskEnabled: true
        maskSource: cardMask
        maskThresholdMin: 0.5
        maskSpreadAtMin: 0.05
    }

    Item {
        id: cardMask
        x: bgLayer.x
        y: bgLayer.y
        width: bgLayer.width
        height: bgLayer.height
        visible: false
        layer.enabled: true

        Rectangle {
            x: surface.cardX - cardMask.x
            y: surface.cardY - cardMask.y
            width: surface.cardW
            height: surface.cardH
            radius: surface.cardRadius
            color: "white"
        }
    }

    // Drawn over the frost, not under it, so the whole screen is dimmed by the
    // same amount and the card area does not read as a lighter patch.
    Rectangle {
        anchors.fill: parent
        color: surface.cDarker
        opacity: surface.scrimOpacity
    }

    // Clicking anywhere puts the caret back in the field. There is nothing
    // else on this screen to click.
    MouseArea {
        anchors.fill: parent
        onClicked: surface.focusInput()
    }

    Item {
        id: card
        x: surface.cardX + shakeX
        y: surface.cardY
        width: surface.cardW
        height: surface.cardH

        property real shakeX: 0

        // Qt has no gradient border, so the outer rectangle *is* the stroke and
        // the fill insets by its width — the same two-rectangle trick bar.qml
        // uses for the island chrome, and the same accent-to-foreground pair
        // Hyprland paints around the focused window.
        Rectangle {
            anchors.fill: parent
            radius: surface.cardRadius
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "#ee798186" }
                GradientStop { position: 1.0; color: "#eecacccc" }
            }

            Rectangle {
                anchors.fill: parent
                anchors.margins: surface.strokeWidth
                radius: surface.cardRadius - surface.strokeWidth
                color: surface.cBackground
                // With frost on, lower so the glass behind it reads. With it off,
                // fully opaque: at the bar's 0.96 the blurred wallpaper under the
                // card blended in unevenly and left a visibly darker patch behind
                // the placeholder.
                opacity: surface.frostBlur > 0 ? 0.72 : 1.0
            }
        }

        Text {
            id: caret
            anchors.left: parent.left
            anchors.leftMargin: surface.pad
            anchors.verticalCenter: parent.verticalCenter
            text: "❯"
            color: surface.cAccent
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: surface.fontSize
        }

        TextInput {
            id: input
            anchors.left: caret.right
            anchors.leftMargin: 10 * surface.uiScale
            anchors.right: parent.right
            anchors.rightMargin: surface.pad
            anchors.verticalCenter: parent.verticalCenter

            echoMode: TextInput.Password
            passwordCharacter: "•"
            passwordMaskDelay: 0
            color: surface.cForeground
            selectionColor: surface.cSelection
            selectedTextColor: surface.cForeground
            selectByMouse: true
            clip: true
            enabled: !surface.busy
            opacity: surface.busy ? 0.45 : 1.0
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: surface.fontSize

            onTextChanged: surface.clearError()
            Keys.onReturnPressed: surface.submit()
            Keys.onEnterPressed: surface.submit()

            Behavior on opacity { NumberAnimation { duration: 120 } }
        }

        Text {
            anchors.left: input.left
            anchors.verticalCenter: input.verticalCenter
            text: surface.placeholder
            color: surface.cMuted
            font: input.font
            opacity: (input.text.length === 0 && !surface.busy) ? 1 : 0
            visible: opacity > 0

            Behavior on opacity { NumberAnimation { duration: 120 } }
        }
    }

    // The one warm colour in the palette, spent on the one thing worth
    // interrupting for. Empty — and therefore invisible — until it isn't.
    Text {
        id: errorLabel
        anchors.horizontalCenter: parent.horizontalCenter
        y: surface.cardY + surface.cardH + 18 * surface.uiScale
        color: surface.cUrgent
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 10 * surface.uiScale
        opacity: text.length > 0 ? 1 : 0

        Behavior on opacity { NumberAnimation { duration: 160 } }
    }

    // Short and flat, in the spirit of the compositor's animation block.
    SequentialAnimation {
        id: shake
        NumberAnimation { target: card; property: "shakeX"; to: -5 * surface.uiScale; duration: 45 }
        NumberAnimation { target: card; property: "shakeX"; to:  5 * surface.uiScale; duration: 45 }
        NumberAnimation { target: card; property: "shakeX"; to: -3 * surface.uiScale; duration: 45 }
        NumberAnimation { target: card; property: "shakeX"; to:  0; duration: 60; easing.type: Easing.OutQuint }
    }

    Component.onCompleted: surface.focusInput()
}
