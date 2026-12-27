// SPDX-FileCopyrightText: 2026 VenerisAsgard
// SPDX-License-Identifier: GPL-3.0-only

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC
import org.kde.kirigami as Kirigami

Item {
    id: page

    implicitWidth: 560
    implicitHeight: 420

    property bool donationDialogOpen: false

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 28
        spacing: 16

        Item {
            Layout.fillHeight: true
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: 520
            implicitHeight: contentLayout.implicitHeight + 40
            radius: 18
            color: Kirigami.Theme.backgroundColor
            border.width: 1
            border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.18)

            ColumnLayout {
                id: contentLayout
                anchors.fill: parent
                anchors.margins: 22
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Kirigami.Icon {
                        source: "emblem-favorite"
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        color: Kirigami.Theme.highlightColor
                    }

                    Text {
                        Layout.fillWidth: true
                        text: "Поддержать разработку"
                        color: Kirigami.Theme.textColor
                        font.pixelSize: 19
                        font.weight: Font.DemiBold
                        wrapMode: Text.WordWrap
                    }
                }

                Text {
                    Layout.fillWidth: true
                    text: "Если RU-EN Vocab Card оказался полезен, вы можете поддержать дальнейшую разработку. Любая сумма приветствуется."
                    color: Kirigami.Theme.textColor
                    opacity: 0.82
                    font.pixelSize: 13
                    wrapMode: Text.WordWrap
                }

                QQC.Button {
                    Layout.alignment: Qt.AlignHCenter
                    Layout.topMargin: 4
                    text: "Пожертвовать"
                    icon.name: "heart"
                    highlighted: true
                    Accessible.name: "Открыть способы криптовалютного пожертвования"
                    onClicked: page.donationDialogOpen = true
                }

                Text {
                    Layout.fillWidth: true
                    text: "Доступны Bitcoin, Ethereum, Solana и TON. Перед отправкой обязательно проверьте сеть и адрес."
                    color: Kirigami.Theme.disabledTextColor
                    font.pixelSize: 11
                    wrapMode: Text.WordWrap
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }

        Item {
            Layout.fillHeight: true
        }
    }

    DonationDialog {
        id: donationDialog
        anchors.fill: parent
        z: 100
        visible: page.donationDialogOpen
        onDismissed: page.donationDialogOpen = false
    }
}
