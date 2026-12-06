pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower
import Caelestia.Config
import qs.components
import qs.services

ColumnLayout {
    id: root

    readonly property var excluded: Config.bar.status.peripheralBatteryExcluded

    property real scaleOffset: 1.0
    property real fontScale: 1.0
    property bool _isSidebarOpen: false

    spacing: Tokens.spacing.small * scaleOffset

    Repeater {
        model: ScriptModel {
            values: UPower.devices.values.filter(d => !d.isLaptopBattery && d.type !== UPowerDeviceType.LinePower && d.isPresent && !root.excluded.some(e => e === d.model || e === d.nativePath))
        }

        RowLayout {
            id: peripheralRow

            required property UPowerDevice modelData

            Layout.fillWidth: true
            spacing: Tokens.spacing.small * root.scaleOffset

            MaterialIcon {
                text: {
                    const t = peripheralRow.modelData.type;
                    if (t === UPowerDeviceType.Mouse || t === UPowerDeviceType.Touchpad)
                        return "mouse";
                    if (t === UPowerDeviceType.Keyboard)
                        return "keyboard";
                    if (t === UPowerDeviceType.Headset || t === UPowerDeviceType.Headphones)
                        return "headphones";
                    if (t === UPowerDeviceType.GamingInput)
                        return "sports_esports";
                    if (t === UPowerDeviceType.Pen)
                        return "stylus";
                    if (t === UPowerDeviceType.Speakers || t === UPowerDeviceType.OtherAudio)
                        return "speaker";
                    if (t === UPowerDeviceType.Phone)
                        return "smartphone";
                    return "battery_full";
                }
                color: Colours.palette.m3onSurface
                fontStyle.pointSize: Tokens.font.icon.medium.pointSize * root.fontScale
            }

            StyledText {
                id: levelText

                readonly property string device: (peripheralRow.modelData.model || "Device") + ": "

                Layout.fillWidth: true
                // Sized for a full charge, or the popout would resize with it.
                Layout.minimumWidth: Math.ceil(levelWidest.advanceWidth)
                wrapMode: Text.Wrap
                text: levelText.device + Math.round(peripheralRow.modelData.percentage * 100) + "%"
                font.pointSize: Tokens.font.body.medium.pointSize * root.fontScale
                font.features: ({"tnum": 1})

                TextMetrics {
                    id: levelWidest

                    font: levelText.font
                    text: levelText.device + "100%"
                }
            }
        }
    }
}
