#include "plasmyrconfig.hpp"

#include <KConfigGroup>
#include <KSharedConfig>
#include <QDebug>
#include <QHash>
#include <QtDBus/QDBusConnection>
#include <QtDBus/QDBusMessage>

namespace caelestia::services {

/// kwinrc group the Plasmyr KWin script keeps its settings in.
static const QString PLASMYR_GROUP = QStringLiteral("Script-plasmyr");

static const QString DEFAULT_IGNORE_CLASS =
    QStringLiteral("krunner,yakuake,spectacle,kded5,xwaylandvideobridge,plasmashell,ksplashqml,org.kde.plasmashell,"
                   "org.kde.polkit-kde-authentication-agent-1,quickshell,org.quickshell,org.pulseaudio.pavucontrol,"
                   "com.saivert.pwvucontrol,yad,yad-icon-browser,system-config-printer,nwg-look,org.gnome.Settings,"
                   "org.gnome.FileRoller,file-roller,blueman-manager,guifetch,wev,zenity,feh,imv,swappy");

PlasmyrConfig::PlasmyrConfig(QObject* parent)
    : QObject(parent) {
    refresh();
}

PlasmyrConfig::~PlasmyrConfig() = default;

void PlasmyrConfig::setKWinConfig(const QString& key, const QString& value) {
    QMap<QString, QString> values;
    values.insert(key, value);
    setKWinConfig(values);
}

void PlasmyrConfig::setKWinConfig(const QMap<QString, QString>& values) {
    // kwinrc is read and written in-process. Forking kreadconfig6/kwriteconfig6
    // blocks the QML thread for the lifetime of every child, and toggling one
    // layout checkbox used to write all twelve order keys one process at a time.
    auto config = KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals);
    KConfigGroup group = config->group(PLASMYR_GROUP);
    for (auto it = values.cbegin(); it != values.cend(); ++it) {
        group.writeEntry(it.key(), it.value());
    }
    config->sync();
    apply();
}

// Every layout Plasmyr knows, as the stem of its <stem>Enabled / <stem>Order keys, paired
// with whether Plasmyr enables it when the key is missing. Plasmyr keeps a layout's place in
// the cycle (<stem>Order) apart from whether it takes part in it (<stem>Enabled), so a toggle
// here writes only the Enabled key and the user's order survives it.
struct LayoutDefault {
    const char* stem;
    bool enabledByDefault;
};

static const std::initializer_list<LayoutDefault>& allLayoutDefaults() {
    static const std::initializer_list<LayoutDefault> table = {
        { "tileLayout", true },
        { "monocleLayout", true },
        { "threeColumnLayout", true },
        { "spiralLayout", true },
        { "quarterLayout", true },
        { "stackedLayout", true },
        { "columnsLayout", true },
        { "spreadLayout", true },
        { "floatingLayout", true },
        { "stairLayout", true },
        { "binaryTreeLayout", true },
        { "cascadeLayout", true },
        { "scrollingLayout", false },
    };
    return table;
}

struct PlasmyrSettings {
    int screenGapBetween = 10;
    int screenGapBottom = 4;
    int screenGapLeft = 4;
    int screenGapRight = 4;
    int screenGapTop = 4;
    QString ignoreClass = DEFAULT_IGNORE_CLASS;
    QHash<QString, bool> layoutsEnabled;
};

static PlasmyrSettings readSettings() {
    auto config = KSharedConfig::openConfig(QStringLiteral("kwinrc"), KConfig::NoGlobals);
    config->reparseConfiguration();
    KConfigGroup group = config->group(PLASMYR_GROUP);

    PlasmyrSettings settings;
    settings.screenGapBetween = group.readEntry(QStringLiteral("screenGapBetween"), settings.screenGapBetween);
    settings.screenGapBottom = group.readEntry(QStringLiteral("screenGapBottom"), settings.screenGapBottom);
    settings.screenGapLeft = group.readEntry(QStringLiteral("screenGapLeft"), settings.screenGapLeft);
    settings.screenGapRight = group.readEntry(QStringLiteral("screenGapRight"), settings.screenGapRight);
    settings.screenGapTop = group.readEntry(QStringLiteral("screenGapTop"), settings.screenGapTop);
    settings.ignoreClass = group.readEntry(QStringLiteral("ignoreClass"), settings.ignoreClass);

    for (const auto& entry : allLayoutDefaults()) {
        const QString stem = QString::fromLatin1(entry.stem);
        settings.layoutsEnabled.insert(stem, group.readEntry(stem + QStringLiteral("Enabled"), entry.enabledByDefault));
    }
    return settings;
}

