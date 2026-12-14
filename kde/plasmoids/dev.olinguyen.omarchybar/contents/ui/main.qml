import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.taskmanager as TaskManager
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    // Always render the full bar directly inside the panel (no popup icon collapse)
    preferredRepresentation: fullRepresentation
    compactRepresentation: fullRepresentation

    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumHeight: 28
    Layout.preferredHeight: 28

    // --- Tokyo Night palette ---
    readonly property color bgColor: "#f01a1b26"
    readonly property color borderColor: "#337aa2f7"
    readonly property color fgPrimary: "#c0caf5"
    readonly property color fgSecondary: "#a9b1d6"
    readonly property color fgMuted: "#565f89"
    readonly property color fgDate: "#787c99"
    readonly property color fgDivider: "#414868"
    readonly property color accent: "#7aa2f7"
    readonly property color urgent: "#f7768e"
    readonly property color hoverBg: "#187aa2f7"
    readonly property string barFont: "JetBrainsMono Nerd Font"
    readonly property int barFontSize: 12

    // --- KWin Virtual Desktops ---
    TaskManager.VirtualDesktopInfo {
        id: virtualDesktopInfo
    }

    readonly property int currentDesktopIndex: {
        let d = virtualDesktopInfo.currentDesktop
        if (typeof d === "string") {
            return Math.max(0, virtualDesktopInfo.desktopIds.indexOf(d))
        }
        return Math.max(0, (d || 1) - 1)
    }

    readonly property int desktopCount: Math.max(1, virtualDesktopInfo.numberOfDesktops || 1)

    // --- Active Window Title ---
    TaskManager.TasksModel {
        id: tasksModel
        filterByVirtualDesktop: true
        virtualDesktop: virtualDesktopInfo.currentDesktop
        groupMode: TaskManager.TasksModel.GroupDisabled
    }

    property string activeWindowTitle: ""

    function updateActiveTitle() {
        let title = ""
        for (let i = 0; i < tasksModel.count; i++) {
            let idx = tasksModel.index(i, 0)
            if (tasksModel.data(idx, TaskManager.AbstractTasksModel.IsActive)) {
                title = tasksModel.data(idx, Qt.DisplayRole) || ""
                break
            }
        }
        if (title.length > 42) {
            title = title.substring(0, 41) + "…"
        }
        activeWindowTitle = title
    }

    Connections {
        target: tasksModel
        function onDataChanged() { root.updateActiveTitle() }
        function onRowsInserted() { root.updateActiveTitle() }
        function onRowsRemoved() { root.updateActiveTitle() }
        function onModelReset() { root.updateActiveTitle() }
    }

    // --- Clock state ---
    property string dateStr: ""
    property string timeStr: ""
    property bool showIsoClock: false

    function updateClock() {
        let now = new Date()
        if (showIsoClock) {
            dateStr = Qt.formatDate(now, "yyyy-MM-dd")
            timeStr = Qt.formatTime(now, "HH:mm:ss")
        } else {
            dateStr = Qt.formatDate(now, "ddd MMM d")
            timeStr = Qt.formatTime(now, "HH:mm")
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.updateClock()
    }

    // --- System status state ---
    property int cpuUsage: 0
    property int volumeLevel: 0
    property bool volumeMuted: false
    property string netState: "off"
    property string netLabel: "Disconnected"
    property string btState: "off"
    property int btCount: 0

    readonly property string statusScript: Qt.resolvedUrl("../scripts/status.sh").toString().replace(/^file:\/\//, "")

    Plasma5Support.DataSource {
        id: execSource
        engine: "executable"
        connectedSources: []
        onNewData: function(source, data) {
            let out = (data["stdout"] || "").trim()
            if (source.indexOf("status.sh") !== -1 && out.length > 0) {
                try {
                    let s = JSON.parse(out)
                    root.cpuUsage = s.cpu || 0
                    root.volumeLevel = s.vol || 0
                    root.volumeMuted = !!s.muted
                    root.netState = s.net || "off"
                    root.netLabel = s.netLabel || "Disconnected"
                    root.btState = s.bt || "off"
                    root.btCount = s.btCount || 0
                } catch (e) {}
            }
            execSource.disconnectSource(source)
        }
    }

    function runCmd(cmd) {
        execSource.connectSource(cmd)
    }

    function refreshStatus() {
        runCmd("bash \"" + statusScript + "\"")
    }

    function switchDesktop(index) {
        let n = index + 1
        runCmd("qdbus-qt6 org.kde.KWin /KWin setCurrentDesktop " + n + " 2>/dev/null || qdbus6 org.kde.KWin /KWin setCurrentDesktop " + n)
    }

    function adjustVolume(delta) {
        runCmd("wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ " + delta + " && bash \"" + statusScript + "\"")
    }

    function toggleMute() {
        runCmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle && bash \"" + statusScript + "\"")
    }

    Timer {
        interval: 2500
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshStatus()
    }

    Component.onCompleted: {
        updateClock()
        updateActiveTitle()
        refreshStatus()
    }

    // --- Visual Bar (transparent so Panel Colorizer renders edge-to-edge blur + hairline) ---
    fullRepresentation: Item {
        id: bar
        anchors.fill: parent

        // === LEFT: Workspaces + Active Window Title ===
        Row {
            id: leftCluster
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            height: parent.height
            spacing: 2

            // Wheel anywhere over workspaces to cycle
            Repeater {
                model: root.desktopCount
                delegate: Item {
                    id: wsItem
                    width: 24
                    height: bar.height
                    readonly property bool isActive: index === root.currentDesktopIndex

                    Rectangle {
                        anchors.fill: parent
                        color: wsArea.containsMouse && !wsItem.isActive ? root.hoverBg : "transparent"
                    }

                    Text {
                        anchors.centerIn: parent
                        text: (index + 1).toString()
                        font.family: root.barFont
                        font.pixelSize: root.barFontSize
                        font.weight: wsItem.isActive ? Font.Bold : Font.Medium
                        color: wsItem.isActive ? root.accent : (wsArea.containsMouse ? root.fgPrimary : root.fgMuted)
                    }

                    Rectangle {
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.bottom: parent.bottom
                        height: 2
                        color: wsItem.isActive ? root.accent : "transparent"
                    }

                    MouseArea {
                        id: wsArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.switchDesktop(index)
                        onWheel: function(wheel) {
                            let next = wheel.angleDelta.y > 0
                                ? (root.currentDesktopIndex - 1 + root.desktopCount) % root.desktopCount
                                : (root.currentDesktopIndex + 1) % root.desktopCount
                            root.switchDesktop(next)
                        }
                    }
                }
            }

            // Subtle active window title
            Item {
                width: titleText.implicitWidth > 0 ? titleText.implicitWidth + 16 : 0
                height: bar.height
                visible: root.activeWindowTitle.length > 0

                Text {
                    id: titleText
                    anchors.left: parent.left
                    anchors.leftMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.activeWindowTitle
                    font.family: root.barFont
                    font.pixelSize: root.barFontSize
                    font.weight: Font.Normal
                    color: root.fgMuted
                }
            }
        }

        // === CENTER: True Geographically Centered Two-Tone Clock ===
        Item {
            id: centerCluster
            anchors.centerIn: parent
            width: clockRow.implicitWidth + 20
            height: bar.height

            Rectangle {
                anchors.fill: parent
                color: clockArea.containsMouse ? root.hoverBg : "transparent"
            }

            Row {
                id: clockRow
                anchors.centerIn: parent
                spacing: 8

                Text {
                    text: root.dateStr
                    font.family: root.barFont
                    font.pixelSize: root.barFontSize
                    font.weight: Font.Medium
                    color: root.fgDate
                }
                Text {
                    text: "·"
                    font.family: root.barFont
                    font.pixelSize: root.barFontSize
                    color: root.fgDivider
                }
                Text {
                    text: root.timeStr
                    font.family: root.barFont
                    font.pixelSize: root.barFontSize
                    font.weight: Font.DemiBold
                    color: clockArea.containsMouse ? root.accent : root.fgPrimary
                }
            }

            MouseArea {
                id: clockArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    root.showIsoClock = !root.showIsoClock
                    root.updateClock()
                }
            }
        }

        // === RIGHT: Uniform Monochrome Nerd Font Status Glyphs ===
        Row {
            id: rightCluster
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            height: bar.height
            spacing: 2

            // CPU
            Item {
                width: cpuText.implicitWidth + 16
                height: bar.height

                Rectangle {
                    anchors.fill: parent
                    color: cpuArea.containsMouse ? root.hoverBg : "transparent"
                }

                Text {
                    id: cpuText
                    anchors.centerIn: parent
                    text: " " + root.cpuUsage + "%"
                    font.family: root.barFont
                    font.pixelSize: root.barFontSize
                    font.weight: Font.Medium
                    color: cpuArea.containsMouse ? root.fgPrimary : root.fgSecondary
                }

                MouseArea {
                    id: cpuArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.runCmd("/home/olinguyen/.local/bin/ghostty -e btop &")
                }
            }

            // Volume
            Item {
                width: volText.implicitWidth + 16
                height: bar.height

                Rectangle {
                    anchors.fill: parent
                    color: volArea.containsMouse ? root.hoverBg : "transparent"
                }

                Text {
                    id: volText
                    anchors.centerIn: parent
                    text: {
                        if (root.volumeMuted) return "󰖁 muted"
                        let icon = root.volumeLevel < 30 ? "󰕿" : (root.volumeLevel < 70 ? "󰖀" : "󰕾")
                        return icon + " " + root.volumeLevel + "%"
                    }
                    font.family: root.barFont
                    font.pixelSize: root.barFontSize
                    font.weight: Font.Medium
                    color: root.volumeMuted ? root.fgMuted : (volArea.containsMouse ? root.fgPrimary : root.fgSecondary)
                }

                MouseArea {
                    id: volArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        if (mouse.button === Qt.RightButton) {
                            root.runCmd("systemsettings kcm_pulseaudio &")
                        } else {
                            root.toggleMute()
                        }
                    }
                    onWheel: function(wheel) {
                        root.adjustVolume(wheel.angleDelta.y > 0 ? "5%+" : "5%-")
                    }
                }
            }

            // Network
            Item {
                width: netText.implicitWidth + 16
                height: bar.height

                Rectangle {
                    anchors.fill: parent
                    color: netArea.containsMouse ? root.hoverBg : "transparent"
                }

                Text {
                    id: netText
                    anchors.centerIn: parent
                    text: root.netState === "wifi" ? "󰤨" : (root.netState === "eth" ? "󰈀" : "󰤭")
                    font.family: root.barFont
                    font.pixelSize: root.barFontSize + 1
                    color: root.netState === "off" ? root.fgMuted : (netArea.containsMouse ? root.fgPrimary : root.fgSecondary)
                }

                QQC2.ToolTip.visible: netArea.containsMouse
                QQC2.ToolTip.text: root.netLabel

                MouseArea {
                    id: netArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.runCmd("systemsettings kcm_networkmanagement &")
                }
            }

            // Bluetooth
            Item {
                width: btText.implicitWidth + 16
                height: bar.height

                Rectangle {
                    anchors.fill: parent
                    color: btArea.containsMouse ? root.hoverBg : "transparent"
                }

                Text {
                    id: btText
                    anchors.centerIn: parent
                    text: root.btState === "off" ? "󰂲" : (root.btCount > 0 ? ("󰂱 " + root.btCount) : "󰂯")
                    font.family: root.barFont
                    font.pixelSize: root.barFontSize + 1
                    color: root.btState === "off" ? root.fgMuted : (root.btCount > 0 ? root.accent : (btArea.containsMouse ? root.fgPrimary : root.fgSecondary))
                }

                MouseArea {
                    id: btArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.runCmd("systemsettings kcm_bluetooth &")
                }
            }

            // Power / Session menu
            Item {
                width: pwrText.implicitWidth + 14
                height: bar.height

                Rectangle {
                    anchors.fill: parent
                    color: pwrArea.containsMouse ? "#20f7768e" : "transparent"
                }

                Text {
                    id: pwrText
                    anchors.centerIn: parent
                    text: "󰐥"
                    font.family: root.barFont
                    font.pixelSize: root.barFontSize + 1
                    color: pwrArea.containsMouse ? root.urgent : root.fgMuted
                }

                MouseArea {
                    id: pwrArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.runCmd("qdbus-qt6 org.kde.LogoutPrompt /LogoutPrompt promptAll 2>/dev/null || qdbus6 org.kde.LogoutPrompt /LogoutPrompt promptAll")
                }
            }
        }
    }
}
