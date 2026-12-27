// SPDX-FileCopyrightText: 2026 VenerisAsgard
// SPDX-License-Identifier: GPL-3.0-only

import QtQuick
import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18n("Поддержать проект")
        icon: "emblem-favorite"
        source: "configSupport.qml"
    }
}
