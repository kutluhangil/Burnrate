/*
 * Inline preferences view inside the Plasma popover, backed by settings.json via the bridge.
 */
import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

Flickable {
    id: settingsRoot

    required property var app

    property bool confirmRescan: false

    readonly property var prefs: app.viewState.prefs || ({})
    readonly property var providers: app.viewState.provider_meta || []
    readonly property var subs: prefs.subscriptions || ({})

    clip: true
    contentWidth: width
    contentHeight: settingsCol.implicitHeight
    boundsBehavior: Flickable.StopAtBounds

    PlasmaComponents3.ScrollBar.vertical: PlasmaComponents3.ScrollBar {
        id: settingsVBar
    }

    function idxOf(keys, val) {
        const i = keys.indexOf(val)
        return i >= 0 ? i : 0
    }

    function toggleProvider(pid, enabled) {
        const cur = (prefs.disabled || []).slice()
        const idx = cur.indexOf(pid)
        if (enabled && idx >= 0) cur.splice(idx, 1)
        if (!enabled && idx < 0) cur.push(pid)
        app.sendPref("disabled", cur.sort())
    }

    function updateSubscription(pid, amount) {
        const next = Object.assign({}, subs)
        if (amount > 0) {
            next[pid] = amount
        } else {
            delete next[pid]
        }
        app.sendPref("subscriptions", next)
    }

    function statusLabel(code) {
        if (code === "ok") return app.tr("Found")
        if (code === "missing") return app.tr("Not installed")
        if (code === "disabled") return app.tr("Off")
        return code || ""
    }

    ColumnLayout {
        id: settingsCol
        width: settingsRoot.width - (settingsVBar.visible ? settingsVBar.width : 0)
        spacing: Kirigami.Units.largeSpacing

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing

            // General -------------------------------------------------------
            Kirigami.Heading {
                level: 4
                text: settingsRoot.app.tr("General")
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                PlasmaComponents3.Label {
                    text: settingsRoot.app.tr("Top bar text")
                    Layout.fillWidth: true
                }
                PlasmaComponents3.ComboBox {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                    readonly property var keys: ["none", "today_cost", "week_cost", "today_tokens"]
                    model: [
                        settingsRoot.app.tr("None"),
                        settingsRoot.app.tr("Today's cost"),
                        settingsRoot.app.tr("This week's cost"),
                        settingsRoot.app.tr("Today's tokens")
                    ]
                    currentIndex: settingsRoot.idxOf(keys, settingsRoot.prefs.menu_text || "today_cost")
                    onActivated: idx => settingsRoot.app.sendPref("menu_text", keys[idx])
                }

                PlasmaComponents3.Label {
                    text: settingsRoot.app.tr("Window opens on")
                    Layout.fillWidth: true
                }
                PlasmaComponents3.ComboBox {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                    readonly property var keys: ["today", "week", "month", "year", "all"]
                    model: [
                        settingsRoot.app.tr("Today"),
                        settingsRoot.app.tr("Week"),
                        settingsRoot.app.tr("Month"),
                        settingsRoot.app.tr("Year"),
                        settingsRoot.app.tr("All")
                    ]
                    currentIndex: settingsRoot.idxOf(keys, settingsRoot.prefs.default_period || "today")
                    onActivated: idx => settingsRoot.app.sendPref("default_period", keys[idx])
                }

                PlasmaComponents3.Label {
                    text: settingsRoot.app.tr("Language")
                    Layout.fillWidth: true
                }
                PlasmaComponents3.ComboBox {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                    readonly property var keys: ["system", "en", "tr"]
                    model: [settingsRoot.app.tr("System"), "English", "Türkçe"]
                    currentIndex: settingsRoot.idxOf(keys, settingsRoot.prefs.language || "system")
                    onActivated: idx => settingsRoot.app.sendPref("language", keys[idx])
                }
            }

            RowLayout {
                Layout.fillWidth: true
                PlasmaComponents3.Label {
                    text: settingsRoot.app.tr("Update prices daily from models.dev")
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
                PlasmaComponents3.Switch {
                    checked: settingsRoot.prefs.refresh_prices !== false
                    onToggled: settingsRoot.app.sendPref("refresh_prices", checked)
                }
            }

            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: settingsRoot.app.tr("Logs are read on this computer only. The price list is the only download, and it can be turned off.")
                font: Kirigami.Theme.smallFont
                opacity: 0.72
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                PlasmaComponents3.Button {
                    visible: !settingsRoot.confirmRescan
                    text: settingsRoot.app.tr("Rescan all logs…")
                    onClicked: settingsRoot.confirmRescan = true
                }
                PlasmaComponents3.Label {
                    visible: settingsRoot.confirmRescan
                    text: settingsRoot.app.tr("Rescan all logs?")
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
                PlasmaComponents3.Button {
                    visible: settingsRoot.confirmRescan
                    text: settingsRoot.app.tr("Cancel")
                    onClicked: settingsRoot.confirmRescan = false
                }
                PlasmaComponents3.Button {
                    visible: settingsRoot.confirmRescan
                    text: settingsRoot.app.tr("Rescan")
                    onClicked: {
                        settingsRoot.confirmRescan = false
                        settingsRoot.app.triggerRescan()
                    }
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            // Providers -----------------------------------------------------
            Kirigami.Heading {
                level: 4
                text: settingsRoot.app.tr("Providers")
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: settingsRoot.app.tr("Only token counts and timestamps are read, never prompts or replies.")
                font: Kirigami.Theme.smallFont
                opacity: 0.72
                wrapMode: Text.WordWrap
            }

            Repeater {
                model: settingsRoot.providers
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Rectangle {
                        width: 8
                        height: 8
                        radius: 4
                        color: modelData.color
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0
                        PlasmaComponents3.Label {
                            text: modelData.name
                            Layout.fillWidth: true
                        }
                        PlasmaComponents3.Label {
                            text: settingsRoot.statusLabel(modelData.status)
                            font: Kirigami.Theme.smallFont
                            opacity: 0.7
                            visible: text !== ""
                        }
                    }
                    PlasmaComponents3.Switch {
                        checked: !!modelData.enabled
                        onToggled: settingsRoot.toggleProvider(modelData.id, checked)
                    }
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            // Character -----------------------------------------------------
            Kirigami.Heading {
                level: 4
                text: settingsRoot.app.tr("Character")
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                PlasmaComponents3.Label {
                    text: settingsRoot.app.tr("Character")
                    Layout.fillWidth: true
                }
                PlasmaComponents3.ComboBox {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                    readonly property var keys: ["bit", "orbit", "bars", "none"]
                    model: ["Bit", settingsRoot.app.tr("Orbit"), settingsRoot.app.tr("Bars"), settingsRoot.app.tr("None")]
                    currentIndex: settingsRoot.idxOf(keys, settingsRoot.prefs.character || "bit")
                    onActivated: idx => settingsRoot.app.sendPref("character", keys[idx])
                }

                PlasmaComponents3.Label {
                    text: settingsRoot.app.tr("Sound when a turn ends")
                    Layout.fillWidth: true
                }
                PlasmaComponents3.ComboBox {
                    Layout.preferredWidth: Kirigami.Units.gridUnit * 9
                    readonly property var keys: ["off", "every_turn", "long_turns"]
                    model: [
                        settingsRoot.app.tr("Off"),
                        settingsRoot.app.tr("Every turn"),
                        settingsRoot.app.tr("Turns longer than 2 minutes")
                    ]
                    currentIndex: settingsRoot.idxOf(keys, settingsRoot.prefs.sound || "long_turns")
                    onActivated: idx => settingsRoot.app.sendPref("sound", keys[idx])
                }
            }

            RowLayout {
                Layout.fillWidth: true
                PlasmaComponents3.Label {
                    text: settingsRoot.app.tr("Colour follows the working AI")
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
                PlasmaComponents3.Switch {
                    checked: settingsRoot.prefs.color_by_provider !== false
                    onToggled: settingsRoot.app.sendPref("color_by_provider", checked)
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            // Plans ---------------------------------------------------------
            Kirigami.Heading {
                level: 4
                text: settingsRoot.app.tr("Plans")
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: settingsRoot.app.tr("Monthly fees you pay. The window compares them with the API value of your usage.")
                font: Kirigami.Theme.smallFont
                opacity: 0.72
                wrapMode: Text.WordWrap
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                PlasmaComponents3.Label {
                    text: "Claude (" + settingsRoot.app.tr("USD per month") + ")"
                    Layout.fillWidth: true
                }
                PlasmaComponents3.SpinBox {
                    from: 0
                    to: 2000
                    value: Math.round(settingsRoot.subs["claude"] || 0)
                    onValueModified: settingsRoot.updateSubscription("claude", value)
                }

                PlasmaComponents3.Label {
                    text: "ChatGPT (" + settingsRoot.app.tr("USD per month") + ")"
                    Layout.fillWidth: true
                }
                PlasmaComponents3.SpinBox {
                    from: 0
                    to: 2000
                    value: Math.round(settingsRoot.subs["codex"] || 0)
                    onValueModified: settingsRoot.updateSubscription("codex", value)
                }

                PlasmaComponents3.Label {
                    text: "Google AI (" + settingsRoot.app.tr("USD per month") + ")"
                    Layout.fillWidth: true
                }
                PlasmaComponents3.SpinBox {
                    from: 0
                    to: 2000
                    value: Math.round(settingsRoot.subs["antigravity"] || 0)
                    onValueModified: settingsRoot.updateSubscription("antigravity", value)
                }
            }
        }
    }
}