void PlasmyrConfig::setLayoutEnabled(const QString& stem, bool enabled) {
    setKWinConfig(stem + QStringLiteral("Enabled"), enabled ? QStringLiteral("true") : QStringLiteral("false"));
}

void PlasmyrConfig::refresh() {
    const PlasmyrSettings settings = readSettings();

    m_screenGapBetween = settings.screenGapBetween;
    m_screenGapBottom = settings.screenGapBottom;
    m_screenGapLeft = settings.screenGapLeft;
    m_screenGapRight = settings.screenGapRight;
    m_screenGapTop = settings.screenGapTop;
    emit gapsChanged();

    m_ignoreClass = settings.ignoreClass;
    emit ignoreClassChanged();

    const QHash<QString, bool*> layoutFlags{
        { QStringLiteral("binaryTreeLayout"), &m_binaryTreeLayoutEnabled },
        { QStringLiteral("cascadeLayout"), &m_cascadeLayoutEnabled },
        { QStringLiteral("columnsLayout"), &m_columnsLayoutEnabled },
        { QStringLiteral("floatingLayout"), &m_floatingLayoutEnabled },
        { QStringLiteral("monocleLayout"), &m_monocleLayoutEnabled },
        { QStringLiteral("quarterLayout"), &m_quarterLayoutEnabled },
        { QStringLiteral("scrollingLayout"), &m_scrollingLayoutEnabled },
        { QStringLiteral("spiralLayout"), &m_spiralLayoutEnabled },
        { QStringLiteral("spreadLayout"), &m_spreadLayoutEnabled },
        { QStringLiteral("stackedLayout"), &m_stackedLayoutEnabled },
        { QStringLiteral("stairLayout"), &m_stairLayoutEnabled },
        { QStringLiteral("threeColumnLayout"), &m_threeColumnLayoutEnabled },
        { QStringLiteral("tileLayout"), &m_tileLayoutEnabled },
    };
    for (auto it = layoutFlags.cbegin(); it != layoutFlags.cend(); ++it) {
        *it.value() = settings.layoutsEnabled.value(it.key());
    }
    emit layoutsChanged();
}

void PlasmyrConfig::apply() {
    QDBusMessage msg = QDBusMessage::createMethodCall(QStringLiteral("org.kde.KWin"), QStringLiteral("/KWin"),
        QStringLiteral("org.kde.KWin"), QStringLiteral("reconfigure"));
    QDBusConnection::sessionBus().call(msg, QDBus::NoBlock);
}

void PlasmyrConfig::setScreenGapBetween(int gap) {
    if (m_screenGapBetween != gap) {
        m_screenGapBetween = gap;
        setKWinConfig(QStringLiteral("screenGapBetween"), QString::number(gap));
        emit gapsChanged();
    }
}

void PlasmyrConfig::setScreenGapBottom(int gap) {
    if (m_screenGapBottom != gap) {
        m_screenGapBottom = gap;
        setKWinConfig(QStringLiteral("screenGapBottom"), QString::number(gap));
        emit gapsChanged();
    }
}

void PlasmyrConfig::setScreenGapLeft(int gap) {
    if (m_screenGapLeft != gap) {
        m_screenGapLeft = gap;
        setKWinConfig(QStringLiteral("screenGapLeft"), QString::number(gap));
        emit gapsChanged();
    }
}

