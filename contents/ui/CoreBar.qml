/*
    SPDX-FileCopyrightText: 2026 kimodelle
    SPDX-License-Identifier: GPL-3.0-or-later

    One CPU thread: label, live frequency bar and the configured maximum
    frequency marker.
*/

import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Item {
    id: bar

    property int coreIndex: 0
    property int frequency: 0
    property int maximum: 1
    property int limitMaximum: 0
    property bool online: true
    property bool compact: false
    property bool dense: false
    property bool animate: true
    property real textScale: 1.0

    readonly property real ratio: {
        if (!online || maximum <= 0) {
            return 0;
        }
        return Math.max(0, Math.min(1, frequency / maximum));
    }
    readonly property real limitRatio: {
        if (!online || maximum <= 0 || limitMaximum <= 0) {
            return 0;
        }
        return Math.max(0, Math.min(1, limitMaximum / maximum));
    }

    implicitWidth: compact ? Kirigami.Units.gridUnit * 3.2 : Kirigami.Units.gridUnit * 5
    readonly property real baseHeight: compact ? Kirigami.Units.gridUnit * 2.2 : Kirigami.Units.gridUnit * 1.6
    implicitHeight: dense ? baseHeight * 0.34 : baseHeight
    opacity: online ? 1 : 0.4

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: bar.compact ? ("C" + bar.coreIndex) : (i18n("Core %1", bar.coreIndex) + "  " + (bar.online ? "" : i18n("offline")))
            font.pointSize: (bar.compact ? Kirigami.Theme.smallFont.pointSize : Kirigami.Theme.defaultFont.pointSize) * bar.textScale * (bar.dense ? 0.65 : 1)
            elide: Text.ElideRight
            opacity: 0.8
        }

        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            Rectangle {
                id: track
                anchors.fill: parent
                radius: Kirigami.Units.smallSpacing / 2
                color: Kirigami.Theme.backgroundColor
                border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.25)
                border.width: 1

                Rectangle {
                    anchors.left: parent.left
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: Math.max(0, parent.width * bar.ratio)
                    radius: track.radius
                    color: bar.online ? Kirigami.Theme.highlightColor : "transparent"

                    Behavior on width {
                        enabled: bar.animate
                        NumberAnimation {
                            duration: 180
                            easing.type: Easing.OutCubic
                        }
                    }
                }

                Rectangle {
                    visible: bar.limitRatio > 0 && bar.limitRatio < 1
                    x: Math.max(0, parent.width * bar.limitRatio - width / 2)
                    anchors.top: parent.top
                    anchors.bottom: parent.bottom
                    width: 1
                    color: Kirigami.Theme.textColor
                    opacity: 0.7
                }
            }
        }
    }
}
