import QtQuick
import Caelestia

import "lockscreen"

/// The login screen is the lock screen: LockScreen.qml from the shell's lock screen
/// package, copied beside this file at install time, runs unchanged. What kscreenlocker
/// gives it - the authenticator, the user and the wallpaper - is provided here on top of
/// SDDM. The lock screen finds these by name through the context chain, as it finds them
/// in kscreenlocker's root context.
Item {
    id: sddmRoot

    readonly property string userLogin: userModel.lastUser || firstUser
    property string firstUser: ""
    property string kscreenlocker_userName: userLogin
    property string kscreenlocker_userImage: ""
    readonly property int sessionIndex: sessionModel.lastIndex >= 0 ? sessionModel.lastIndex : 0

    // KDE's translation calls; the greeter has no KLocalizedContext. The strings the lock
    // screen asks for are few, and the login screen speaks the system language.
    readonly property var translations: ({
        "Caps Lock is on": "Büyük Harf açık",
        "Unlocking failed": "Giriş başarısız",
        "(or scan your fingerprint on the reader)": "(veya okuyucuda parmak izinizi taratın)",
        "Maximum fingerprint attempts reached. Please use password.": "Parmak izi deneme sınırına ulaşıldı. Lütfen şifre kullanın."
    })

    function i18ndc(domain, context, text) {
        return translations[text] || text;
    }

    function i18nd(domain, text) {
        return translations[text] || text;
    }

    function i18n(text) {
        return translations[text] || text;
    }

    width: 1920
    height: 1080

    // kscreenlocker's PAM conversation, mapped onto one SDDM login per answer. The lock
    // screen treats a non-empty promptForSecret as an open prompt and answers it with
    // respond(); SDDM then reports back with loginFailed or starts the session.
    QtObject {
        id: authenticator

        property bool busy: false
        property bool unlocked: false
        property bool pamTimeout: false
        property bool inPasswordDelay: false
        property int state: 0
        property string prompt: ""
        property string promptForSecret: ""
        property string infoMessage: ""
        property string errorMessage: ""
        property bool showPrompt: false
        property int authenticatorTypes: 0

        signal succeeded()
        signal failed(int kind, var auth)
        signal noninteractiveError(int kind, var auth)

        function startAuthenticating() {
            if (busy)
                return;
            state = 1;
            // Changed twice so that the handler sees a new prompt even when the text is
            // the same as last time.
            promptForSecret = "";
            promptForSecret = "Password:";
        }

        function stopAuthenticating() {
            state = 0;
            promptForSecret = "";
        }

        function respond(secret) {
            if (busy)
                return;
            busy = true;
            promptForSecret = "";
            sddm.login(sddmRoot.userLogin, secret, sddmRoot.sessionIndex);
        }

        // An empty answer is a request for face recognition: the PAM stack falls
        // through to Howdy when the password is empty.
        function respondEmpty() {
            respond("");
        }
    }

    Connections {
        target: sddm

        function onLoginFailed() {
            authenticator.busy = false;
            authenticator.state = 0;
            authenticator.failed(0, null);
        }

        function onLoginSucceeded() {
            authenticator.busy = false;
            authenticator.unlocked = true;
        }

        function onInformationMessage(message) {
            authenticator.infoMessage = "";
            authenticator.infoMessage = message;
        }
    }

    // The user list carries the real name and the avatar; the last user is the one shown.
    Repeater {
        model: userModel

        delegate: Item {
            required property int index
            required property string name
            required property string realName
            required property string icon

            Component.onCompleted: {
                if (index === 0 && !sddmRoot.firstUser)
                    sddmRoot.firstUser = name;
            }

            Binding {
                when: name === sddmRoot.userLogin
                target: sddmRoot
                property: "kscreenlocker_userName"
                value: realName || name
            }

            Binding {
                when: name === sddmRoot.userLogin && icon.length > 0
                target: sddmRoot
                property: "kscreenlocker_userImage"
                value: icon.startsWith("/") ? "file://" + icon : icon
            }
        }
    }

    Image {
        id: wallpaper

        anchors.fill: parent
        source: config.background ? (config.background.startsWith("/") ? "file://" + config.background : config.background) : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: false
        cache: false
    }

    // The lock screen is created once the shell's translation catalogue is in: a text
    // built before it would stay in English, as the engine retranslates only plain
    // qsTr bindings.
    Loader {
        anchors.fill: parent
        active: Translations.activeLanguage.length > 0
        sourceComponent: LockScreen {
            viewVisible: true
        }
    }
}
