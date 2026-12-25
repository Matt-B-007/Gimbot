// SPDX-License-Identifier: MIT
#include "camerauser.hpp"

#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>

namespace camerauser {

QString programUsing(const QStringList &paths)
{
#ifdef Q_OS_LINUX
    const QString self = QString::number(QCoreApplication::applicationPid());
    const auto pids = QDir(QStringLiteral("/proc")).entryList(QDir::Dirs | QDir::NoDotAndDotDot);
    for (const QString &pid : pids) {
        if (pid == self || pid.isEmpty() || !pid.at(0).isDigit()) continue;
        const QDir fds(QStringLiteral("/proc/%1/fd").arg(pid));
        // The open files are links; AllEntries is needed, or links to files are skipped.
        const auto entries = fds.entryInfoList(QDir::AllEntries | QDir::System | QDir::NoDotAndDotDot);
        for (const QFileInfo &fd : entries) {
            if (!paths.contains(fd.symLinkTarget())) continue;
            QFile comm(QStringLiteral("/proc/%1/comm").arg(pid));
            if (comm.open(QIODevice::ReadOnly)) return QString::fromUtf8(comm.readAll()).trimmed();
            return QStringLiteral("?");
        }
    }
#else
    Q_UNUSED(paths)
#endif
    return {};
}

QString friendlyName(const QString &program)
{
    static const QHash<QString, QString> known = {
        {"obs", "OBS Studio"},    {"chrome", "Chrome"},        {"chromium", "Chromium"},
        {"firefox", "Firefox"},   {"firefox-bin", "Firefox"},  {"zoom", "Zoom"},
        {"teams", "Teams"},       {"teams-for-linu", "Teams"}, {"discord", "Discord"},
        {"Discord", "Discord"},   {"slack", "Slack"},          {"skypeforlinux", "Skype"},
        {"brave", "Brave"},       {"vivaldi-bin", "Vivaldi"},  {"msedge", "Edge"},
        {"vlc", "VLC"},           {"cheese", "Cheese"},        {"snapshot", "Camera"},
        {"kamoso", "Kamoso"},     {"guvcview", "guvcview"},    {"gst-launch-1.0", "GStreamer"},
        {"pipewire", "PipeWire"}, {"wireplumber", "PipeWire"}};
    return known.value(program, program);
}

} // namespace camerauser
