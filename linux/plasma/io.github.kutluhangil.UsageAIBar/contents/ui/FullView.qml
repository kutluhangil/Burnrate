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

    required property var app

    readonly property var periods: app.viewState.periods || ({})
    readonly property var activePeriod: periods[app.selectedPeriod] || null
    readonly property var liveSessions: app.viewState.live || []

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
                visible: fullRoot.app.showingSettings
                icon.name: "go-previous-symbolic"
                onClicked: fullRoot.app.showingSettings = false
            }

            Kirigami.Heading {
                visible: fullRoot.app.showingSettings
                level: 4
                text: fullRoot.app.tr("Preferences")
                Layout.fillWidth: true
            }

            RowLayout {
                visible: !fullRoot.app.showingSettings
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
                        checked: fullRoot.app.selectedPeriod === modelData.id
                        text: fullRoot.app.tr(modelData.key)
                        onClicked: fullRoot.app.selectedPeriod = modelData.id
                    }
                }
            }

            PlasmaComponents3.ToolButton {
                visible: !fullRoot.app.showingSettings
                icon.name: "settings-configure-symbolic"
                PlasmaComponents3.ToolTip.visible: hovered
                PlasmaComponents3.ToolTip.text: fullRoot.app.tr("Preferences")
                onClicked: fullRoot.app.showingSettings = true
            }
        }
    }

    contentItem: Item {
        implicitWidth: Kirigami.Units.gridUnit * 22
        implicitHeight: Kirigami.Units.gridUnit * 28

        SettingsView {
            anchors.fill: parent
            visible: fullRoot.app.showingSettings
            app: fullRoot.app
        }

        Flickable {
            id: mainScroll
            anchors.fill: parent
            visible: !fullRoot.app.showingSettings
            clip: true
            contentWidth: width
            contentHeight: mainCol.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            PlasmaComponents3.ScrollBar.vertical: PlasmaComponents3.ScrollBar {
                id: mainVBar
            }

            ColumnLayout {
                id: mainCol
                width: mainScroll.width - (mainVBar.visible ? mainVBar.width : 0)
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
                        icon.name: (fullRoot.app.viewState.problem || "") !== "" ? "dialog-warning-symbolic" : "content-loading-symbolic"
                        text: (fullRoot.app.viewState.problem || "") !== "" ? fullRoot.app.viewState.problem : fullRoot.app.tr("Reading your logs…")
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
                            text: fullRoot.app.tr("API equivalent")
                            font: Kirigami.Theme.smallFont
                            opacity: 0.72
                            PlasmaComponents3.ToolTip.visible: apiHover.containsMouse
                            PlasmaComponents3.ToolTip.text: fullRoot.app.tr("Estimated from list prices, not a bill.")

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

                                    HoverHandler {
                                        id: rowHover
                                    }

                                    PlasmaComponents3.ToolTip.visible: rowHover.hovered && modelData.tooltip !== ""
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
                                }
                            }

                            PlasmaComponents3.Label {
                                visible: !!fullRoot.activePeriod && fullRoot.activePeriod.providers.length === 0
                                text: fullRoot.app.tr("No usage in this period.")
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
                                    text: fullRoot.app.tr("Now")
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
                        visible: (fullRoot.app.viewState.unpriced_note || "") !== ""
                        Layout.fillWidth: true
                        text: fullRoot.app.viewState.unpriced_note || ""
                        font: Kirigami.Theme.smallFont
                        opacity: 0.72
                        wrapMode: Text.WordWrap
                    }

                    // Updated footer ----------------------------------------
                    PlasmaComponents3.Label {
                        visible: (fullRoot.app.viewState.updated_text || "") !== ""
                        Layout.fillWidth: true
                        text: fullRoot.app.viewState.updated_text || ""
                        font: Kirigami.Theme.smallFont
                        opacity: 0.65
                    }
                }
            }
        }
    }
}
