/*
 * UsageAI Bar Plasma 6 Applet root: connects to the local Unix-socket bridge,
 * drives the idle-aware panel sprite animation, and hosts compact/full views.
 */
import QtQuick

import org.kde.kirigami as Kirigami
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.plasmoid

PlasmoidItem {
    id: plasmoidRoot

    switchWidth: Kirigami.Units.gridUnit * 12
    switchHeight: Kirigami.Units.gridUnit * 12

    property var viewState: ({})
    property int currentSeq: 0
    property int lastHopSeq: -1
    property bool waitingReply: false
    property string selectedPeriod: "today"
    property bool periodInitialized: false
    property bool showingSettings: false

    property real animPhase: 0.0
    property real hopProgress: 0.0
    property real hopStartedMs: 0.0
    property bool hopActive: false

    readonly property var trayState: viewState.tray || ({})
    readonly property bool working: !!trayState.working
    readonly property int liveCount: (viewState.live || []).length
    readonly property var strings: viewState.strings || ({})

    Plasmoid.status: working ? PlasmaCore.Types.ActiveStatus : PlasmaCore.Types.PassiveStatus
    Plasmoid.icon: "io.github.kutluhangil.UsageAIBar"

    Plasmoid.contextualActions: [
        PlasmaCore.Action {
            text: plasmoidRoot.tr("Preferences")
            icon.name: "settings-configure-symbolic"
            onTriggered: {
                plasmoidRoot.showingSettings = true
                plasmoidRoot.expanded = true
            }
        }
    ]

    function tr(key) {
        return strings[key] || key
    }

    function bridgeCmd(subcommand) {
        return "PATH=\"$HOME/.local/bin:/usr/local/bin:/usr/bin\" usageai-plasma-bridge " + subcommand
    }

    function scheduleWait() {
        if (waitingReply) return
        waitingReply = true
        waitEngine.connectSource(bridgeCmd("wait " + currentSeq))
    }

    function sendPref(key, value) {
        const escaped = JSON.stringify(value).replace(/'/g, "'\\''")
        cmdEngine.connectSource(bridgeCmd("set " + key + " '" + escaped + "'"))
    }

    function triggerRescan() {
        cmdEngine.connectSource(bridgeCmd("rescan"))
    }

    function applyState(raw) {
        if (!raw) return
        try {
            const parsed = JSON.parse(raw)
            if ((parsed.seq || 0) < currentSeq) return
            viewState = parsed
            currentSeq = parsed.seq || 0
            if (!periodInitialized && parsed.prefs && parsed.prefs.default_period) {
                selectedPeriod = parsed.prefs.default_period
                periodInitialized = true
            }
            if (lastHopSeq < 0) {
                lastHopSeq = parsed.hop_seq || 0
            } else if ((parsed.hop_seq || 0) > lastHopSeq) {
                lastHopSeq = parsed.hop_seq || 0
                if ((parsed.tray && parsed.tray.character) !== "none") {
                    hopStartedMs = Date.now()
                    hopActive = true
                }
            }
        } catch (e) {
            // Ignore partial or malformed lines; next wait retries.
        }
    }

    onExpandedChanged: {
        if (!plasmoidRoot.expanded) {
            showingSettings = false
        }
    }

    Plasma5Support.DataSource {
        id: waitEngine
        engine: "executable"
        onNewData: (sourceName, data) => {
            waitEngine.disconnectSource(sourceName)
            plasmoidRoot.waitingReply = false
            if (data["exit code"] === 0 && data["stdout"]) {
                plasmoidRoot.applyState(data["stdout"])
                plasmoidRoot.scheduleWait()
            } else {
                retryTimer.restart()
            }
        }
    }

    Plasma5Support.DataSource {
        id: cmdEngine
        engine: "executable"
        onNewData: (sourceName, data) => {
            cmdEngine.disconnectSource(sourceName)
            if (data["exit code"] === 0 && data["stdout"]) {
                plasmoidRoot.applyState(data["stdout"])
            }
        }
    }

    Timer {
        id: retryTimer
        interval: 3000
        repeat: false
        onTriggered: plasmoidRoot.scheduleWait()
    }

    Timer {
        id: animTimer
        interval: 125
        repeat: true
        running: plasmoidRoot.working || plasmoidRoot.hopActive
        onTriggered: {
            const count = Math.min(Math.max(plasmoidRoot.liveCount, 1), 3)
            const loopS = 0.8 / Math.sqrt(count)
            plasmoidRoot.animPhase = (plasmoidRoot.animPhase + 0.125 / loopS) % 1.0
            if (plasmoidRoot.hopActive) {
                const t = (Date.now() - plasmoidRoot.hopStartedMs) / 600.0
                if (t >= 1.0) {
                    plasmoidRoot.hopActive = false
                    plasmoidRoot.hopProgress = 0.0
                } else {
                    plasmoidRoot.hopProgress = t
                }
            }
        }
    }

    Component.onCompleted: scheduleWait()

    compactRepresentation: CompactView {
        app: plasmoidRoot
    }

    fullRepresentation: FullView {
        app: plasmoidRoot
    }
}
