// SPDX-License-Identifier: MIT
// Which program has the camera's video open, so Gimbot can say "OBS is using
// the camera" rather than "another app". Linux only (reads /proc); only this
// user's programs can be seen, which is all that's needed.
#pragma once

#include <QString>
#include <QStringList>

namespace camerauser {

// The short name (/proc/PID/comm) of another program that has any of these
// files open, or empty if none can be seen.
QString programUsing(const QStringList &paths);

// The name people know for a program that usually has a camera ("obs" ->
// "OBS Studio"); otherwise the program's own name.
QString friendlyName(const QString &program);

} // namespace camerauser
