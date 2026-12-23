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

    // Always render the full bar directly inside the panel
    preferredRepresentation: fullRepresentation
    compactRepresentation: fullRepresentation

    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.minimumWidth: 600
    Layout.preferredWidth: 10000
    Layout.minimumHeight: 30
    Layout.preferredHeight: 30

    // --- Tokyo Night palette ---
    readonly property color hoverBg: "#18ffffff"
    readonly property color fgPrimary: "#c0caf5"
    readonly property color fgSecondary: "#a9b1d6"
    readonly property color fgMuted: "#787c99"
    readonly property color fgDim: "#565f89"
    readonly property color fgDivider: "#2f354d"
    readonly property color accentBlue: "#7aa2f7"
    readonly property color accentCyan: "#7dcfff"
    readonly property color accentPurple: "#bb9af7"
    readonly property color accentGreen: "#9ece6a"
    readonly property color accentAmber: "#e0af68"
    readonly property color accentRed: "#f7768e"
    readonly property color wsActiveBg: "#287aa2f7"

    readonly property string barFont: "JetBrainsMono Nerd Font"
    readonly property int fontSize: 12
    readonly property int iconSize: 13
    readonly property int itemHeight: 22
    readonly property int itemRadius: 6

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
        if (title.length > 34) {
            title = title.substring(0, 33) + "…"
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

    // --- System & MPRIS status state ---
    property int cpuUsage: 0
    property int ramUsage: 0
    property int volumeLevel: 0
    property bool volumeMuted: false
    property string netState: "off"
    property string netLabel: "Disconnected"
    property string btState: "off"
    property int btCount: 0
    property string mediaStatus: ""
    property string mediaText: ""
    property string mediaPlayer: ""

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
                    root.ramUsage = s.ram || 0
                    root.volumeLevel = s.vol || 0
                    root.volumeMuted = !!s.muted
                    root.netState = s.net || "off"
                    root.netLabel = s.netLabel || "Disconnected"
                    root.btState = s.bt || "off"
                    root.btCount = s.btCount || 0
                    root.mediaStatus = s.mediaStatus || ""
                    let mt = s.mediaText || ""
                    root.mediaText = mt.length > 30 ? (mt.substring(0, 29) + "…") : mt
                    root.mediaPlayer = s.mediaPlayer || ""
                } catch (e) {}
            }
            execSource.disconnectSource(source)
        }
    }

    function runCmd(cmd) {
        execSource.connectSource(cmd)
    }

    function runDetached(cmd) {
        runCmd("(" + cmd + ") </dev/null >/dev/null 2>&1 &")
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

    function mediaAction(method) {
        if (!mediaPlayer || !/^[A-Za-z0-9._:-]+$/.test(mediaPlayer)) return
        let safePlayer = "'" + mediaPlayer + "'"
        runCmd("(qdbus-qt6 " + safePlayer + " /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player." + method + " 2>/dev/null || qdbus6 " + safePlayer + " /org/mpris/MediaPlayer2 org.mpris.MediaPlayer2.Player." + method + ") && sleep 0.2 && bash \"" + statusScript + "\"")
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

    // --- Visual Bar (fills full panel width; Panel Colorizer renders outer flush matte bar) ---
    fullRepresentation: Item {
        id: bar
        Layout.fillWidth: true
        Layout.fillHeight: true
        Layout.minimumWidth: 600
        Layout.preferredWidth: 10000
        Layout.minimumHeight: 30
        Layout.preferredHeight: 30

        // === LEFT CLUSTER: Launcher + Workspaces + Active Window ===
        Row {
            id: leftCluster
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // Far-left launcher icon (opens KRunner)
            Rectangle {
                width: 24
                height: root.itemHeight
                radius: root.itemRadius
                color: launchArea.containsMouse ? root.hoverBg : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: ""
                    font.family: root.barFont
                    font.pixelSize: root.iconSize + 1
                    color: root.accentBlue
                }

                MouseArea {
                    id: launchArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.runCmd("qdbus-qt6 org.kde.krunner /App display 2>/dev/null || qdbus6 org.kde.krunner /App display")
                }
            }

            Rectangle {
                width: 1
                height: 12
                anchors.verticalCenter: parent.verticalCenter
                color: root.fgDivider
            }

            // Workspaces
            Row {
                id: wsRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: 2

                Repeater {
                    model: root.desktopCount
                    delegate: Rectangle {
                        id: wsPill
                        width: 22
                        height: root.itemHeight
                        radius: 5
                        readonly property bool isActive: index === root.currentDesktopIndex
                        color: isActive ? root.wsActiveBg : (wsArea.containsMouse ? root.hoverBg : "transparent")

                        Text {
                            anchors.centerIn: parent
                            text: (index + 1).toString()
                            font.family: root.barFont
                            font.pixelSize: root.fontSize
                            font.weight: wsPill.isActive ? Font.Bold : Font.Medium
                            color: wsPill.isActive ? root.accentBlue : (wsArea.containsMouse ? root.fgPrimary : root.fgDim)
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
            }

            Rectangle {
                visible: root.activeWindowTitle.length > 0
                width: 1
                height: 12
                anchors.verticalCenter: parent.verticalCenter
                color: root.fgDivider
            }

            // Subtle active window title
            Item {
                width: titleText.implicitWidth > 0 ? titleText.implicitWidth + 4 : 0
                height: root.itemHeight
                visible: root.activeWindowTitle.length > 0

                Text {
                    id: titleText
                    anchors.left: parent.left
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.activeWindowTitle
                    font.family: root.barFont
                    font.pixelSize: root.fontSize
                    font.weight: Font.Normal
                    color: root.fgMuted
                }
            }
        }

        // === CENTER CLUSTER: True Screen-Centered Clock + Auto-Hiding MPRIS Media ===
        Row {
            id: centerCluster
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            spacing: 10

            // Clean borderless clock (subtle highlight on hover only)
            Rectangle {
                height: root.itemHeight
                width: clockRow.implicitWidth + 14
                radius: root.itemRadius
                color: clockArea.containsMouse ? root.hoverBg : "transparent"

                Row {
                    id: clockRow
                    anchors.centerIn: parent
                    spacing: 7

                    Text {
                        text: root.dateStr
                        font.family: root.barFont
                        font.pixelSize: root.fontSize
                        font.weight: Font.Medium
                        color: root.fgMuted
                    }
                    Text {
                        text: "·"
                        font.family: root.barFont
                        font.pixelSize: root.fontSize
                        color: root.fgDivider
                    }
                    Text {
                        text: root.timeStr
                        font.family: root.barFont
                        font.pixelSize: root.fontSize
                        font.weight: Font.DemiBold
                        color: clockArea.containsMouse ? root.accentBlue : root.fgPrimary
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

            // Live MPRIS Now Playing (auto-hides when nothing playing)
            Rectangle {
                visible: root.mediaText.length > 0
                height: root.itemHeight
                width: visible ? (mediaRow.implicitWidth + 14) : 0
                radius: root.itemRadius
                color: mediaArea.containsMouse ? root.hoverBg : "transparent"

                Row {
                    id: mediaRow
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        text: root.mediaStatus === "Playing" ? "󰎈" : "󰏤"
                        font.family: root.barFont
                        font.pixelSize: root.iconSize
                        color: root.mediaStatus === "Playing" ? root.accentGreen : root.accentAmber
                    }
                    Text {
                        text: root.mediaText
                        font.family: root.barFont
                        font.pixelSize: root.fontSize
                        font.weight: Font.Medium
                        color: root.fgSecondary
                    }
                }

                MouseArea {
                    id: mediaArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        root.mediaAction(mouse.button === Qt.RightButton ? "Next" : "PlayPause")
                    }
                }
            }
        }

        // === RIGHT CLUSTER: Clean Borderless Modules with Whisper-Quiet Hairlines ===
        Row {
            id: rightCluster
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            // CPU + RAM
            Rectangle {
                height: root.itemHeight
                width: statsRow.implicitWidth + 10
                radius: root.itemRadius
                color: statsArea.containsMouse ? root.hoverBg : "transparent"

                Row {
                    id: statsRow
                    anchors.centerIn: parent
                    spacing: 10

                    Row {
                        spacing: 5
                        Text {
                            text: ""
                            font.family: root.barFont
                            font.pixelSize: root.iconSize
                            color: root.accentCyan
                        }
                        Text {
                            text: root.cpuUsage + "%"
                            font.family: root.barFont
                            font.pixelSize: root.fontSize
                            font.weight: Font.Medium
                            color: root.fgSecondary
                        }
                    }

                    Row {
                        spacing: 5
                        Text {
                            text: ""
                            font.family: root.barFont
                            font.pixelSize: root.iconSize
                            color: root.accentAmber
                        }
                        Text {
                            text: root.ramUsage + "%"
                            font.family: root.barFont
                            font.pixelSize: root.fontSize
                            font.weight: Font.Medium
                            color: root.fgSecondary
                        }
                    }
                }

                MouseArea {
                    id: statsArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.runDetached("PATH=\"$HOME/.local/bin:/home/linuxbrew/.linuxbrew/bin:$PATH\"; ghostty -e btop")
                }
            }

            Rectangle {
                width: 1
                height: 12
                anchors.verticalCenter: parent.verticalCenter
                color: root.fgDivider
            }

            // Volume
            Rectangle {
                height: root.itemHeight
                width: volRow.implicitWidth + 10
                radius: root.itemRadius
                color: volArea.containsMouse ? root.hoverBg : "transparent"

                Row {
                    id: volRow
                    anchors.centerIn: parent
                    spacing: 5

                    Text {
                        text: root.volumeMuted ? "󰖁" : (root.volumeLevel < 30 ? "󰕿" : (root.volumeLevel < 70 ? "󰖀" : "󰕾"))
                        font.family: root.barFont
                        font.pixelSize: root.iconSize
                        color: root.volumeMuted ? root.accentRed : root.accentPurple
                    }
                    Text {
                        text: root.volumeMuted ? "muted" : (root.volumeLevel + "%")
                        font.family: root.barFont
                        font.pixelSize: root.fontSize
                        font.weight: Font.Medium
                        color: root.volumeMuted ? root.fgMuted : root.fgSecondary
                    }
                }

                MouseArea {
                    id: volArea
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: function(mouse) {
                        if (mouse.button === Qt.RightButton) {
                            root.runDetached("systemsettings kcm_pulseaudio")
                        } else {
                            root.toggleMute()
                        }
                    }
                    onWheel: function(wheel) {
                        root.adjustVolume(wheel.angleDelta.y > 0 ? "5%+" : "5%-")
                    }
                }
            }

            Rectangle {
                width: 1
                height: 12
                anchors.verticalCenter: parent.verticalCenter
                color: root.fgDivider
            }

            // Network + Bluetooth
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 4

                Rectangle {
                    width: 24
                    height: root.itemHeight
                    radius: root.itemRadius
                    color: netArea.containsMouse ? root.hoverBg : "transparent"

                    Text {
                        anchors.centerIn: parent
                        text: root.netState === "wifi" ? "󰤨" : (root.netState === "eth" ? "󰈀" : "󰤭")
                        font.family: root.barFont
                        font.pixelSize: root.iconSize + 1
                        color: root.netState === "off" ? root.fgDim : root.accentGreen
                    }
                    QQC2.ToolTip.visible: netArea.containsMouse
                    QQC2.ToolTip.text: root.netLabel
                    MouseArea {
                        id: netArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runDetached("systemsettings kcm_networkmanagement")
                    }
                }

                Rectangle {
                    width: btRow.implicitWidth + 10
                    height: root.itemHeight
                    radius: root.itemRadius
                    color: btArea.containsMouse ? root.hoverBg : "transparent"

                    Row {
                        id: btRow
                        anchors.centerIn: parent
                        spacing: 4
                        Text {
                            text: root.btState === "off" ? "󰂲" : (root.btCount > 0 ? "󰂱" : "󰂯")
                            font.family: root.barFont
                            font.pixelSize: root.iconSize + 1
                            color: root.btState === "off" ? root.fgDim : root.accentBlue
                        }
                        Text {
                            visible: root.btCount > 0
                            text: root.btCount.toString()
                            font.family: root.barFont
                            font.pixelSize: root.fontSize
                            font.weight: Font.Medium
                            color: root.fgPrimary
                        }
                    }
                    MouseArea {
                        id: btArea
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runDetached("systemsettings kcm_bluetooth")
                    }
                }
            }

            Rectangle {
                width: 1
                height: 12
                anchors.verticalCenter: parent.verticalCenter
                color: root.fgDivider
            }

            // Power / Session
            Rectangle {
                width: 24
                height: root.itemHeight
                radius: root.itemRadius
                color: pwrArea.containsMouse ? "#24f7768e" : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "󰐥"
                    font.family: root.barFont
                    font.pixelSize: root.iconSize
                    color: pwrArea.containsMouse ? root.accentRed : root.fgDim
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