void PlasmyrConfig::setScreenGapRight(int gap) {
    if (m_screenGapRight != gap) {
        m_screenGapRight = gap;
        setKWinConfig(QStringLiteral("screenGapRight"), QString::number(gap));
        emit gapsChanged();
    }
}

void PlasmyrConfig::setScreenGapTop(int gap) {
    if (m_screenGapTop != gap) {
        m_screenGapTop = gap;
        setKWinConfig(QStringLiteral("screenGapTop"), QString::number(gap));
        emit gapsChanged();
    }
}

void PlasmyrConfig::setIgnoreClass(const QString& classes) {
    if (m_ignoreClass != classes) {
        m_ignoreClass = classes;
        setKWinConfig(QStringLiteral("ignoreClass"), classes);
        emit ignoreClassChanged();
    }
}

void PlasmyrConfig::setBinaryTreeLayoutEnabled(bool enabled) {
    if (m_binaryTreeLayoutEnabled != enabled) {
        m_binaryTreeLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("binaryTreeLayout"), enabled);
        emit layoutsChanged();
    }
}

void PlasmyrConfig::setCascadeLayoutEnabled(bool enabled) {
    if (m_cascadeLayoutEnabled != enabled) {
        m_cascadeLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("cascadeLayout"), enabled);
        emit layoutsChanged();
    }
}

void PlasmyrConfig::setColumnsLayoutEnabled(bool enabled) {
    if (m_columnsLayoutEnabled != enabled) {
        m_columnsLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("columnsLayout"), enabled);
        emit layoutsChanged();
    }
}

void PlasmyrConfig::setFloatingLayoutEnabled(bool enabled) {
    if (m_floatingLayoutEnabled != enabled) {
        m_floatingLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("floatingLayout"), enabled);
        emit layoutsChanged();
    }
}

void PlasmyrConfig::setMonocleLayoutEnabled(bool enabled) {
    if (m_monocleLayoutEnabled != enabled) {
        m_monocleLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("monocleLayout"), enabled);
        emit layoutsChanged();
    }
}

void PlasmyrConfig::setQuarterLayoutEnabled(bool enabled) {
    if (m_quarterLayoutEnabled != enabled) {
        m_quarterLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("quarterLayout"), enabled);
        emit layoutsChanged();
    }
}

void PlasmyrConfig::setScrollingLayoutEnabled(bool enabled) {
    if (m_scrollingLayoutEnabled != enabled) {
        m_scrollingLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("scrollingLayout"), enabled);
        emit layoutsChanged();
    }
}

void PlasmyrConfig::setSpiralLayoutEnabled(bool enabled) {
    if (m_spiralLayoutEnabled != enabled) {
        m_spiralLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("spiralLayout"), enabled);
        emit layoutsChanged();
    }
}

void PlasmyrConfig::setSpreadLayoutEnabled(bool enabled) {
    if (m_spreadLayoutEnabled != enabled) {
        m_spreadLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("spreadLayout"), enabled);
        emit layoutsChanged();
    }
}

void PlasmyrConfig::setStackedLayoutEnabled(bool enabled) {
    if (m_stackedLayoutEnabled != enabled) {
        m_stackedLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("stackedLayout"), enabled);
        emit layoutsChanged();
    }
}

void PlasmyrConfig::setStairLayoutEnabled(bool enabled) {
    if (m_stairLayoutEnabled != enabled) {
        m_stairLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("stairLayout"), enabled);
        emit layoutsChanged();
    }
}

void PlasmyrConfig::setThreeColumnLayoutEnabled(bool enabled) {
    if (m_threeColumnLayoutEnabled != enabled) {
        m_threeColumnLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("threeColumnLayout"), enabled);
        emit layoutsChanged();
    }
}

void PlasmyrConfig::setTileLayoutEnabled(bool enabled) {
    if (m_tileLayoutEnabled != enabled) {
        m_tileLayoutEnabled = enabled;
        setLayoutEnabled(QStringLiteral("tileLayout"), enabled);
        emit layoutsChanged();
    }
}

} // namespace caelestia::services
