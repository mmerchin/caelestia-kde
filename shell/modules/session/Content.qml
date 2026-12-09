pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Widgets
import Caelestia
import Caelestia.Config
import Caelestia.Services
import qs.components
import qs.components.controls
import qs.components.effects
import qs.services
import qs.utils

Column {
    id: root

    required property DrawerVisibilities visibilities

    padding: Tokens.padding.large
    rightPadding: CUtils.clamp(padding - Config.border.thickness, 0, padding)
    spacing: Tokens.spacing.large

    SessionButton {
        id: logout

        label: qsTr("Log out")
        icon: Config.session.icons.logout
        command: ["sh", "-c", "qdbus6 org.kde.Shutdown /Shutdown org.kde.Shutdown.logout 2>/dev/null"]

        KeyNavigation.down: shutdown

        Component.onCompleted: forceActiveFocus()

        Connections {
            function onLauncherChanged(): void {
                if (!root.visibilities.launcher)
                    logout.forceActiveFocus();
            }

            target: root.visibilities
        }
    }

    SessionButton {
        id: shutdown

        label: qsTr("Shut down")
        icon: Config.session.icons.shutdown
        command: Config.session.commands.shutdown

        KeyNavigation.up: logout
        KeyNavigation.down: suspend
    }

    // The distro logo, picked the same way as the bar's OS icon.
    Item {
        id: logoSlot

        width: Tokens.sizes.session.button
        height: Tokens.sizes.session.button

        readonly property real logoSize: Math.round(width * 0.7)

        Loader {
            anchors.centerIn: parent
            asynchronous: true
            opacity: GlobalConfig.general.caelestiaMode ? 0 : 1
            sourceComponent: {
                if (SysInfo.isDefaultLogo)
                    return caelestiaLogo;
                if (GlobalConfig.general.logo && GlobalConfig.general.logo !== "caelestia" && !SysInfo.recolourCustomLogo)
                    return customLogo;
                return distroLogo;
            }

            Behavior on opacity { Anim { type: Anim.Standard } }
        }

        Component {
            id: caelestiaLogo

            Logo {
                implicitWidth: logoSlot.logoSize
                implicitHeight: logoSlot.logoSize
            }
        }

        Component {
            id: distroLogo

            ColouredIcon {
                source: SysInfo.osLogo
                implicitSize: logoSlot.logoSize
                colour: Colours.palette.m3tertiary
            }
        }

        Component {
            id: customLogo

            IconImage {
                source: SysInfo.osLogo
                implicitWidth: logoSlot.logoSize
                implicitHeight: logoSlot.logoSize
            }
        }

        AnimatedImage {
            anchors.fill: parent
            sourceSize.width: width * ((QsWindow.window as QsWindow)?.devicePixelRatio ?? 1)
            playing: visible
            asynchronous: true
            speed: Config.general.sessionGifSpeed
            source: Paths.absolutePath("root:/assets/dino.gif")
            fillMode: AnimatedImage.PreserveAspectFit
            opacity: GlobalConfig.general.caelestiaMode ? 1 : 0
            visible: opacity > 0

            Behavior on opacity { Anim { type: Anim.Standard } }

            layer.enabled: true

            layer.effect: Colouriser {
                colorizationColor: Colours.palette.m3onSurface
                sourceColor: "white"
            }
        }
    }

    SessionButton {
        id: suspend

        label: qsTr("Sleep")
        icon: Config.session.icons.suspend
        command: Config.session.commands.suspend

        KeyNavigation.up: shutdown
        KeyNavigation.down: hibernate
    }

    SessionButton {
        id: hibernate

        label: qsTr("Hibernate")
        icon: Config.session.icons.hibernate
        command: Config.session.commands.hibernate

        KeyNavigation.up: suspend
        KeyNavigation.down: reboot
    }

    SessionButton {
        id: reboot

        label: qsTr("Restart")
        icon: Config.session.icons.reboot
        command: Config.session.commands.reboot

        KeyNavigation.up: hibernate
    }

    component SessionButton: ButtonBase {
        id: button

        required property list<string> command
        required property string label
        property string icon

        function exec(): void {
            if (!SessionManager.exec(command))
                Quickshell.execDetached(command);
        }

        implicitWidth: Tokens.sizes.session.button
        implicitHeight: content.implicitHeight + Tokens.padding.medium * 2

        inactiveColour: activeFocus ? Colours.palette.m3secondaryContainer : Colours.tPalette.m3surfaceContainer
        inactiveOnColour: activeFocus ? Colours.palette.m3onSecondaryContainer : Colours.palette.m3onSurface
        radius: pressed ? Tokens.rounding.medium : activeFocus ? Tokens.rounding.extraLarge : Tokens.rounding.largeIncreased
        onClicked: exec()

        Keys.onEnterPressed: exec()
        Keys.onReturnPressed: exec()
        Keys.onEscapePressed: root.visibilities.session = false
        Keys.onPressed: event => {
            if (!Config.session.vimKeybinds)
                return;

            if (event.modifiers & Qt.ControlModifier) {
                if ((event.key === Qt.Key_J || event.key === Qt.Key_N) && KeyNavigation.down) {
                    KeyNavigation.down.focus = true;
                    event.accepted = true;
                } else if ((event.key === Qt.Key_K || event.key === Qt.Key_P) && KeyNavigation.up) {
                    KeyNavigation.up.focus = true;
                    event.accepted = true;
                }
            } else if (event.key === Qt.Key_Tab && KeyNavigation.down) {
                KeyNavigation.down.focus = true;
                event.accepted = true;
            } else if (event.key === Qt.Key_Backtab || (event.key === Qt.Key_Tab && (event.modifiers & Qt.ShiftModifier))) {
                if (KeyNavigation.up) {
                    KeyNavigation.up.focus = true;
                    event.accepted = true;
                }
            }
        }

        Column {
            id: content

            anchors.centerIn: parent
            spacing: Tokens.spacing.extraSmall

            MaterialIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                text: button.icon
                color: button.onColour
                fontStyle: Tokens.font.icon.builders.large.scale(1.3).build()
            }

            // The button is a fixed square, so a longer label (as in Turkish) takes a
            // second line.
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                width: button.width - Tokens.padding.small * 2
                text: button.label
                color: button.onColour
                font: Tokens.font.label.small
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }
        }
    }
}
