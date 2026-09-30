// SDDM entry point. Everything visual lives in LoginSurface.qml; this file is
// only the wiring between the greeter's context objects and that component.
import QtQuick
import SddmComponents 2.0

Item {
    id: root

    // SDDM resizes the root item to the screen; these are only a sane default
    // for a standalone render.
    width: 2560
    height: 1600

    TextConstants { id: textConstants }

    // theme.conf values arrive as strings, and a key that is absent arrives as
    // undefined — both have to fall back rather than poison a binding with NaN.
    function num(value, fallback) {
        var parsed = parseFloat(value)
        return isNaN(parsed) ? fallback : parsed
    }

    LoginSurface {
        id: surface
        anchors.fill: parent

        backgroundSource: config.background ? Qt.resolvedUrl(config.background) : ""
        uiScale:        root.num(config.uiScale, 1.6)
        backgroundBlur: root.num(config.backgroundBlur, 0.30)
        frostBlur:      root.num(config.frostBlur, 1.0)
        scrimOpacity:   root.num(config.scrimOpacity, 0.18)
        promptWidth:    root.num(config.promptWidth, 320)
        promptCenterY:  root.num(config.promptCenterY, 0.38)
        placeholder:    textConstants.password

        // No user list and no session picker are drawn, so both come from the
        // greeter's memory of the last successful login. defaultUser is the
        // fallback for a machine SDDM has never recorded a login on, where
        // lastUser is empty and the login would fail with nothing to correct.
        onSubmitted: function(password) {
            var user = userModel.lastUser
                     ? userModel.lastUser
                     : (config.defaultUser ? config.defaultUser : "")
            sddm.login(user, password, sessionModel.lastIndex)
        }
    }

    Connections {
        target: sddm

        function onLoginFailed() {
            surface.reset()
            surface.showError(textConstants.loginFailed)
            surface.focusInput()
        }

        function onLoginSucceeded() {
            surface.clearError()
        }

        function onInformationMessage(message) {
            surface.reset()
            surface.showError(message)
            surface.focusInput()
        }
    }
}
