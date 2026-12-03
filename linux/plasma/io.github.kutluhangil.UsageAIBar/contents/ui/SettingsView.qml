/*
 * Inline preferences view inside the Plasma popover, backed by settings.json via the bridge.
 */
import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

PlasmaComponents3.ScrollView {
    id: settingsRoot

    required property var root

    property bool confirmRescan: false

    readonly property var prefs: root.viewState.prefs || ({})
    readonly property var providers: root.viewState.provider_meta || []
    readonly property var subs: prefs.subscriptions || ({})

    PlasmaComponents3.ScrollBar.horizontal.policy: PlasmaComponents3.ScrollBar.AlwaysOff
    contentWidth: availableWidth

    function idxOf(keys, val) {
        const i = keys.indexOf(val)
        return i >= 0 ? i : 0
    }

    function toggleProvider(pid, enabled) {
        const cur = (prefs.disabled || []).slice()
        const idx = cur.indexOf(pid)
        if (enabled && idx >= 0) cur.splice(idx, 1)
        if (!enabled && idx < 0) cur.push(pid)
        root.sendPref("disabled", cur.sort())
    }

    function updateSubscription(pid, amount) {
        const next = Object.assign({}, subs)
        if (amount > 0) {
            next[pid] = amount
        } else {
            delete next[pid]
        }
        root.sendPref("subscriptions", next)
    }

    function statusLabel(code) {
        if (code === "ok") return root.tr("Found")
        if (code === "missing") return root.tr("Not installed")
        if (code === "disabled") return root.tr("Off")
        return code || ""
    }

    ColumnLayout {
        width: settingsRoot.availableWidth
        spacing: Kirigami.Units.largeSpacing

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.largeSpacing
            spacing: Kirigami.Units.largeSpacing

            // General -------------------------------------------------------
            Kirigami.Heading {
                level: 4
                text: root.tr("General")
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                PlasmaComponents3.Label {
                    text: root.tr("Top bar text")
                    Layout.fillWidth: true
                }
                PlasmaComponents3.ComboBox {
                    readonly property var keys: ["none", "today_cost", "week_cost", "today_tokens"]
                    model: [
                        root.tr("None"),
                        root.tr("Today's cost"),
                        root.tr("This week's cost"),
                        root.tr("Today's tokens")
                    ]
                    currentIndex: settingsRoot.idxOf(keys, settingsRoot.prefs.menu_text || "today_cost")
                    onActivated: idx => root.sendPref("menu_text", keys[idx])
                }

                PlasmaComponents3.Label {
                    text: root.tr("Window opens on")
                    Layout.fillWidth: true
                }
                PlasmaComponents3.ComboBox {
                    readonly property var keys: ["today", "week", "month", "year", "all"]
                    model: [
                        root.tr("Today"),
                        root.tr("Week"),
                        root.tr("Month"),
                        root.tr("Year"),
                        root.tr("All")
                    ]
                    currentIndex: settingsRoot.idxOf(keys, settingsRoot.prefs.default_period || "today")
                    onActivated: idx => root.sendPref("default_period", keys[idx])
                }

                PlasmaComponents3.Label {
                    text: root.tr("Language")
                    Layout.fillWidth: true
                }
                PlasmaComponents3.ComboBox {
                    readonly property var keys: ["system", "en", "tr"]
                    model: [root.tr("System"), "English", "Türkçe"]
                    currentIndex: settingsRoot.idxOf(keys, settingsRoot.prefs.language || "system")
                    onActivated: idx => root.sendPref("language", keys[idx])
                }
            }

            RowLayout {
                Layout.fillWidth: true
                PlasmaComponents3.Label {
                    text: root.tr("Update prices daily from models.dev")
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
                PlasmaComponents3.Switch {
                    checked: settingsRoot.prefs.refresh_prices !== false
                    onToggled: root.sendPref("refresh_prices", checked)
                }
            }

            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: root.tr("Logs are read on this computer only. The price list is the only download, and it can be turned off.")
                font: Kirigami.Theme.smallFont
                opacity: 0.72
                wrapMode: Text.WordWrap
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing
                PlasmaComponents3.Button {
                    visible: !settingsRoot.confirmRescan
                    text: root.tr("Rescan all logs…")
                    onClicked: settingsRoot.confirmRescan = true
                }
                PlasmaComponents3.Label {
                    visible: settingsRoot.confirmRescan
                    text: root.tr("Rescan all logs?")
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
                PlasmaComponents3.Button {
                    visible: settingsRoot.confirmRescan
                    text: root.tr("Cancel")
                    onClicked: settingsRoot.confirmRescan = false
                }
                PlasmaComponents3.Button {
                    visible: settingsRoot.confirmRescan
                    text: root.tr("Rescan")
                    onClicked: {
                        settingsRoot.confirmRescan = false
                        root.triggerRescan()
                    }
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            // Providers -----------------------------------------------------
            Kirigami.Heading {
                level: 4
                text: root.tr("Providers")
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: root.tr("Only token counts and timestamps are read, never prompts or replies.")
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
                text: root.tr("Character")
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: Kirigami.Units.largeSpacing
                rowSpacing: Kirigami.Units.smallSpacing

                PlasmaComponents3.Label {
                    text: root.tr("Character")
                    Layout.fillWidth: true
                }
                PlasmaComponents3.ComboBox {
                    readonly property var keys: ["bit", "orbit", "bars", "none"]
                    model: ["Bit", root.tr("Orbit"), root.tr("Bars"), root.tr("None")]
                    currentIndex: settingsRoot.idxOf(keys, settingsRoot.prefs.character || "bit")
                    onActivated: idx => root.sendPref("character", keys[idx])
                }

                PlasmaComponents3.Label {
                    text: root.tr("Sound when a turn ends")
                    Layout.fillWidth: true
                }
                PlasmaComponents3.ComboBox {
                    readonly property var keys: ["off", "every_turn", "long_turns"]
                    model: [
                        root.tr("Off"),
                        root.tr("Every turn"),
                        root.tr("Turns longer than 2 minutes")
                    ]
                    currentIndex: settingsRoot.idxOf(keys, settingsRoot.prefs.sound || "long_turns")
                    onActivated: idx => root.sendPref("sound", keys[idx])
                }
            }

            RowLayout {
                Layout.fillWidth: true
                PlasmaComponents3.Label {
                    text: root.tr("Colour follows the working AI")
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                }
                PlasmaComponents3.Switch {
                    checked: settingsRoot.prefs.color_by_provider !== false
                    onToggled: root.sendPref("color_by_provider", checked)
                }
            }

            Kirigami.Separator { Layout.fillWidth: true }

            // Plans ---------------------------------------------------------
            Kirigami.Heading {
                level: 4
                text: root.tr("Plans")
            }
            PlasmaComponents3.Label {
                Layout.fillWidth: true
                text: root.tr("Monthly fees you pay. The window compares them with the API value of your usage.")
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
                    text: "Claude (" + root.tr("USD per month") + ")"
                    Layout.fillWidth: true
                }
                PlasmaComponents3.SpinBox {
                    from: 0
                    to: 2000
                    value: Math.round(settingsRoot.subs["claude"] || 0)
                    onValueModified: settingsRoot.updateSubscription("claude", value)
                }

                PlasmaComponents3.Label {
                    text: "ChatGPT (" + root.tr("USD per month") + ")"
                    Layout.fillWidth: true
                }
                PlasmaComponents3.SpinBox {
                    from: 0
                    to: 2000
                    value: Math.round(settingsRoot.subs["codex"] || 0)
                    onValueModified: settingsRoot.updateSubscription("codex", value)
                }

                PlasmaComponents3.Label {
                    text: "Google AI (" + root.tr("USD per month") + ")"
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
