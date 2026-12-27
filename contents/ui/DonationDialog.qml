// SPDX-FileCopyrightText: 2026 VenerisAsgard
// SPDX-License-Identifier: GPL-3.0-only

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC

// Self-contained, offline donation panel. QR codes are packaged with the applet.
Item {
    id: dialog

    signal dismissed()

    property string copiedSymbol: ""
    property int selectedWalletIndex: 0
    readonly property bool compactLayout: width < 460
    readonly property int qrSize: compactLayout
                                   ? 140
                                   : Math.max(112, Math.min(132, Math.floor((width - 260) / 3)))
    readonly property var selectedWallet: wallets[selectedWalletIndex]

    // The supplied UQ address is a TON user-friendly wallet address for native TON/Gram.
    readonly property var wallets: [
        {
            symbol: "BTC",
            title: "Bitcoin",
            network: "Bitcoin mainnet",
            address: "bc1qw9frjnda35rxkw0ez8y0h6z2atmn8dhx56vtns",
            qrImage: "donation_btc.png",
            paymentUri: "bitcoin:bc1qw9frjnda35rxkw0ez8y0h6z2atmn8dhx56vtns"
        },
        {
            symbol: "SOL",
            title: "Solana",
            network: "Solana mainnet",
            address: "D2H6pQAoRpgVfwdXfWQK7bCz5hDaozxCFKSt1DnPP7ng",
            qrImage: "donation_sol.png",
            paymentUri: "solana:D2H6pQAoRpgVfwdXfWQK7bCz5hDaozxCFKSt1DnPP7ng"
        },
        {
            symbol: "TON",
            title: "TON / Gram",
            network: "TON mainnet · native Gram",
            address: "UQA9UgKrdEQIQ3SlcdpRCE4XYirUmzzdBA0OkOfqCGJF8J2Y",
            qrImage: "donation_ton.png",
            paymentUri: "ton://transfer/UQA9UgKrdEQIQ3SlcdpRCE4XYirUmzzdBA0OkOfqCGJF8J2Y"
        },
        {
            symbol: "ETH",
            title: "Ethereum",
            network: "Ethereum mainnet",
            address: "0xCb471D69a8929B14700bAc874b6ef7a6fD169370",
            qrImage: "donation_eth.png",
            paymentUri: "ethereum:0xCb471D69a8929B14700bAc874b6ef7a6fD169370"
        }
    ]

    function shortAddress(address) {
        if (address.length <= 18)
            return address
        return address.slice(0, 8) + "…" + address.slice(-7)
    }

    function copyAddress(wallet) {
        clipboardField.text = wallet.address
        clipboardField.selectAll()
        clipboardField.copy()
        clipboardField.deselect()
        copiedSymbol = wallet.symbol
        copiedFeedback.restart()
    }

    Rectangle {
        anchors.fill: parent
        radius: 24
        color: Qt.rgba(0.008, 0.012, 0.022, 0.62)
    }

    // Consume clicks on the modal background so they cannot activate the editor underneath.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: function(mouse) { mouse.accepted = true }
    }

    FrostedGlass {
        anchors.fill: parent
        radius: 24
        cardOpacity: 0.98
        tintOpacity: 0.91
        blurAmount: 0.98
        blurMax: 56
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: dialog.compactLayout ? 10 : 12
        spacing: dialog.compactLayout ? 5 : 7

        RowLayout {
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            spacing: 8

            Text {
                text: "♥"
                color: "#f08ca4"
                font.pixelSize: 18
                verticalAlignment: Text.AlignVCenter
            }

            Text {
                Layout.fillWidth: true
                text: "Поддержать проект"
                color: "#f4f2f5"
                font.pixelSize: 15
                font.weight: Font.Bold
                elide: Text.ElideRight
            }

            QQC.ToolButton {
                Layout.preferredWidth: 30
                Layout.preferredHeight: 30
                padding: 0
                text: "×"
                Accessible.name: "Закрыть окно пожертвований"
                onClicked: dialog.dismissed()

                contentItem: Text {
                    text: parent.text
                    color: "#e8e4ed"
                    font.pixelSize: 20
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                }

                background: Rectangle {
                    radius: 15
                    color: parent.down ? Qt.rgba(1, 1, 1, 0.19)
                          : parent.hovered ? Qt.rgba(1, 1, 1, 0.11)
                          : Qt.rgba(1, 1, 1, 0.045)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.12)
                }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.preferredHeight: dialog.compactLayout ? 19 : 26
            text: dialog.compactLayout
                  ? "Выберите валюту и отсканируйте QR-код."
                  : "Отсканируйте QR-код кошельком или скопируйте адрес."
            color: "#d2ced8"
            font.pixelSize: 10
            wrapMode: Text.WordWrap
            verticalAlignment: Text.AlignVCenter
        }

        // Compact popup: one large QR at a time, selected using four clear currency tabs.
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 7
            visible: dialog.compactLayout

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 30
                spacing: 5

                Repeater {
                    model: dialog.wallets

                    delegate: QQC.Button {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 29
                        padding: 2
                        text: modelData.symbol
                        checkable: true
                        checked: dialog.selectedWalletIndex === index
                        Accessible.name: "Выбрать " + modelData.title
                        onClicked: dialog.selectedWalletIndex = index

                        contentItem: Text {
                            text: parent.text
                            color: parent.checked ? "#fff3f6" : "#d0cbd5"
                            font.pixelSize: 10
                            font.weight: parent.checked ? Font.Bold : Font.Medium
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }

                        background: Rectangle {
                            radius: 8
                            color: parent.checked ? Qt.rgba(0.80, 0.31, 0.46, 0.30)
                                  : parent.down ? Qt.rgba(1, 1, 1, 0.14)
                                  : Qt.rgba(1, 1, 1, 0.055)
                            border.width: 1
                            border.color: parent.checked ? Qt.rgba(1, 0.62, 0.72, 0.65)
                                          : Qt.rgba(1, 1, 1, 0.13)
                        }
                    }
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.fillHeight: true
                radius: 15
                color: Qt.rgba(0.075, 0.084, 0.112, 0.78)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.16)

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 8
                    spacing: 3

                    Rectangle {
                        Layout.preferredWidth: dialog.qrSize
                        Layout.preferredHeight: dialog.qrSize
                        Layout.alignment: Qt.AlignHCenter
                        radius: 10
                        color: "#ffffff"
                        border.width: 1
                        border.color: Qt.rgba(0, 0, 0, 0.10)
                        Accessible.name: dialog.selectedWallet.symbol + " QR-код. Адрес: " + dialog.selectedWallet.address

                        Image {
                            anchors.fill: parent
                            anchors.margins: 4
                            source: Qt.resolvedUrl(dialog.selectedWallet.qrImage)
                            fillMode: Image.PreserveAspectFit
                            smooth: false
                            mipmap: false
                            cache: true
                            asynchronous: false
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        text: dialog.selectedWallet.title
                        color: "#f6f3f7"
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: dialog.selectedWallet.network
                        color: "#bbb7c4"
                        font.pixelSize: 9
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: dialog.shortAddress(dialog.selectedWallet.address)
                        color: "#d8d4df"
                        font.pixelSize: 9
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        Accessible.name: dialog.selectedWallet.symbol + " адрес " + dialog.selectedWallet.address
                    }

                    QQC.Button {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 170
                        Layout.preferredHeight: 27
                        padding: 3
                        text: dialog.copiedSymbol === dialog.selectedWallet.symbol ? "Скопировано ✓" : "Копировать адрес"
                        Accessible.name: "Скопировать адрес " + dialog.selectedWallet.symbol
                        onClicked: dialog.copyAddress(dialog.selectedWallet)

                        contentItem: Text {
                            text: parent.text
                            color: "#dff8e7"
                            font.pixelSize: 10
                            font.weight: Font.DemiBold
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                        }

                        background: Rectangle {
                            radius: 8
                            color: parent.down ? Qt.rgba(0.35, 0.80, 0.50, 0.30)
                                  : parent.hovered ? Qt.rgba(0.35, 0.80, 0.50, 0.22)
                                  : Qt.rgba(0.35, 0.80, 0.50, 0.13)
                            border.width: 1
                            border.color: Qt.rgba(0.55, 0.91, 0.66, 0.35)
                        }
                    }
                }
            }
        }

        // Wider settings page: show all four enlarged QR cards together.
        GridLayout {
            id: walletGrid
            Layout.fillWidth: true
            Layout.fillHeight: true
            columns: 2
            columnSpacing: 8
            rowSpacing: 8
            visible: !dialog.compactLayout

            Repeater {
                model: dialog.wallets

                delegate: Rectangle {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    Layout.minimumWidth: 0
                    Layout.minimumHeight: 170
                    radius: 13
                    color: Qt.rgba(0.075, 0.084, 0.112, 0.80)
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.15)

                    RowLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 9

                        Rectangle {
                            Layout.preferredWidth: dialog.qrSize
                            Layout.preferredHeight: dialog.qrSize
                            Layout.alignment: Qt.AlignVCenter
                            radius: 9
                            color: "#ffffff"
                            border.width: 1
                            border.color: Qt.rgba(0, 0, 0, 0.10)
                            Accessible.name: modelData.symbol + " QR-код. Адрес: " + modelData.address

                            Image {
                                anchors.fill: parent
                                anchors.margins: 4
                                source: Qt.resolvedUrl(modelData.qrImage)
                                fillMode: Image.PreserveAspectFit
                                smooth: false
                                mipmap: false
                                cache: true
                                asynchronous: false
                            }
                        }

                        ColumnLayout {
                            Layout.fillWidth: true
                            Layout.minimumWidth: 0
                            Layout.alignment: Qt.AlignVCenter
                            spacing: 4

                            Text {
                                Layout.fillWidth: true
                                text: modelData.title
                                color: "#f6f3f7"
                                font.pixelSize: 12
                                font.weight: Font.DemiBold
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: modelData.network
                                color: "#bbb7c4"
                                font.pixelSize: 9
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: dialog.shortAddress(modelData.address)
                                color: "#d8d4df"
                                font.pixelSize: 9
                                elide: Text.ElideRight
                                Accessible.name: modelData.symbol + " адрес " + modelData.address
                            }

                            QQC.Button {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 26
                                padding: 3
                                text: dialog.copiedSymbol === modelData.symbol ? "Скопировано ✓" : "Копировать"
                                Accessible.name: "Скопировать адрес " + modelData.symbol
                                onClicked: dialog.copyAddress(modelData)

                                contentItem: Text {
                                    text: parent.text
                                    color: "#dff8e7"
                                    font.pixelSize: 9
                                    font.weight: Font.DemiBold
                                    horizontalAlignment: Text.AlignHCenter
                                    verticalAlignment: Text.AlignVCenter
                                    elide: Text.ElideRight
                                }

                                background: Rectangle {
                                    radius: 7
                                    color: parent.down ? Qt.rgba(0.35, 0.80, 0.50, 0.30)
                                          : parent.hovered ? Qt.rgba(0.35, 0.80, 0.50, 0.22)
                                          : Qt.rgba(0.35, 0.80, 0.50, 0.13)
                                    border.width: 1
                                    border.color: Qt.rgba(0.55, 0.91, 0.66, 0.35)
                                }
                            }
                        }
                    }
                }
            }
        }

        Text {
            Layout.fillWidth: true
            Layout.preferredHeight: 20
            text: "Проверяйте сеть перед отправкой. Комиссия зависит от выбранной сети."
            color: "#bcb8c4"
            font.pixelSize: 9
            wrapMode: Text.WordWrap
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
        }
    }

    // A real TextField is used for reliable clipboard access; it stays outside the visible panel.
    QQC.TextField {
        id: clipboardField
        x: -1000
        y: -1000
        width: 1
        height: 1
        opacity: 0.01
        text: ""
        readOnly: true
        selectByMouse: true
        Accessible.name: "Адрес кошелька для копирования"
    }

    Timer {
        id: copiedFeedback
        interval: 1500
        repeat: false
        onTriggered: dialog.copiedSymbol = ""
    }
}
