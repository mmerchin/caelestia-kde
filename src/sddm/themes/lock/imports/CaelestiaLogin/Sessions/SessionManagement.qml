import QtQuick

/// Stands in for Plasma's SessionManagement on the login screen, where there is no
/// session to leave or switch from: the lock screen's buttons run SDDM's power actions.
QtObject {
    readonly property bool canSuspend: sddm.canSuspend
    readonly property bool canHibernate: sddm.canHibernate
    readonly property bool canSwitchUser: false
    readonly property bool canLogout: false
    readonly property bool canReboot: sddm.canReboot
    readonly property bool canShutdown: sddm.canPowerOff

    signal aboutToSuspend()

    function suspend() {
        aboutToSuspend();
        sddm.suspend();
    }

    function hibernate() {
        aboutToSuspend();
        sddm.hibernate();
    }

    function switchUser() {
    }

    function requestLogout(mode) {
    }

    function requestReboot(mode) {
        sddm.reboot();
    }

    function requestShutdown(mode) {
        sddm.powerOff();
    }
}
