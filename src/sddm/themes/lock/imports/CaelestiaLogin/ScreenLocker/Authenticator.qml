import QtQuick

/// The part of kscreenlocker's Authenticator the lock screen reads outside its greeter:
/// the kinds of authenticator. The login screen has only the password one.
QtObject {
    enum AuthenticatorType {
        None = 0,
        Password = 1,
        Fingerprint = 2,
        Smartcard = 4
    }
}
