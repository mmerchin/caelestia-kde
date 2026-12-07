#include "workspace_tracker.hpp"
#include <QTimer>
#include <KPluginFactory>
#include <QStandardPaths>
#include <QDir>
#include <QDBusConnection>
#include <QDBusConnectionInterface>
#include <QDBusError>
#include <QFileDevice>
#include <QFileInfo>
#include <effect/effectwindow.h>
#include <QDebug>
#include <core/output.h>
#include <options.h>
#include <window.h>
#include <workspace.h>
#include <cstring>
#include <unistd.h>
#include <QStandardPaths>
#include <QDir>

namespace caelestia {

namespace {

/// The executable the shell runs as. This is what the check below matches on: the
/// session bus itself offers every local process the same way in, so the name of the
/// caller is the only thing separating the shell from anything else on the bus.
constexpr char shellExecutable[] = "quickshell";
constexpr char shellExecutableAlt[] = "qs";

/// Whether @p path is a program only root could have put there: a regular file owned by
/// root that nobody but its owner may write. The name on its own proves nothing, because
/// any local process can build a binary called `quickshell` and run that.
bool isRootOwnedProgram(const QString& path)
{
    if (path.isEmpty()) {
        return false;
    }

    const QFileInfo program(path);
    if (!program.isFile() || !program.isExecutable() || program.ownerId() != 0) {
        return false;
    }

    // Group or other write access is what would let someone other than root replace the
    // binary after it was installed.
    if (program.permissions() & (QFileDevice::WriteGroup | QFileDevice::WriteOther)) {
        return false;
    }

    return true;
}

} // namespace

WorkspaceTrackerEffect::WorkspaceTrackerEffect()
    : m_socket(new QLocalSocket(this))
{
    connect(KWin::effects, &KWin::EffectsHandler::desktopChanging,
            this, &WorkspaceTrackerEffect::onDesktopChanging);
    connect(KWin::effects, &KWin::EffectsHandler::desktopChangingCancelled,
            this, &WorkspaceTrackerEffect::onDesktopChangingCancelled);
    connect(KWin::effects, &KWin::EffectsHandler::desktopChanged,
            this, &WorkspaceTrackerEffect::onDesktopChanged);
    // KWin keeps the shell's background and plasmashell's desktop in the same layer,
    // and a desktop that maps or is activated goes on top of it. plasmashell over the
    // shell hides the desktop widgets and takes the desktop's clicks.
    connect(KWin::effects, &KWin::EffectsHandler::stackingOrderChanged, this, [this]() {
        if (m_restackQueued) {
            return;
        }
        m_restackQueued = true;
        QTimer::singleShot(0, this, &WorkspaceTrackerEffect::keepShellDesktopOnTop);
    });
    // plasmashell may already be on top when the effect loads.
    m_restackQueued = true;
    QTimer::singleShot(0, this, &WorkspaceTrackerEffect::keepShellDesktopOnTop);

    connect(m_socket, &QLocalSocket::disconnected, this, [this]() {
        qDebug() << "WorkspaceTracker: Socket disconnected, retrying...";
        QTimer::singleShot(2000, this, &WorkspaceTrackerEffect::connectSocket);
    });

    connect(m_socket, &QLocalSocket::errorOccurred, this, [this](QLocalSocket::LocalSocketError err) {
        qDebug() << "WorkspaceTracker: Socket error:" << err << "- retrying in 2s";
        QTimer::singleShot(2000, this, &WorkspaceTrackerEffect::connectSocket);
    });

    connect(m_socket, &QLocalSocket::connected, this, [this]() {
        qDebug() << "WorkspaceTracker: Socket connected!";
        sendFullState();
    });

    connectSocket();

    // Registered on the service KWin already owns; any session client may call
    // it, and nothing extra has to be granted.
    if (!QDBusConnection::sessionBus().registerObject(
            QStringLiteral("/Caelestia/Workspaces"), this, QDBusConnection::ExportAllSlots)) {
        qWarning() << "WorkspaceTracker: could not register /Caelestia/Workspaces:"
                   << QDBusConnection::sessionBus().lastError().message();
    }
}

KWin::LogicalOutput* WorkspaceTrackerEffect::findOutput(const QString& name)
{
    const auto outputs = KWin::effects->screens();
    for (KWin::LogicalOutput* candidate : outputs) {
        if (candidate && candidate->name() == name) {
            return candidate;
        }
    }
    return nullptr;
}

bool WorkspaceTrackerEffect::callerIsShell()
{
    // A call made inside the compositor is KWin itself, which has no sender to check.
    if (!calledFromDBus()) {
        return true;
    }

    const QString service = message().service();
    if (service.isEmpty()) {
        qWarning() << "WorkspaceTracker: refusing a call that names no sender";
        return false;
    }

    const uint pid = connection().interface()->servicePid(service).value();
    if (pid == 0) {
        qWarning() << "WorkspaceTracker: refusing a call from a sender with no process id";
        return false;
    }

    const QFileInfo link(QStringLiteral("/proc/%1/exe").arg(pid));
    // canonicalFilePath() is readlink -f: it names the binary the caller is really running
    // rather than the name the caller chose for it, and it is empty when there is nothing
    // left to resolve.
    const QString executable = link.canonicalFilePath();
    const QString name = executable.section(u'/', -1);

    // /proc/<pid> belongs to the uid the process runs as, so this also refuses a setuid
    // helper that became another user in order to make the call.
    const QFileInfo owner(QStringLiteral("/proc/%1").arg(pid));
    const bool sameUser = owner.exists() && owner.ownerId() == static_cast<uint>(::getuid());

    // A normal install runs /usr/bin/quickshell, which root owns and nobody else can
    // write; that ownership is what the caller cannot fake. A copy the user built
    // themselves is therefore refused, so running the shell out of a build tree needs an
    // installed copy for desktop switching to work.
    const bool named = name == QLatin1String(shellExecutable) || name == QLatin1String(shellExecutableAlt);
    if (!sameUser || !named || !isRootOwnedProgram(executable)) {
        qWarning() << "WorkspaceTracker: refusing a call from"
                   << (executable.isEmpty() ? link.symLinkTarget() : executable) << "(pid" << pid << ")";
        return false;
    }

    return true;
}

void WorkspaceTrackerEffect::SendToOutput(const QString& uuid, const QString& output)
{
    if (!callerIsShell()) {
        qWarning() << "WorkspaceTracker: refusing SendToOutput from a caller that is not the shell";
        return;
    }

    KWin::LogicalOutput* target = findOutput(output);
    if (!target) {
        return;
    }

    const QUuid wanted(uuid);
    if (wanted.isNull()) {
        return;
    }

    const auto windows = KWin::effects->stackingOrder();
    for (KWin::EffectWindow* window : windows) {
        if (window && window->internalId() == wanted) {
            KWin::effects->windowToScreen(window, target);
            return;
        }
    }
}

void WorkspaceTrackerEffect::SetDesktop(const QString& output, int desktop)
{
    if (!callerIsShell()) {
        qWarning() << "WorkspaceTracker: refusing SetDesktop from a caller that is not the shell";
        return;
    }

    if (desktop < 1) {
        return;
    }

    KWin::LogicalOutput* target = findOutput(output);
    if (!target) {
        return;
    }

    const auto desktops = KWin::effects->desktops();
    for (KWin::VirtualDesktop* candidate : desktops) {
        if (candidate && static_cast<int>(candidate->x11DesktopNumber()) == desktop) {
            KWin::effects->setCurrentDesktop(candidate, target);
            return;
        }
    }
}

WorkspaceTrackerEffect::~WorkspaceTrackerEffect()
{
    if (m_socket->isOpen()) {
        m_socket->close();
    }
}

bool WorkspaceTrackerEffect::prefersWindowUnderMouse()
{
    return KWin::options->focusPolicyIsReasonable() && KWin::options->isNextFocusPrefersMouse();
}

KWin::EffectWindow* WorkspaceTrackerEffect::topWindow(bool underCursor)
{
    const QPointF cursor = KWin::effects->cursorPos();
    const auto windows = KWin::effects->stackingOrder();
    for (auto it = windows.crbegin(); it != windows.crend(); ++it) {
        KWin::EffectWindow* window = *it;
        if (!window || window->isDeleted() || window->isMinimized() || window->isHidden()
            || !window->isOnCurrentDesktop() || !window->isOnCurrentActivity()) {
            continue;
        }
        if (underCursor && !window->frameGeometry().contains(cursor)) {
            continue;
        }
        // Layer surfaces (the shell's drawers and background, plasmashell) report
        // themselves as normal windows, so they are told apart by their class.
        if (window->isDesktop() || window->isDock() || !window->window()
            || window->window()->inherits("KWin::LayerShellV1Window")) {
            continue;
        }
        if (window->acceptsFocus()) {
            return window;
        }
    }
    return nullptr;
}

bool WorkspaceTrackerEffect::isShellDesktop(const KWin::EffectWindow* window)
{
    if (!window || window->isDeleted() || !window->isDesktop() || !window->window()
        || !window->window()->inherits("KWin::LayerShellV1Window")) {
        return false;
    }
    const QString cls = window->window()->resourceClass();
    return cls == QLatin1String(shellExecutable) || cls == QLatin1String(shellExecutableAlt);
}

void WorkspaceTrackerEffect::keepShellDesktopOnTop()
{
    m_restackQueued = false;

    // Bottom to top: a shell desktop that has another desktop of the same output
    // above it is raised over it.
    const auto windows = KWin::effects->stackingOrder();
    QList<KWin::EffectWindow*> shell;
    QList<KWin::EffectWindow*> buried;
    for (KWin::EffectWindow* window : windows) {
        if (isShellDesktop(window)) {
            shell.append(window);
        } else if (window && !window->isDeleted() && window->isDesktop() && window->window()) {
            for (KWin::EffectWindow* below : std::as_const(shell)) {
                if (!buried.contains(below) && below->window()->output() == window->window()->output()) {
                    buried.append(below);
                }
            }
        }
    }
    for (KWin::EffectWindow* window : std::as_const(buried)) {
        KWin::workspace()->raiseWindow(window->window());
    }
}

bool WorkspaceTrackerEffect::shellHasKeyboard()
{
    const KWin::EffectWindow* active = KWin::effects->activeWindow();
    return active && active->window() && active->window()->inherits("KWin::LayerShellV1Window");
}

bool WorkspaceTrackerEffect::focusWindowUnderCursor()
{
    if (!prefersWindowUnderMouse()) {
        return false;
    }

    KWin::EffectWindow* window = topWindow(true);
    if (!window) {
        return false;
    }
    if (window != KWin::effects->activeWindow()) {
        KWin::effects->activateWindow(window);
    }
    return true;
}

bool WorkspaceTrackerEffect::FocusWindowUnderCursor()
{
    if (!callerIsShell()) {
        qWarning() << "WorkspaceTracker: refusing FocusWindowUnderCursor from a caller that is not the shell";
        return false;
    }

    return focusWindowUnderCursor();
}

void WorkspaceTrackerEffect::connectSocket()
{
    if (m_socket->state() == QLocalSocket::UnconnectedState) {
        QString socketPath = QStandardPaths::writableLocation(QStandardPaths::RuntimeLocation) + QStringLiteral("/caelestia-workspace-tracker");
        qDebug() << "WorkspaceTracker: Connecting to socket:" << socketPath;
        m_socket->connectToServer(socketPath);
    }
}

void WorkspaceTrackerEffect::sendPayload(int desktop, float x, float y, KWin::LogicalOutput* output)
{
    if (m_socket->state() != QLocalSocket::ConnectedState) {
        return;
    }

    DesktopReport payload;
    payload.desktop = desktop;
    payload.x = x;
    payload.y = y;

    const QByteArray name = output ? output->name().toUtf8() : QByteArray();
    const int copied = qMin(name.size(), static_cast<qsizetype>(sizeof(payload.output) - 1));
    std::memcpy(payload.output, name.constData(), copied);
    payload.output[copied] = '\0';

    m_socket->write(reinterpret_cast<const char*>(&payload), sizeof(payload));
}

void WorkspaceTrackerEffect::sendFullState()
{
    const auto outputs = KWin::effects->screens();
    for (KWin::LogicalOutput* output : outputs) {
        if (KWin::VirtualDesktop* desktop = KWin::effects->currentDesktop(output)) {
            sendPayload(static_cast<int>(desktop->x11DesktopNumber()), 0.0f, 0.0f, output);
        }
    }
}

void WorkspaceTrackerEffect::onDesktopChanging(
    KWin::VirtualDesktop* desktop, QPointF offset, KWin::EffectWindow* with, KWin::LogicalOutput* output)
{
    Q_UNUSED(with)
    m_lastChangingOutput = output;
    if (desktop && m_socket->state() == QLocalSocket::ConnectedState) {
        sendPayload(desktop->x11DesktopNumber(), static_cast<float>(offset.x()), static_cast<float>(offset.y()), output);
    }
}

void WorkspaceTrackerEffect::onDesktopChangingCancelled()
{
    sendPayload(0, 0.0f, 0.0f, m_lastChangingOutput);
    m_lastChangingOutput = nullptr;
}

void WorkspaceTrackerEffect::onDesktopChanged(
    KWin::VirtualDesktop* oldDesktop, KWin::VirtualDesktop* newDesktop, KWin::EffectWindow* with, KWin::LogicalOutput* output)
{
    Q_UNUSED(oldDesktop)
    m_lastChangingOutput = nullptr;
    // KWin has already picked a window by now; with mouse precedence its search ends
    // on the drawers and focus goes nowhere, so pick again. A window being dragged
    // to the new desktop keeps its focus, and so does a shell panel that has the
    // keyboard (the overview stays open across desktops): the shell picks the window
    // under the cursor itself when the panel closes.
    if (!with && output == KWin::effects->activeScreen() && !shellHasKeyboard()) {
        // The cursor can rest where no window is (a gap, the screen edge): the
        // topmost window then gets the focus instead of nothing.
        if (!focusWindowUnderCursor() && !KWin::effects->activeWindow()) {
            if (KWin::EffectWindow* window = topWindow(false)) {
                KWin::effects->activateWindow(window);
            }
        }
    }
    if (newDesktop && m_socket->state() == QLocalSocket::ConnectedState) {
        sendPayload(newDesktop->x11DesktopNumber(), 0.0f, 0.0f, output);
    }
}

}

KWIN_EFFECT_FACTORY(caelestia::WorkspaceTrackerEffect, "kwin_workspace_tracker.json")

#include "workspace_tracker.moc"
