
import QtQuick
import ".."
import QtQuick.Layouts
import M3Shapes
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.private.sessions

FocusScope {
    id: root

    property real centerScale: 1.0
    property real centerWidth: 600 * centerScale
    property real pillWidth: 0
    property bool pamTimeout: false
    property bool isAuthenticating: pamTimeout
    property bool graceLocked: pamTimeout
    property bool hasFingerprint: false
    property bool fprintDisabledDueToTries: false
    property bool lockoutActive: false
    property string lockoutText: ""

    property color clSurfaceContainer: "#131b1a"
    property color clSurfaceContainerHigh: "#192120"
    property color clSurfaceFg: "#dce8e6"
    property color clSurfaceVariantFg: "#a2adac"
    property color clPrimary: "#9bd0cc"
    property color clPrimaryFg: "#0d4845"
    property color clSecondary: "#b0ccc9"
    property color clError: "#fa746f"

    property alias text: passwordBox.text
    property real shakeX: 0

    // Shows the typed password as text instead of the shape-per-character drawing the
    // pill normally shows. Cleared whenever the field empties, so an attempt never
    // starts with the previous attempt's password on screen.
    property bool showPassword: false
    readonly property bool canReveal: !root.pamTimeout

    signal loginRequested(string password)

    // Face recognition (Howdy) runs when PAM gets an empty answer. It is only ever
    // started on purpose: the face button, or Enter on an empty field.
    property bool faceScanning: false
    property bool faceFailed: false

    function requestFace() {
        if (root.pamTimeout || root.faceScanning || passwordBox.text.length > 0)
            return;
        root.faceFailed = false;
        root.faceScanning = true;
        faceScanTimeout.restart();
        root.loginRequested("");
    }

    function submit() {
        if (root.pamTimeout)
            return;
        if (passwordBox.text.length === 0)
            root.requestFace();
        else
            root.loginRequested(passwordBox.text);
    }

    // A scan that never reports back must not leave the pill animating.
    Timer {
        id: faceScanTimeout
        interval: 15000
        onTriggered: root.faceScanning = false
    }

    Timer {
        id: faceFailedTimer
        interval: 2500
        onTriggered: root.faceFailed = false
    }

    function focusInput() {
        if (passwordBox.enabled)
            passwordBox.forceActiveFocus();
    }

    property bool isError: false

    Timer {
        id: errorResetTimer
        interval: 2000
        repeat: false
        onTriggered: root.isError = false
    }

    function shake() {
        if (root.faceScanning) {
            root.faceScanning = false;
            root.faceFailed = true;
            faceFailedTimer.restart();
        }
        root.isError = true;
        errorResetTimer.restart();
        rejectAnim.restart();
    }

    function clearPassword() {
        root.isError = false;
        errorResetTimer.stop();
        root.showPassword = false;
        root.focusInput();
        passwordBox.text = "";
        passwordBox.text = Qt.binding(() => PasswordSync.password);
    }

    onActiveFocusChanged: if (activeFocus) root.focusInput()
    onVisibleChanged: if (visible) root.focusInput()

    Component.onCompleted: root.focusInput()

    readonly property var shapeQueue: {
        var shapes = [
            MaterialShape.Slanted, MaterialShape.Arch, MaterialShape.Fan, MaterialShape.Arrow,
            MaterialShape.SemiCircle, MaterialShape.Triangle, MaterialShape.Diamond, MaterialShape.ClamShell,
            MaterialShape.Pentagon, MaterialShape.Gem, MaterialShape.Sunny, MaterialShape.VerySunny,
            MaterialShape.Cookie4Sided, MaterialShape.Ghostish, MaterialShape.SoftBurst
        ];
        for (var i = shapes.length - 1; i > 0; i--) {
            var j = Math.floor(Math.random() * (i + 1));
            var tmp = shapes[i];
            shapes[i] = shapes[j];
            shapes[j] = tmp;
        }
        return shapes;
    }

    TextMetrics {
        id: placeholderMetrics
        text: root.pamTimeout ? qsTr("Please wait...")
            : root.faceScanning ? qsTr("Scanning your face...")
            : root.faceFailed ? qsTr("Face not recognised")
            : (root.lockoutActive && root.lockoutText.length > 0 ? root.lockoutText : qsTr("Enter your password"))
        font { pixelSize: Math.max(11, Math.round(13 * root.centerScale)); family: LockScreenConfig.fontHeading; weight: Font.Normal }
    }

    readonly property real nonInputWidth: {
        var leftM = Math.max(6, Math.round(10 * root.centerScale));
        var rightM = Math.max(4, Math.round(6 * root.centerScale));
        var sp = Math.max(3, Math.round(6 * root.centerScale));
        var iconW = Math.max(16, Math.round(22 * root.centerScale));
        var btnW = Math.max(20, Math.round(28 * root.centerScale));
        return leftM + iconW + (sp * 2) + btnW + rightM;
    }

    readonly property real collapsedWidth: nonInputWidth + placeholderMetrics.width
    readonly property real targetExpandedWidth: root.pillWidth > 0 ? root.pillWidth : root.centerWidth
    readonly property real expandedWidth: Math.max(collapsedWidth, targetExpandedWidth)

    implicitWidth: passwordBox.text.length > 0 ? expandedWidth : collapsedWidth
    implicitHeight: Math.max(28, Math.round(42 * root.centerScale))
    transform: Translate { x: root.shakeX }

    Behavior on implicitWidth {
        NumberAnimation { duration: 300; easing.type: Easing.OutCubic }
    }

    SequentialAnimation {
        id: rejectAnim
        NumberAnimation { target: root; property: "shakeX"; to: -20; duration: 80; easing.type: Easing.InQuad }
        NumberAnimation { target: root; property: "shakeX"; to: 16; duration: 80; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "shakeX"; to: -10; duration: 80; easing.type: Easing.InOutQuad }
        NumberAnimation { target: root; property: "shakeX"; to: 0; duration: 120; easing.type: Easing.OutQuad }
    }

    Rectangle {
        id: pillBg
        anchors.fill: parent
        radius: height / 2
        color: root.clSurfaceContainer
        border.color: (root.lockoutActive || root.graceLocked || root.isError || rejectAnim.running) ? root.clError : "transparent"
        border.width: (root.lockoutActive || root.graceLocked || root.isError || rejectAnim.running) ? Math.max(1, Math.round(1.5 * root.centerScale)) : 0
        Behavior on border.color { ColorAnimation { duration: 250 } }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.IBeamCursor
            onClicked: root.focusInput()
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Math.max(6, Math.round(10 * root.centerScale))
            anchors.rightMargin: Math.max(4, Math.round(6 * root.centerScale))
            spacing: Math.max(3, Math.round(6 * root.centerScale))

            Item {
                id: iconWrapper
                Layout.preferredWidth: Math.max(16, Math.round(22 * root.centerScale))
                Layout.preferredHeight: Layout.preferredWidth
                Layout.alignment: Qt.AlignVCenter

                Text {
                    anchors.centerIn: parent
                    text: root.showPassword ? "visibility" : (root.fprintDisabledDueToTries ? "fingerprint_off" : (root.hasFingerprint ? "fingerprint" : "lock"))
                    font.family: LockScreenConfig.fontIcon
                    font.pixelSize: Math.max(12, Math.round(16 * root.centerScale))
                    color: (root.graceLocked || root.lockoutActive || root.isError || rejectAnim.running) ? root.clError : (root.fprintDisabledDueToTries ? root.clError : root.clSurfaceVariantFg)
                    visible: !root.isAuthenticating || root.faceScanning
                    Behavior on color { ColorAnimation { duration: 250 } }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: root.canReveal ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: if (root.canReveal) root.showPassword = !root.showPassword
                }

                Item {
                    id: spinner
                    anchors.centerIn: parent
                    width: 18 * root.centerScale; height: width
                    visible: root.isAuthenticating && !root.faceScanning
                    Rectangle {
                        width: parent.width * 0.3; height: width; radius: width / 2
                        color: root.clPrimary
                        x: parent.width / 2 - width / 2; y: 0
                    }
                    RotationAnimation on rotation {
                        from: 0; to: 360; duration: 1200
                        loops: Animation.Infinite; running: spinner.visible
                    }
                }
            }

            Item {
                id: inputContainer
                Layout.fillWidth: true
                Layout.fillHeight: true
                clip: true

                Text {
                    id: placeholder
                    anchors.centerIn: parent
                    text: placeholderMetrics.text
                    font: placeholderMetrics.font
                    color: root.faceFailed || (root.lockoutActive && !root.isAuthenticating && !root.graceLocked) ? root.clError : (root.isAuthenticating || root.faceScanning ? root.clSecondary : root.clSurfaceVariantFg)
                    opacity: passwordBox.text.length > 0 ? 0 : (root.faceScanning ? scanTextPulse.value : 1)

                    // The scanning text breathes with the face button.
                    QtObject {
                        id: scanTextPulse
                        property real value: 1
                    }
                    SequentialAnimation {
                        running: root.faceScanning
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) scanTextPulse.value = 1
                        NumberAnimation { target: scanTextPulse; property: "value"; to: 0.45; duration: 700; easing.type: Easing.InOutSine }
                        NumberAnimation { target: scanTextPulse; property: "value"; to: 1; duration: 700; easing.type: Easing.InOutSine }
                    }
                    Behavior on color { ColorAnimation { duration: 250 } }
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }

                ListModel {
                    id: charModel
                }

                ListView {
                    id: charList
                    anchors.centerIn: parent
                    orientation: Qt.Horizontal
                    spacing: 4 * root.centerScale
                    height: 14 * root.centerScale
                    width: Math.min(parent.width, (count * height) + Math.max(0, count - 1) * spacing)
                    model: charModel
                    interactive: false
                    visible: !root.showPassword

                    delegate: Item {
                        id: ch
                        required property int index
                        required property int shapeVal
                        property real nonAnimWidthScale: 1.0
                        width: charList.height * nonAnimWidthScale
                        height: charList.height

                        ListView.onRemove: {
                            initAnim.stop();
                            removeAnim.start();
                        }

                        MaterialShape {
                            id: charShape
                            anchors.centerIn: parent
                            implicitSize: charList.height * 1.4
                            shape: shapeVal
                            color: root.clSurfaceFg

                            SequentialAnimation {
                                id: initAnim
                                running: true
                                ParallelAnimation {
                                    NumberAnimation { target: charShape; property: "opacity"; from: 0; to: 1; duration: 150; easing.type: Easing.OutQuad }
                                    NumberAnimation { target: charShape; property: "scale"; from: 0; to: 1; duration: 180; easing.type: Easing.OutBack }
                                    NumberAnimation { target: ch; property: "nonAnimWidthScale"; from: 1.0; to: 1.3; duration: 150 }
                                }
                                PauseAnimation { duration: 180 }
                                PropertyAction { target: charShape; property: "shape"; value: MaterialShape.Circle }
                                ParallelAnimation {
                                    NumberAnimation { target: charShape; property: "scale"; to: 2 / 3; duration: 180; easing.type: Easing.InOutQuad }
                                    NumberAnimation { target: ch; property: "nonAnimWidthScale"; to: 1.0; duration: 150 }
                                }
                            }

                            SequentialAnimation {
                                id: removeAnim
                                PropertyAction { target: ch; property: "ListView.delayRemove"; value: true }
                                ParallelAnimation {
                                    NumberAnimation { target: charShape; property: "opacity"; to: 0; duration: 120 }
                                    NumberAnimation { target: charShape; property: "scale"; to: 0.5; duration: 120 }
                                }
                                PropertyAction { target: ch; property: "ListView.delayRemove"; value: false }
                            }
                        }
                    }
                }

                Text {
                    anchors.fill: parent
                    anchors.leftMargin: 2
                    anchors.rightMargin: 2
                    elide: Text.ElideMiddle
                    font.family: LockScreenConfig.fontBody
                    font.pixelSize: Math.max(11, Math.round(14 * root.centerScale))
                    color: root.clSurfaceFg
                    horizontalAlignment: Text.AlignHCenter
                    maximumLineCount: 1
                    text: root.showPassword ? passwordBox.text : ""
                    verticalAlignment: Text.AlignVCenter
                    visible: root.showPassword && passwordBox.text.length > 0
                }

                TextInput {
                    id: passwordBox
                    anchors.fill: parent
                    color: "transparent"
                    cursorVisible: false
                    cursorDelegate: Item {}
                    echoMode: TextInput.NoEcho
                    focus: true
                    enabled: !root.pamTimeout
                    text: PasswordSync.password

                    onTextChanged: {
                        // Never leave a revealed password on screen once the field empties
                        if (text.length === 0) root.showPassword = false;
                        var targetLen = text.length;
                        while (charModel.count < targetLen) {
                            var idx = charModel.count;
                            charModel.append({ shapeVal: root.shapeQueue[idx % root.shapeQueue.length] });
                        }
                        while (charModel.count > targetLen) {
                            charModel.remove(charModel.count - 1);
                        }
                    }

                    onTextEdited: {
                        root.faceFailed = false;
                        if (root.isError) {
                            root.isError = false;
                            errorResetTimer.stop();
                        }
                    }

                    onAccepted: root.submit()
                }
                Binding { target: PasswordSync; property: "password"; value: passwordBox.text }
            }

            Item {
                id: enterButton
                readonly property bool hasText: passwordBox.text.length > 0
                implicitWidth: Math.max(20, Math.round(28 * root.centerScale))
                implicitHeight: implicitWidth
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                Layout.alignment: Qt.AlignVCenter

                MaterialShape {
                    id: enterShape
                    anchors.fill: parent
                    color: enterButton.hasText ? ((root.pamTimeout || root.lockoutActive) ? root.clError : root.clPrimary)
                        : root.faceScanning ? root.clPrimary
                        : root.faceFailed ? root.clError
                        : (enterMouse.containsMouse ? Qt.tint(root.clSurfaceContainerHigh, Qt.rgba(root.clPrimary.r, root.clPrimary.g, root.clPrimary.b, 0.25)) : root.clSurfaceContainerHigh)
                    shape: enterButton.hasText ? MaterialShape.Arrow : (root.faceScanning ? MaterialShape.Cookie9Sided : MaterialShape.Circle)
                    rotation: 90
                    scale: enterButton.hasText ? (enterMouse.pressed ? 0.6 : (enterMouse.containsMouse ? 0.8 : 0.7))
                        : (enterMouse.pressed ? 0.85 : (root.faceScanning ? 1.15 : 1.0))

                    Behavior on color { ColorAnimation { duration: 250 } }
                    Behavior on scale { NumberAnimation { duration: 200; easing.type: Easing.OutBack } }

                    // While scanning the shape turns slowly, like a lens hunting for focus.
                    RotationAnimation on rotation {
                        running: root.faceScanning && !enterButton.hasText
                        from: 90; to: 450; duration: 2400
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) enterShape.rotation = 90
                    }

                    MouseArea {
                        id: enterMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: root.pamTimeout || root.faceScanning ? Qt.ArrowCursor : Qt.PointingHandCursor
                        onClicked: {
                            root.focusInput();
                            root.submit();
                        }
                    }
                }

                // A ring that ripples outwards from the button while the camera looks.
                Rectangle {
                    id: scanRing
                    anchors.centerIn: parent
                    width: parent.width
                    height: width
                    radius: width / 2
                    color: "transparent"
                    border.color: root.clPrimary
                    border.width: Math.max(1, Math.round(1.5 * root.centerScale))
                    opacity: 0
                    visible: root.faceScanning && !enterButton.hasText

                    SequentialAnimation {
                        running: scanRing.visible
                        loops: Animation.Infinite
                        onRunningChanged: if (!running) { scanRing.opacity = 0; scanRing.scale = 1; }
                        ParallelAnimation {
                            NumberAnimation { target: scanRing; property: "scale"; from: 1.0; to: 1.9; duration: 1200; easing.type: Easing.OutCubic }
                            NumberAnimation { target: scanRing; property: "opacity"; from: 0.7; to: 0; duration: 1200; easing.type: Easing.OutCubic }
                        }
                    }
                }

                Text {
                    id: enterIcon
                    anchors.centerIn: parent
                    text: root.faceFailed ? "no_accounts" : "face"
                    font.family: LockScreenConfig.fontIcon
                    font.pixelSize: Math.max(12, Math.round(17 * root.centerScale))
                    color: root.faceScanning || root.faceFailed ? root.clPrimaryFg : (enterMouse.containsMouse ? root.clPrimary : root.clSurfaceVariantFg)
                    opacity: enterButton.hasText ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                    Behavior on color { ColorAnimation { duration: 200 } }

                    // The scan line sweeping over the face.
                    Rectangle {
                        id: scanLine
                        width: parent.width * 1.1
                        height: Math.max(1, Math.round(2 * root.centerScale))
                        radius: height / 2
                        anchors.horizontalCenter: parent.horizontalCenter
                        color: root.clPrimaryFg
                        opacity: 0.85
                        visible: root.faceScanning && !enterButton.hasText

                        SequentialAnimation on y {
                            running: scanLine.visible
                            loops: Animation.Infinite
                            NumberAnimation { from: enterIcon.height * 0.1; to: enterIcon.height * 0.9; duration: 650; easing.type: Easing.InOutSine }
                            NumberAnimation { from: enterIcon.height * 0.9; to: enterIcon.height * 0.1; duration: 650; easing.type: Easing.InOutSine }
                        }
                    }
                }
            }
        }
    }
}
