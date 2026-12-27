// SPDX-FileCopyrightText: 2026 VenerisAsgard
// SPDX-License-Identifier: GPL-3.0-only

import QtQuick
import QtQuick.Effects
import org.kde.plasma.plasmoid

// Dark frosted glass: strong wallpaper diffusion, a charcoal tint and restrained highlights.
Item {
    id: glass

    // Every visible layer is composited first, then clipped once by a shared mask.
    // This prevents antialiasing fringes caused by stacking separately rounded layers.
    property real radius: 24
    readonly property real effectiveRadius: Math.max(0, Math.min(radius, Math.min(width, height) / 2))

    layer.enabled: true
    layer.smooth: true
    layer.effect: MultiEffect {
        autoPaddingEnabled: false
        maskEnabled: true
        maskSource: maskItem
        maskThresholdMin: 0.0
        maskSpreadAtMin: 1.0
    }
    property real cardOpacity: 0.94
    property real tintOpacity: 0.70
    property real blurAmount: 0.94
    property int blurMax: 48
    property bool liveBlur: false
    property bool disableWallpaperBlur: false

    readonly property var wallpaperItem: {
        if (disableWallpaperBlur)
            return null

        const containment = Plasmoid.containment
        if (!containment)
            return null

        const wallpaperObject = containment.wallpaperGraphicsObject
        if (!wallpaperObject)
            return null

        return findRenderableSource(wallpaperObject)
    }

    readonly property bool active: wallpaperItem !== null
                                   && wallpaperItem.width > 0
                                   && wallpaperItem.height > 0
                                   && width > 0
                                   && height > 0

    readonly property bool inEditMode: {
        const containment = Plasmoid.containment
        const corona = containment ? containment.corona : null
        return corona ? corona.editMode === true : false
    }

    property real _sourceX: 0
    property real _sourceY: 0

    function isLoader(node) {
        return node && node.sourceComponent !== undefined && node.item !== undefined
    }

    function findRenderableSource(node) {
        if (!node)
            return null

        if (isLoader(node))
            return findRenderableSource(node.item)

        if (typeof node.mapToItem === "function" && node.width > 0 && node.height > 0)
            return node

        const children = node.children
        if (children && children.length > 0) {
            for (let i = 0; i < children.length; ++i) {
                const candidate = findRenderableSource(children[i])
                if (candidate)
                    return candidate
            }
        }

        return null
    }

    function updateGeometry() {
        if (!active)
            return

        const position = glass.mapToItem(wallpaperItem, 0, 0)
        const nextX = Math.round(position.x)
        const nextY = Math.round(position.y)

        if (nextX !== _sourceX || nextY !== _sourceY) {
            _sourceX = nextX
            _sourceY = nextY
            if (!liveBlur)
                backdropSource.scheduleUpdate()
        }
    }

    Timer {
        interval: 60
        repeat: true
        running: glass.active && glass.visible && glass.inEditMode
        onTriggered: glass.updateGeometry()
    }

    onInEditModeChanged: {
        updateGeometry()
        if (!liveBlur && active)
            backdropSource.scheduleUpdate()
    }

    onWidthChanged: {
        updateGeometry()
        if (!liveBlur && active)
            backdropSource.scheduleUpdate()
    }

    onHeightChanged: {
        updateGeometry()
        if (!liveBlur && active)
            backdropSource.scheduleUpdate()
    }

    onVisibleChanged: {
        if (visible) {
            updateGeometry()
            if (!liveBlur && active)
                backdropSource.scheduleUpdate()
        }
    }

    Component.onCompleted: Qt.callLater(updateGeometry)

    ShaderEffectSource {
        id: backdropSource
        anchors.fill: parent
        visible: false
        live: glass.liveBlur
        sourceItem: glass.active ? glass.wallpaperItem : null
        sourceRect: glass.active
            ? Qt.rect(
                Math.max(0, Math.min(glass._sourceX, glass.wallpaperItem.width - glass.width)),
                Math.max(0, Math.min(glass._sourceY, glass.wallpaperItem.height - glass.height)),
                Math.max(1, Math.min(glass.width, glass.wallpaperItem.width)),
                Math.max(1, Math.min(glass.height, glass.wallpaperItem.height))
            )
            : Qt.rect(0, 0, 1, 1)
        hideSource: false
        smooth: true
        onSourceItemChanged: {
            if (sourceItem)
                scheduleUpdate()
        }
    }

    Item {
        id: maskItem
        anchors.fill: parent
        visible: false
        layer.enabled: true
        layer.smooth: true

        Rectangle {
            anchors.fill: parent
            radius: glass.effectiveRadius
            color: "#ffffff"
            antialiasing: true
            border.width: 0
        }
    }

    MultiEffect {
        id: blurEffect
        anchors.fill: parent
        visible: glass.active
        source: backdropSource
        autoPaddingEnabled: false
        blurEnabled: true
        blur: glass.blurAmount
        blurMax: glass.blurMax
        layer.enabled: !glass.liveBlur
        layer.smooth: true
    }

    // Opaque fallback prevents poor contrast if the wallpaper item cannot be sampled.
    Rectangle {
        anchors.fill: parent
        visible: !glass.active
        color: Qt.rgba(0.045, 0.052, 0.073, Math.min(0.98, glass.cardOpacity))
    }

    // The dark neutral tint suppresses saturated wallpaper colours without hiding the blur.
    Rectangle {
        anchors.fill: parent
        visible: glass.active
        color: Qt.rgba(0.035, 0.043, 0.062, glass.tintOpacity)
    }

    // A restrained vertical sheen gives the surface depth while keeping text contrast high.
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop {
                position: 0.0
                color: Qt.rgba(1.0, 1.0, 1.0, 0.105)
            }
            GradientStop {
                position: 0.16
                color: Qt.rgba(0.88, 0.91, 1.0, 0.035)
            }
            GradientStop {
                position: 0.56
                color: Qt.rgba(0.28, 0.30, 0.38, 0.035)
            }
            GradientStop {
                position: 1.0
                color: Qt.rgba(0.008, 0.012, 0.022, 0.31)
            }
        }
        border.width: 0
    }

    // A faint top reflection makes the glass read as a material, not a flat dark panel.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: glass.effectiveRadius * 0.8
        anchors.rightMargin: glass.effectiveRadius * 0.8
        anchors.topMargin: 1
        height: 1
        radius: 1
        color: Qt.rgba(1.0, 1.0, 1.0, 0.22)
    }
}
