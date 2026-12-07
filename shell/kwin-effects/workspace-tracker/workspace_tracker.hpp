#pragma once

#include <effect/effect.h>
#include <effect/effecthandler.h>
#include <QDBusContext>
#include <QLocalSocket>
#include <QUuid>
#include <QPointer>
#include <QObject>
#include <QPointF>
#include <kwin/virtualdesktops.h>

namespace caelestia {

struct DesktopReport {
    static constexpr quint32 kMagic = 0x43414557;

    quint32 magic = kMagic;
    qint32 desktop = 0;
    float x = 0.0f;
    float y = 0.0f;
    char output[64] = {};
};

class WorkspaceTrackerEffect : public KWin::Effect, protected QDBusContext
{
    Q_OBJECT
    Q_CLASSINFO("D-Bus Interface", "org.caelestia.Workspaces")
public:
    WorkspaceTrackerEffect();
    ~WorkspaceTrackerEffect() override;

public Q_SLOTS:
    void SetDesktop(const QString& output, int desktop);

    /**
     * Moves the window with EffectWindow::internalId() @p uuid to @p output.
     *
     * There is no unprivileged way to do this from outside: plasma-window-management
     * can move a window between desktops but not between screens, and the D-Bus
     * surface has nothing for it either. Inside the compositor it is one call.
     */
    void SendToOutput(const QString& uuid, const QString& output);

    /**
     * Gives focus to the window under the cursor when KWin is set to prefer it
     * ("focus follows mouse - mouse precedence"). Returns whether it did.
     *
     * The shell calls this when a panel lets the keyboard go: KWin activated the
     * panel when it took the keyboard but does nothing when it stops, so no window
     * would have focus.
     */
    bool FocusWindowUnderCursor();

private Q_SLOTS:
    void onDesktopChanging(KWin::VirtualDesktop* desktop, QPointF offset, KWin::EffectWindow* with, KWin::LogicalOutput* output);
    void onDesktopChangingCancelled();
    void onDesktopChanged(KWin::VirtualDesktop* oldDesktop, KWin::VirtualDesktop* newDesktop, KWin::EffectWindow* with, KWin::LogicalOutput* output);
    void connectSocket();
    void keepShellDesktopOnTop();

private:
    void sendPayload(int desktop, float x, float y, KWin::LogicalOutput* output);
    void sendFullState();
    /// Whether the D-Bus caller is the Caelestia shell. Moving a window to another
    /// output, or switching desktops under the user, is the kind of misdirection a
    /// hostile application wants; the session bus offers every local process the same
    /// way in. The caller has to be a process of this user running a root-owned program
    /// named `quickshell` or `qs`, because a name on its own is the caller's to choose.
    bool callerIsShell();
    static KWin::LogicalOutput* findOutput(const QString& name);
    /// Whether KWin hands focus to the window under the mouse when it picks one itself.
    static bool prefersWindowUnderMouse();
    /// The topmost application window on the current desktop that can take focus,
    /// only among those under the cursor when underCursor is set. Unlike KWin's own
    /// search this skips the shell's surfaces: the drawers cover the whole screen, so
    /// KWin always finds them first and then gives focus to nothing.
    static KWin::EffectWindow* topWindow(bool underCursor);
    /// Whether a shell surface has the keyboard, i.e. one of its panels is open.
    static bool shellHasKeyboard();
    bool focusWindowUnderCursor();
    /// Whether @p window is one of the shell's own desktop surfaces (the background
    /// window that holds the desktop widgets and icons).
    static bool isShellDesktop(const KWin::EffectWindow* window);

    bool m_restackQueued = false;

    QLocalSocket* m_socket;
    QPointer<KWin::LogicalOutput> m_lastChangingOutput;
};

}
