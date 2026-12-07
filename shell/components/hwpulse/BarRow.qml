import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import qs.components
import qs.services

// Label, fill bar, value.
RowLayout {
    id: root

    property string label
    property real value: 0
    property real maxValue: 100
    property string valueText
    property color color: Colours.palette.m3primary
    property color valueColor: Colours.palette.m3onSurface

    Layout.fillWidth: true
    spacing: Tokens.spacing.small

    StyledText {
        Layout.preferredWidth: 124
        text: root.label
        color: Colours.palette.m3onSurfaceVariant
        elide: Text.ElideRight
        font: Tokens.font.body.small
    }

    StyledRect {
        Layout.fillWidth: true
        implicitHeight: 6
        radius: Tokens.rounding.full
        color: Colours.layer(Colours.palette.m3surfaceContainerHighest, 2)

        StyledRect {
            height: parent.height
            radius: Tokens.rounding.full
            color: root.color
            width: parent.width * (isNaN(root.value) ? 0 : Math.max(0, Math.min(1, root.value / root.maxValue)))

            Behavior on width {
                Anim {}
            }
        }
    }

    StyledText {
        Layout.preferredWidth: 72
        horizontalAlignment: Text.AlignRight
        text: root.valueText
        color: root.valueColor
        font: Tokens.font.body.builders.small.tabularFigures().build()
    }
}
