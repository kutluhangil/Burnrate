/*
 * Panel compact representation: sprite character + optional cost/token label + tooltip.
 */
import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid

MouseArea {
    id: compactRoot

    required property var root

    readonly property bool vertical: Plasmoid.formFactor === PlasmaCore.Types.Vertical
    readonly property string charKind: root.trayState.character || "bit"
    readonly property string menuText: root.trayState.menu_text || ""
    readonly property bool showSprite: charKind !== "none" || menuText === ""
    readonly property bool showText: menuText !== "" && !vertical

    implicitWidth: vertical ? Kirigami.Units.iconSizes.medium : row.implicitWidth + Kirigami.Units.smallSpacing * 2
    implicitHeight: vertical ? row.implicitHeight + Kirigami.Units.smallSpacing * 2 : Kirigami.Units.iconSizes.medium
    Layout.minimumWidth: implicitWidth
    Layout.preferredWidth: implicitWidth
    Layout.minimumHeight: implicitHeight
    Layout.preferredHeight: implicitHeight

    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    onClicked: root.expanded = !root.expanded

    PlasmaCore.ToolTipArea {
        anchors.fill: parent
        mainText: root.trayState.tooltip_title || "UsageAI Bar"
        subText: root.trayState.tooltip_body || ""
    }

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: Kirigami.Units.smallSpacing

        SpriteCanvas {
            id: sprite
            visible: compactRoot.showSprite
            Layout.preferredWidth: Kirigami.Units.iconSizes.smallMedium
            Layout.preferredHeight: Kirigami.Units.iconSizes.smallMedium
            Layout.alignment: Qt.AlignVCenter
            kind: compactRoot.charKind === "none" ? "bit" : compactRoot.charKind
            phase: root.animPhase
            hop: root.hopProgress
            working: root.working
            accentColor: root.trayState.accent_hex || "#D97757"
            inkColor: Kirigami.Theme.textColor
        }

        PlasmaComponents3.Label {
            visible: compactRoot.showText
            text: compactRoot.menuText
            font.pixelSize: Math.max(10, Math.round(Kirigami.Theme.defaultFont.pixelSize * 0.92))
            font.features: { "tnum": 1 }
            color: Kirigami.Theme.textColor
            Layout.alignment: Qt.AlignVCenter
        }
    }
}
