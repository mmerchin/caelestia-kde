import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

// A titled card; its children go into the body column.
StyledRect {
    id: root

    property string title
    property string subtitle
    property color accent: Colours.palette.m3primary
    property string badge
    property color badgeColor: root.accent
    default property alias content: body.data

    radius: Tokens.rounding.large
    color: Colours.tPalette.m3surfaceContainer
    implicitHeight: layout.implicitHeight + Tokens.padding.large * 2

    ColumnLayout {
        id: layout

        anchors.fill: parent
        anchors.margins: Tokens.padding.large
        spacing: Tokens.spacing.small

        RowLayout {
            Layout.fillWidth: true
            spacing: Tokens.spacing.small

            StyledRect {
                implicitWidth: 3
                implicitHeight: titleText.implicitHeight * 0.9
                radius: Tokens.rounding.full
                color: root.accent
            }

            StyledText {
                id: titleText

                text: root.title
                color: root.accent
                font: Tokens.font.title.small
            }

            StyledText {
                Layout.fillWidth: true
                text: root.subtitle
                elide: Text.ElideRight
                color: Colours.palette.m3onSurfaceVariant
                font: Tokens.font.body.small
            }

            StyledRect {
                visible: root.badge.length > 0
                radius: Tokens.rounding.full
                color: Qt.alpha(root.badgeColor, 0.18)
                implicitHeight: badgeText.implicitHeight + 4
                implicitWidth: badgeText.implicitWidth + Tokens.padding.medium * 2

                StyledText {
                    id: badgeText

                    anchors.centerIn: parent
                    text: root.badge
                    color: root.badgeColor
                    font: Tokens.font.label.small
                }
            }
        }

        ColumnLayout {
            id: body

            Layout.fillWidth: true
            spacing: Tokens.spacing.small
        }
    }
}
