/*
 * Popover full representation matching the macOS panel and GTK window.
 */
import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras

PlasmaExtras.Representation {
    id: fullRoot

    required property var root

    readonly property var periods: root.viewState.periods || ({})
    readonly property var activePeriod: periods[root.selectedPeriod] || null
    readonly property var liveSessions: root.viewState.live || []

    Layout.minimumWidth: Kirigami.Units.gridUnit * 20
    Layout.minimumHeight: Kirigami.Units.gridUnit * 24
    Layout.preferredWidth: Kirigami.Units.gridUnit * 22
    Layout.preferredHeight: Kirigami.Units.gridUnit * 32

    collapseMarginsHint: true

    header: PlasmaExtras.PlasmoidHeading {
        RowLayout {
            anchors.fill: parent
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents3.ToolButton {
                visible: root.showingSettings
                icon.name: "go-previous-symbolic"
                onClicked: root.showingSettings = false
            }

            Kirigami.Heading {
                visible: root.showingSettings
                level: 4
                text: root.tr("Preferences")
                Layout.fillWidth: true
            }

            RowLayout {
                visible: !root.showingSettings
                Layout.fillWidth: true
                spacing: 2

                Repeater {
                    model: [
                        { id: "today", key: "Today" },
                        { id: "week", key: "Week" },
                        { id: "month", key: "Month" },
                        { id: "year", key: "Year" },
                        { id: "all", key: "All" }
                    ]
                    delegate: PlasmaComponents3.ToolButton {
                        required property var modelData
                        Layout.fillWidth: true
                        checkable: true
                        checked: root.selectedPeriod === modelData.id
                        text: root.tr(modelData.key)
                        onClicked: root.selectedPeriod = modelData.id
                    }
                }
            }

            PlasmaComponents3.ToolButton {
                visible: !root.showingSettings
                icon.name: "settings-configure-symbolic"
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.text: root.tr("Preferences")
                onClicked: root.showingSettings = true
            }
        }
    }

    contentItem: Item {
        SettingsView {
            anchors.fill: parent
            visible: root.showingSettings
            root: fullRoot.root
        }

        PlasmaComponents3.ScrollView {
            id: mainScroll
            anchors.fill: parent
            visible: !root.showingSettings
            PlasmaComponents3.ScrollBar.horizontal.policy: PlasmaComponents3.ScrollBar.AlwaysOff
            contentWidth: availableWidth

            ColumnLayout {
                width: mainScroll.availableWidth
                spacing: Kirigami.Units.largeSpacing

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.margins: Kirigami.Units.largeSpacing
                    spacing: Kirigami.Units.largeSpacing

                    // Loading or core problem placeholder ---------------------
                    Kirigami.PlaceholderMessage {
                        Layout.fillWidth: true
                        Layout.topMargin: Kirigami.Units.gridUnit * 3
                        visible: !fullRoot.activePeriod
                        icon.name: (root.viewState.problem || "") !== "" ? "dialog-warning-symbolic" : "content-loading-symbolic"
                        text: (root.viewState.problem || "") !== "" ? root.viewState.problem : root.tr("Reading your logs…")
                    }

                    // Cost header -------------------------------------------
                    RowLayout {
                        visible: !!fullRoot.activePeriod
                        Layout.fillWidth: true
                        spacing: Kirigami.Units.smallSpacing

                        PlasmaComponents3.Label {
                            text: fullRoot.activePeriod ? fullRoot.activePeriod.cost_text : ""
                            font.pixelSize: Math.round(Kirigami.Theme.defaultFont.pixelSize * 2.0)
                            font.weight: Font.Bold
                            font.features: { "tnum": 1 }
                        }

                        Item { Layout.fillWidth: true }

                        PlasmaComponents3.Label {
                            text: root.tr("API equivalent")
                            font: Kirigami.Theme.smallFont
                            opacity: 0.72
                            PlasmaComponents3.ToolTip.visible: apiHover.containsMouse
                            PlasmaComponents3.ToolTip.text: root.tr("Estimated from list prices, not a bill.")

                            MouseArea {
                                id: apiHover
                                anchors.fill: parent
                                hoverEnabled: true
                            }
                        }
                    }

                    PlasmaComponents3.Label {
                        visible: !!fullRoot.activePeriod
                        Layout.fillWidth: true
                        text: fullRoot.activePeriod ? fullRoot.activePeriod.caption : ""
                        font.features: { "tnum": 1 }
                        opacity: 0.75
                        wrapMode: Text.WordWrap
                    }

                    // Chart card --------------------------------------------
                    Rectangle {
                        visible: !!fullRoot.activePeriod
                        Layout.fillWidth: true
                        implicitHeight: chartCardCol.implicitHeight + Kirigami.Units.largeSpacing * 2
                        radius: Kirigami.Units.smallSpacing * 2
                        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.06)
                        border.width: 1
                        border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)

                        ColumnLayout {
                            id: chartCardCol
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.largeSpacing
                            spacing: Kirigami.Units.smallSpacing

                            ChartCanvas {
                                id: chart
                                Layout.fillWidth: true
                                bars: fullRoot.activePeriod ? fullRoot.activePeriod.bars : []
                                maxCost: fullRoot.activePeriod ? fullRoot.activePeriod.max_bar_cost : 1.0
                                emptyBarColor: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.14)
                            }

                            PlasmaComponents3.Label {
                                Layout.fillWidth: true
                                text: chart.hoveredBar ? chart.hoveredBar.hover_text : (fullRoot.activePeriod ? fullRoot.activePeriod.axis_label : "")
                                font: Kirigami.Theme.smallFont
                                opacity: 0.72
                            }
                        }
                    }

                    // Providers card ----------------------------------------
                    Rectangle {
                        visible: !!fullRoot.activePeriod
                        Layout.fillWidth: true
                        implicitHeight: providersCardCol.implicitHeight + Kirigami.Units.largeSpacing * 2
                        radius: Kirigami.Units.smallSpacing * 2
                        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.06)
                        border.width: 1
                        border.color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.10)

                        ColumnLayout {
                            id: providersCardCol
                            anchors.fill: parent
                            anchors.margins: Kirigami.Units.largeSpacing
                            spacing: Kirigami.Units.mediumSpacing

                            Repeater {
                                model: fullRoot.activePeriod ? fullRoot.activePeriod.providers : []
                                delegate: ColumnLayout {
                                    id: provRow
                                    required property var modelData
                                    Layout.fillWidth: true
                                    spacing: 4

                                    PlasmaComponents3.ToolTip.visible: rowHover.containsMouse && modelData.tooltip !== ""
                                    PlasmaComponents3.ToolTip.text: modelData.tooltip

                                    RowLayout {
                                        Layout.fillWidth: true
                                        spacing: Kirigami.Units.smallSpacing

                                        Rectangle {
                                            width: 8
                                            height: 8
                                            radius: 4
                                            color: modelData.color
                                        }
                                        PlasmaComponents3.Label {
                                            text: modelData.name
                                            font.weight: Font.DemiBold
                                            Layout.fillWidth: true
                                        }
                                        PlasmaComponents3.Label {
                                            text: modelData.cost_text
                                            font.features: { "tnum": 1 }
                                        }
                                        PlasmaComponents3.Label {
                                            text: modelData.tokens_text
                                            opacity: 0.72
                                            font.features: { "tnum": 1 }
                                            Layout.preferredWidth: Kirigami.Units.gridUnit * 3
                                            horizontalAlignment: Text.AlignRight
                                        }
                                        PlasmaComponents3.Label {
                                            text: modelData.duration_text
                                            opacity: 0.72
                                            font.features: { "tnum": 1 }
                                            Layout.preferredWidth: Kirigami.Units.gridUnit * 3.5
                                            horizontalAlignment: Text.AlignRight
                                        }
                                    }

                                    Rectangle {
                                        Layout.fillWidth: true
                                        height: 3
                                        radius: 1.5
                                        color: Qt.rgba(Kirigami.Theme.textColor.r, Kirigami.Theme.textColor.g, Kirigami.Theme.textColor.b, 0.12)

                                        Rectangle {
                                            height: parent.height
                                            radius: 1.5
                                            width: Math.max(3, parent.width * Math.min(1, Math.max(0, modelData.share)))
                                            color: modelData.color
                                        }
                                    }

                                    MouseArea {
                                        id: rowHover
                                        anchors.fill: parent
                                        hoverEnabled: true
                                    }
                                }
                            }

                            PlasmaComponents3.Label {
                                visible: !!fullRoot.activePeriod && fullRoot.activePeriod.providers.length === 0
                                text: root.tr("No usage in this period.")
                                opacity: 0.72
                            }

                            PlasmaComponents3.Label {
                                visible: !!fullRoot.activePeriod && (fullRoot.activePeriod.missing_text || "") !== ""
                                Layout.fillWidth: true
                                text: fullRoot.activePeriod ? fullRoot.activePeriod.missing_text : ""
                                font: Kirigami.Theme.smallFont
                                opacity: 0.72
                                wrapMode: Text.WordWrap
                            }
                        }
                    }

                    // Subscription value ------------------------------------
                    PlasmaComponents3.Label {
                        visible: !!fullRoot.activePeriod && (fullRoot.activePeriod.value_text || "") !== ""
                        Layout.fillWidth: true
                        text: fullRoot.activePeriod ? fullRoot.activePeriod.value_text : ""
                        font.features: { "tnum": 1 }
                    }

                    // Live sessions -----------------------------------------
                    ColumnLayout {
                        visible: fullRoot.liveSessions.length > 0
                        Layout.fillWidth: true
                        spacing: 4

                        Repeater {
                            model: fullRoot.liveSessions
                            delegate: RowLayout {
                                required property var modelData
                                Layout.fillWidth: true
                                spacing: Kirigami.Units.smallSpacing

                                Rectangle {
                                    width: 6
                                    height: 6
                                    radius: 3
                                    color: modelData.color
                                }
                                PlasmaComponents3.Label {
                                    text: root.tr("Now")
                                    opacity: 0.72
                                }
                                PlasmaComponents3.Label {
                                    text: modelData.name
                                    font.weight: Font.DemiBold
                                }
                                PlasmaComponents3.Label {
                                    text: "· " + modelData.project
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                }
                                PlasmaComponents3.Label {
                                    text: modelData.duration_text
                                    opacity: 0.72
                                    font.features: { "tnum": 1 }
                                }
                            }
                        }
                    }

                    // Unpriced models note ----------------------------------
                    PlasmaComponents3.Label {
                        visible: (root.viewState.unpriced_note || "") !== ""
                        Layout.fillWidth: true
                        text: root.viewState.unpriced_note || ""
                        font: Kirigami.Theme.smallFont
                        opacity: 0.72
                        wrapMode: Text.WordWrap
                    }

                    // Updated footer ----------------------------------------
                    PlasmaComponents3.Label {
                        visible: (root.viewState.updated_text || "") !== ""
                        Layout.fillWidth: true
                        text: root.viewState.updated_text || ""
                        font: Kirigami.Theme.smallFont
                        opacity: 0.65
                    }
                }
            }
        }
    }
}
