// SPDX-License-Identifier: MIT
// Shared by the controller's source files (controller*.cpp), not part of
// its interface.
#pragma once

#include <QHash>
#include <QPair>
#include <QStringList>
#include <QVariant>

namespace ctl {
// The settings a profile saves and restores.
extern const QStringList kProfileKeys;
// Setting one key implies another (e.g. moving the focus slider means manual focus).
extern const QHash<QString, QPair<QString, QVariant>> kImplies;
} // namespace ctl
