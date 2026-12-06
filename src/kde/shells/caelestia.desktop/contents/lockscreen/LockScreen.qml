
import QtQuick
import Caelestia
import Caelestia.Services
import M3Shapes

Item {
    id: root

    property bool locked: true
    property bool viewVisible: false
    property string notification

    // The greeter is not the shell, so nothing else loads the shell's translation
    // catalogue here; the qsTr strings of the lock screen and the texts the services
    // build (the weather description) come from it.
    readonly property string language: Translations.activeLanguage

    signal clearPassword()
    signal notificationRepeated()

    onViewVisibleChanged: {
        if (!viewVisible) {
            root.clearPassword();
            return;
        }
        if (viewVisible && lockScreenUi && lockScreenUi.ready && typeof lockScreenUi.ensureAuthenticating === "function") {
            lockScreenUi.ensureAuthenticating();
            if (lockScreenUi.activePasswordPill)
                lockScreenUi.activePasswordPill.forceActiveFocus();
        }
    }

    LayoutMirroring.enabled: Application.layoutDirection === Qt.RightToLeft
    LayoutMirroring.childrenInherit: true
    implicitWidth: 800
    implicitHeight: 600

    LockScreenUi {
        id: lockScreenUi

        anchors.fill: parent
        viewVisible: root.viewVisible
    }
}
