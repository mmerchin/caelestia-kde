pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets
import Caelestia.Config
import qs.components
import qs.components.containers
import qs.components.controls
import qs.services
import qs.modules.nexus.common

/// Picks a window class out of the windows that are open, since a class is not something
/// anyone should have to look up; one that is not open can still be typed in.
PopupRow {
    id: root

    /// The popup is only as tall as its rows need. It grows upwards over the row as far as the
    /// window leaves room when it opens, and downwards for the rest.
    readonly property int spaceAbove: {
        root.popup.open;
        return Math.round(root.mapToItem(null, 0, 0).y) - Tokens.padding.large;
    }
    readonly property int maxBodyHeight: Tokens.sizes.nexus.minPopupHeight * 2
    readonly property int bodyHeight: body.item ? body.item.implicitHeight : Tokens.sizes.nexus.minPopupHeight
    readonly property string typed: root.filter.trim()
    /// One entry per class, so an application with several windows is listed once.
    readonly property var matches: {
        const needle = root.typed.toLowerCase();
        const seen = new Set(root.exclude);
        const found = [];
        for (const win of Kwin.windowList || []) {
            if (!win?.class || seen.has(win.class))
                continue;
            if (needle !== "" && !win.class.toLowerCase().includes(needle) && !(win.title ?? "").toLowerCase().includes(needle))
                continue;
            seen.add(win.class);
            found.push(win);
        }
        return found.sort((a, b) => a.class.localeCompare(b.class));
    }

    property list<string> exclude: []
    property string filter

    signal selected(windowClass: string)

    keepPopupAsChild: {
        let p = root.parent;
        while (p && p.objectName !== "PageContainer")
            p = p.parent;
        return p?.opacity < 1;
    }
    popup.topMovement: Math.min(root.bodyHeight, Math.max(root.spaceAbove, Tokens.padding.large))

    Loader {
        id: body

        anchors.centerIn: parent
        active: root.popup.animDriver > 0
        // The search field opens empty, so the filter has to as well.
        onLoaded: root.filter = ""

        sourceComponent: Item {
            implicitWidth: Tokens.sizes.nexus.popupWidth
            implicitHeight: Math.min(root.maxBodyHeight, column.implicitHeight)

            // The wheel stays in the popup: a list too short to scroll would hand it to the
            // page underneath, which then moves under the cursor.
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.NoButton
                onWheel: wheel => wheel.accepted = true
            }

            ColumnLayout {
                id: column

                anchors.fill: parent
                spacing: Tokens.spacing.extraSmall

                StyledTextField {
                    id: query

                    Layout.fillWidth: true
                    Layout.topMargin: Tokens.spacing.extraSmall
                    horizontalAlignment: TextInput.AlignLeft
                    placeholderText: qsTr("Search open windows or type a class")
                    onTextEdited: root.filter = query.text
                    onAccepted: {
                        if (root.typed === "")
                            return;
                        root.popup.open = false;
                        root.selected(root.matches.length === 1 ? root.matches[0].class : root.typed);
                    }
                }

                VerticalFadeListView {
                    id: list

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.preferredHeight: contentHeight
                    visible: count > 0
                    model: root.matches

                    delegate: StateLayer {
                        id: winRow

                        required property var modelData
                        required property int index

                        anchors.fill: undefined
                        anchors.left: list.contentItem.left
                        anchors.right: list.contentItem.right
                        implicitHeight: itemLayout.implicitHeight + itemLayout.anchors.margins * 2
                        radius: Tokens.rounding.small

                        onClicked: {
                            root.popup.open = false;
                            root.selected(winRow.modelData.class);
                        }

                        RowLayout {
                            id: itemLayout

                            anchors.fill: parent
                            anchors.margins: Tokens.padding.medium
                            spacing: Tokens.spacing.medium

                            IconImage {
                                asynchronous: true
                                implicitSize: Math.round(Tokens.font.icon.large.pointSize * 1.8)
                                source: WinIcons.sourceForClient(winRow.modelData)
                            }

                            ColumnLayout {
                                Layout.fillWidth: true
                                spacing: 0

                                StyledText {
                                    Layout.fillWidth: true
                                    text: winRow.modelData.class
                                    font: Tokens.font.body.small
                                    elide: Text.ElideRight
                                }

                                StyledText {
                                    Layout.fillWidth: true
                                    visible: text !== ""
                                    text: winRow.modelData.title ?? ""
                                    color: Colours.palette.m3onSurfaceVariant
                                    font: NexusStyle.secondaryFont
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }
                }

                StyledText {
                    Layout.fillWidth: true
                    Layout.topMargin: Tokens.spacing.small
                    Layout.bottomMargin: Tokens.spacing.small
                    visible: root.typed === "" && root.matches.length === 0
                    text: qsTr("Every open window is already on the list")
                    color: Colours.palette.m3onSurfaceVariant
                    font: NexusStyle.secondaryFont
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    wrapMode: Text.Wrap
                }

                TextButton {
                    Layout.fillWidth: true
                    visible: root.typed !== "" && !root.exclude.includes(root.typed) && !root.matches.some(win => win.class === root.typed)
                    text: qsTr("Add \"%1\"").arg(root.typed)
                    type: TextButton.Tonal
                    onClicked: {
                        root.popup.open = false;
                        root.selected(root.typed);
                    }
                }
            }
        }
    }
}
