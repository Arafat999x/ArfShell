import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

PanelWindow {
    id: panel

    property bool open: false
    property bool pillHovered: false
    property bool cardHovered: false
    property string view: "main"
    property int volumePercent: 50
    property int micPercent: 100
    property int brightnessPercent: 100
    property bool muted: false
    property bool micMuted: false
    property bool dnd: false
    signal dndToggled()
    property bool wifiEnabled: true
    property bool netConnected: false
    property string netType: "NONE"
    property string netName: "Offline"
    property bool btAvailable: false
    property bool btEnabled: false
    property string btController: "Bluetooth"
    property int btConnectedCount: 0
    property bool btScanning: false
    property var btPairedDevices: []
    property var btAvailableDevices: []
    property var _btTmpPaired: []
    property var _btTmpAvail: []
    property string btStatusMsg: ""
    property bool btStatusError: false
    property var pendingLaunchCmd: []
    property int cpuPercent: 0
    property int ramPercent: 0
    property string ramText: "0 / 0G"
    property string uptimeText: "0m"
    property real prevCpuTotal: 0
    property real prevCpuIdle: 0

    visible: open || card.opacity > 0.01

    anchors {
        top: Settings.barEdge !== "bottom"
        bottom: Settings.barEdge === "bottom"
        left: Settings.barEdge === "left"
        right: Settings.barEdge !== "left"
    }

    margins {
        top: Settings.barEdge === "top" ? 42 : 12
        bottom: Settings.barEdge === "bottom" ? 42 : 12
        left: Settings.barEdge === "left" ? 46 : 12
        right: Settings.barEdge === "right" ? 46 : 12
    }

    implicitWidth: 364
    implicitHeight: card.implicitHeight + 16
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: (panel.open && panel.view === "network" && netPage.pendingSsid !== "")
                                 ? WlrKeyboardFocus.OnDemand
                                 : WlrKeyboardFocus.None

    PanelWindow {
        id: backdrop
        visible: panel.open
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        margins {
            top: Settings.barEdge === "top" ? 36 : 0
            bottom: Settings.barEdge === "bottom" ? 36 : 0
            left: Settings.barEdge === "left" ? 40 : 0
            right: Settings.barEdge === "right" ? 40 : 0
        }
        color: "transparent"
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            onClicked: panel.open = false
        }
    }

    function syncHoverState() {
        if (pillHovered || cardHovered) {
            hideTimer.stop()
            open = true
        } else {
            hideTimer.restart()
        }
    }

    Timer {
        id: hideTimer
        interval: 250
        onTriggered: {
            if (!panel.pillHovered && !panel.cardHovered && !(panel.view === "network" && netPage.pendingSsid !== "")) {
                panel.open = false
            }
        }
    }

    Timer {
        id: launchTimer
        interval: 210
        repeat: false
        onTriggered: {
            if (panel.pendingLaunchCmd.length > 0) {
                const cmd = panel.pendingLaunchCmd
                panel.pendingLaunchCmd = []
                Quickshell.execDetached(cmd)
            }
        }
    }

    function launchAfterClose(cmd) {
        panel.pendingLaunchCmd = cmd
        panel.open = false
        launchTimer.restart()
    }

    function showBtStatus(msg, isErr) {
        panel.btStatusMsg = msg
        panel.btStatusError = !!isErr
        btStatusClearTimer.restart()
    }

    function refreshBt() {
        if (btProc.running) return
        panel._btTmpPaired = []
        panel._btTmpAvail = []
        btProc.running = true
    }

    function runBtAction(cmdArgs, okMsg) {
        if (btActionProc.running) return
        btActionProc.okMsg = okMsg
        btActionProc.errBuf = ""
        btActionProc.command = cmdArgs
        btActionProc.running = true
    }

    function startBtScan() {
        if (!panel.btAvailable || !panel.btEnabled || btScanProc.running) return
        panel.btScanning = true
        panel.showBtStatus("Scanning for devices...", false)
        btScanProc.running = true
    }

    Timer {
        id: btStatusClearTimer
        interval: 2800
        repeat: false
        onTriggered: panel.btStatusMsg = ""
    }

    Timer {
        id: btRefreshDelay
        interval: 600
        repeat: false
        onTriggered: panel.refreshBt()
    }

    Timer {
        id: btRefreshTimer
        interval: 2500
        running: panel.open && panel.view === "bluetooth"
        repeat: true
        onTriggered: panel.refreshBt()
    }

    Process {
        id: btActionProc
        property string okMsg: ""
        property string errBuf: ""
        stderr: SplitParser {
            onRead: line => {
                if (line.trim().length > 0) btActionProc.errBuf = line.trim()
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                if (btActionProc.okMsg !== "") panel.showBtStatus(btActionProc.okMsg, false)
            } else {
                panel.showBtStatus(btActionProc.errBuf !== "" ? btActionProc.errBuf : "Bluetooth action failed", true)
            }
            btRefreshDelay.restart()
        }
    }

    Process {
        id: btScanProc
        command: ["bluetoothctl", "--timeout", "6", "scan", "on"]
        onExited: {
            panel.btScanning = false
            panel.refreshBt()
        }
    }

    Process {
        id: btProc
        running: false
        command: [
            "sh", "-c",
            "bthw=0; ls /sys/class/bluetooth/* >/dev/null 2>&1 && bthw=1; " +
            "bton=0; ctrl='Bluetooth'; " +
            "if [ \"$bthw\" = \"1\" ] && pgrep -x bluetoothd >/dev/null 2>&1; then " +
            "  info=$(bluetoothctl show 2>/dev/null); " +
            "  cname=$(echo \"$info\" | awk -F': ' '/Name:/{print $2; exit}'); " +
            "  [ -n \"$cname\" ] && ctrl=\"$cname\"; " +
            "  echo \"$info\" | grep -q 'Powered: yes' && bton=1; " +
            "fi; " +
            "printf 'INFO|%s|%s|%s\\n' \"$bthw\" \"$bton\" \"$ctrl\"; " +
            "if [ \"$bton\" = \"1\" ]; then " +
            "  connected=$(bluetoothctl devices Connected 2>/dev/null | awk '{print $2}'); " +
            "  paired=$(bluetoothctl devices Paired 2>/dev/null | awk '{print $2}'); " +
            "  [ -z \"$paired\" ] && paired=$(bluetoothctl paired-devices 2>/dev/null | awk '{print $2}'); " +
            "  bluetoothctl devices 2>/dev/null | while read -r _ mac name; do " +
            "    [ -z \"$mac\" ] && continue; " +
            "    is_p=0; echo \"$paired\" | grep -qx \"$mac\" && is_p=1; " +
            "    is_c=0; echo \"$connected\" | grep -qx \"$mac\" && is_c=1; " +
            "    printf 'DEV|%s|%s|%s|%s\\n' \"$mac\" \"$is_p\" \"$is_c\" \"${name:-$mac}\"; " +
            "  done; " +
            "fi"
        ]
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim().split("|")
                if (p[0] === "INFO" && p.length >= 4) {
                    panel.btAvailable = p[1] === "1"
                    panel.btEnabled = p[2] === "1"
                    panel.btController = p.slice(3).join("|") || "Bluetooth"
                } else if (p[0] === "DEV" && p.length >= 5) {
                    const dev = {
                        mac: p[1],
                        paired: p[2] === "1",
                        connected: p[3] === "1",
                        name: p.slice(4).join("|") || p[1]
                    }
                    if (dev.paired || dev.connected) {
                        panel._btTmpPaired.push(dev)
                    } else {
                        panel._btTmpAvail.push(dev)
                    }
                }
            }
        }
        onExited: {
            const pairedList = panel._btTmpPaired.slice()
            pairedList.sort((a, b) => (b.connected ? 1 : 0) - (a.connected ? 1 : 0))
            panel.btPairedDevices = pairedList
            panel.btAvailableDevices = panel._btTmpAvail.slice()
            let cCount = 0
            for (let i = 0; i < pairedList.length; i++) {
                if (pairedList[i].connected) cCount++
            }
            panel.btConnectedCount = cCount
        }
    }

    Process {
        id: syncProc
        running: false
        command: [
            "sh", "-c",
            "vol=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null); " +
            "mute=0; echo \"$vol\" | grep -q MUTED && mute=1; " +
            "pct=$(echo \"$vol\" | awk '{printf \"%d\", $2 * 100}'); " +
            "micv=$(wpctl get-volume @DEFAULT_AUDIO_SOURCE@ 2>/dev/null); " +
            "micmute=0; echo \"$micv\" | grep -q MUTED && micmute=1; " +
            "micpct=$(echo \"$micv\" | awk '{printf \"%d\", $2 * 100}'); " +
            "wifi=$(nmcli radio wifi 2>/dev/null | grep -qi enabled && echo 1 || echo 0); " +
            "netline=$(nmcli -t -f TYPE,STATE,CONNECTION dev 2>/dev/null | awk -F: '$2==\"connected\" && $1!=\"loopback\"{print $1\"|\"$3; exit}'); " +
            "ntype=$(echo \"$netline\" | cut -d'|' -f1); " +
            "nname=$(echo \"$netline\" | cut -d'|' -f2); " +
            "bthw=0; ls /sys/class/bluetooth/* >/dev/null 2>&1 && bthw=1; " +
            "bton=0; if [ \"$bthw\" = \"1\" ] && pgrep -x bluetoothd >/dev/null 2>&1; then bluetoothctl show 2>/dev/null | grep -q 'Powered: yes' && bton=1; fi; " +
            "dnd_av=0; dnd_on=0; " +
            "if command -v dunstctl >/dev/null 2>&1 && pgrep -x dunst >/dev/null 2>&1; then dnd_av=1; [ \"$(dunstctl is-paused 2>/dev/null)\" = \"true\" ] && dnd_on=1; " +
            "elif command -v makoctl >/dev/null 2>&1 && pgrep -x mako >/dev/null 2>&1; then dnd_av=1; makoctl mode 2>/dev/null | grep -q 'do-not-disturb' && dnd_on=1; " +
            "elif command -v swaync-client >/dev/null 2>&1 && pgrep -x swaync >/dev/null 2>&1; then dnd_av=1; [ \"$(swaync-client -D 2>/dev/null)\" = \"true\" ] && dnd_on=1; fi; " +
            "cpu=$(awk '/^cpu /{tot=0; for(i=2;i<=NF;i++) tot+=$i; idle=$5+$6; printf \"%s:%s\", tot, idle}' /proc/stat); " +
            "ram=$(awk '/MemTotal/{t=$2} /MemAvailable/{a=$2} END{u=t-a; p=(t>0)?int(u*100/t):0; printf \"%d:%.1f/%.1fG\", p, u/1048576, t/1048576}' /proc/meminfo); " +
            "up=$(awk '{s=int($1); d=int(s/86400); h=int((s%86400)/3600); m=int((s%3600)/60); if(d>0) printf \"%dd %dh\", d, h; else if(h>0) printf \"%dh %dm\", h, m; else printf \"%dm\", m}' /proc/uptime); " +
            "bri=$(hyprctl hyprsunset gamma 2>/dev/null | awk '/^[0-9]+(\\.[0-9]+)?$/{printf \"%d\", $1; exit}'); " +
            "printf '%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\\n' " +
            "\"${pct:-0}\" \"$mute\" \"${micpct:-0}\" \"$micmute\" \"$wifi\" \"${ntype:-NONE}\" \"${nname:-Offline}\" \"$bthw\" \"$bton\" \"$dnd_av\" \"$dnd_on\" \"$cpu\" \"$ram\" \"$up\" \"${bri:-}\""
        ]
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim().split("|")
                if (p.length >= 14) {
                    panel.volumePercent = Math.max(0, Math.min(100, Number(p[0]) || 0))
                    panel.muted = p[1] === "1"
                    panel.micPercent = Math.max(0, Math.min(100, Number(p[2]) || 0))
                    panel.micMuted = p[3] === "1"
                    panel.wifiEnabled = p[4] === "1"
                    panel.netType = (p[5] || "NONE").toUpperCase()
                    panel.netConnected = panel.netType !== "NONE"
                    panel.netName = p[6] || "Offline"
                    panel.btAvailable = p[7] === "1"
                    panel.btEnabled = p[8] === "1"

                    const cpuParts = (p[11] || "").split(":")
                    if (cpuParts.length === 2) {
                        const tot = Number(cpuParts[0]) || 0
                        const idle = Number(cpuParts[1]) || 0
                        if (panel.prevCpuTotal > 0 && tot > panel.prevCpuTotal) {
                            const dt = tot - panel.prevCpuTotal
                            const di = idle - panel.prevCpuIdle
                            panel.cpuPercent = Math.max(0, Math.min(100, Math.round((1 - di / dt) * 100)))
                        }
                        panel.prevCpuTotal = tot
                        panel.prevCpuIdle = idle
                    }

                    const ramParts = (p[12] || "").split(":")
                    if (ramParts.length === 2) {
                        panel.ramPercent = Math.max(0, Math.min(100, Number(ramParts[0]) || 0))
                        panel.ramText = ramParts[1]
                    }

                    panel.uptimeText = p[13] || "0m"

                    if (p.length >= 15 && p[14] !== "" && !briSliderMa.pressed) {
                        const b = Number(p[14])
                        if (!isNaN(b) && b > 0) {
                            panel.brightnessPercent = Math.max(15, Math.min(100, Math.round(b)))
                        }
                    }
                }
            }
        }
    }

    Timer {
        interval: 2000
        running: panel.open && panel.view === "main"
        repeat: true
        onTriggered: {
            if (!syncProc.running) syncProc.running = true
        }
    }

    onOpenChanged: {
        hideTimer.stop()
        if (open) {
            launchTimer.stop()
            panel.pendingLaunchCmd = []
            if (!syncProc.running) syncProc.running = true
        } else {
            panel.view = "main"
            panel.btStatusMsg = ""
        }
    }

    onViewChanged: {
        if (view === "bluetooth") {
            panel.refreshBt()
        }
    }

    function setVolume(ratio) {
        const clamped = Math.round(Math.max(0, Math.min(1, ratio)) * 100)
        panel.volumePercent = clamped
        if (panel.muted && clamped > 0) {
            panel.muted = false
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0"])
        }
        Quickshell.execDetached(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SINK@", (clamped / 100).toFixed(2)])
    }

    function setMicVolume(ratio) {
        const clamped = Math.round(Math.max(0, Math.min(1, ratio)) * 100)
        panel.micPercent = clamped
        if (panel.micMuted && clamped > 0) {
            panel.micMuted = false
            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "0"])
        }
        Quickshell.execDetached(["wpctl", "set-volume", "-l", "1.0", "@DEFAULT_AUDIO_SOURCE@", (clamped / 100).toFixed(2)])
    }

    function setBrightness(ratio) {
        const clamped = Math.round(Math.max(15, Math.min(100, ratio * 100)))
        panel.brightnessPercent = clamped
        Quickshell.execDetached([
            "sh", "-c",
            "pgrep -x hyprsunset >/dev/null 2>&1 || (hyprsunset >/dev/null 2>&1 & sleep 0.2); hyprctl hyprsunset gamma " + clamped
        ])
    }

    function toggleDnd() {
        panel.dndToggled()
    }

    Rectangle {
        id: card
        x: 8
        y: panel.open ? 6 : -6
        width: parent.width - 16
        implicitHeight: (panel.view === "network"
                         ? netPage.implicitHeight
                         : (panel.view === "bluetooth"
                            ? btPage.implicitHeight
                            : layout.implicitHeight)) + 36
        radius: 26
        color: Qt.alpha(Colors.bg, 0.95)
        border.color: Qt.alpha(Colors.fg, 0.20)
        border.width: 1
        opacity: panel.open ? 1 : 0
        scale: panel.open ? 1 : 0.96
        transformOrigin: Item.TopRight
        clip: true

        HoverHandler {
            onHoveredChanged: {
                panel.cardHovered = hovered
                panel.syncHoverState()
            }
        }

        Behavior on opacity { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
        Behavior on y { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        Behavior on implicitHeight { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

        // Subtle warm glow wash along the top edge
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 90
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.alpha(Colors.primary, 0.12) }
                GradientStop { position: 1.0; color: Qt.alpha(Colors.bg, 0.0) }
            }
        }

        ColumnLayout {
            id: layout
            visible: panel.view === "main"
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 18
            }
            spacing: 14

            // --- Header ---
            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    width: 34
                    height: 34
                    radius: 17
                    color: Qt.alpha(Colors.primaryContainer, 0.70)
                    border.color: Qt.alpha(Colors.primary, 0.33)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: "\uf1de"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: Colors.primary
                        font.pixelSize: 15
                    }
                }

                ColumnLayout {
                    spacing: 1
                    Layout.fillWidth: true

                    Text {
                        text: "Control Center"
                        color: Colors.fg
                        font.pixelSize: 14
                        font.bold: true
                    }

                    Text {
                        text: panel.netConnected
                              ? ((panel.netType === "ETHERNET" ? "Ethernet" : "Wi-Fi") + " · " + panel.netName)
                              : (panel.wifiEnabled ? "Wi-Fi enabled · Offline" : "Offline")
                        color: Qt.alpha(Colors.fg, 0.65)
                        font.pixelSize: 10
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }
                }

                Rectangle {
                    width: 28
                    height: 28
                    radius: 14
                    color: closeMa.containsMouse ? Qt.alpha(Colors.urgent, 0.20) : Colors.bgAlt
                    border.color: closeMa.containsMouse ? Qt.alpha(Colors.urgent, 0.40) : Qt.alpha(Colors.fg, 0.12)
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: 130 } }

                    Text {
                        anchors.centerIn: parent
                        text: "\uf00d"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: closeMa.containsMouse ? Colors.urgent : Qt.alpha(Colors.fg, 0.85)
                        font.pixelSize: 11
                    }

                    MouseArea {
                        id: closeMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.open = false
                    }
                }
            }

            // --- 2x2 Quick Toggle Cards ---
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 10
                rowSpacing: 10

                // Network / Wi-Fi Card
                Rectangle {
                    property bool active: panel.netConnected || panel.wifiEnabled
                    Layout.fillWidth: true
                    height: 58
                    radius: active ? 16 : 22
                    color: active ? (netMa.containsMouse ? Qt.alpha(Colors.primaryContainer, 0.90) : Qt.alpha(Colors.primaryContainer, 0.70)) : (netMa.containsMouse ? Qt.alpha(Colors.bgAlt, 0.95) : Colors.bgAlt)
                    border.color: active ? Qt.alpha(Colors.primary, 0.47) : Qt.alpha(Colors.fg, 0.14)
                    border.width: 1

                    Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Rectangle {
                            width: 32
                            height: 32
                            radius: 16
                            color: parent.parent.active ? Colors.primary : Qt.alpha(Colors.fg, 0.14)

                            Text {
                                anchors.centerIn: parent
                                text: panel.netType === "ETHERNET" ? "\uf0e8" : "\uf1eb"
                                font.family: "MesloLGLDZ Nerd Font"
                                color: parent.parent.parent.active ? Colors.bg : Qt.alpha(Colors.fg, 0.72)
                                font.pixelSize: 13
                            }
                        }

                        ColumnLayout {
                            spacing: 1
                            Layout.fillWidth: true

                            Text {
                                text: panel.netType === "ETHERNET" ? "Ethernet" : "Wi-Fi"
                                color: Colors.fg
                                font.pixelSize: 12
                                font.bold: true
                            }
                            Text {
                                text: panel.netConnected ? "Connected" : (panel.wifiEnabled ? "On" : "Off")
                                color: parent.parent.parent.active ? Colors.primary : Qt.alpha(Colors.fg, 0.55)
                                font.pixelSize: 10
                            }
                        }
                    }

                    MouseArea {
                        id: netMa
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton && panel.netType !== "ETHERNET") {
                                panel.wifiEnabled = !panel.wifiEnabled
                                Quickshell.execDetached(["nmcli", "radio", "wifi", panel.wifiEnabled ? "on" : "off"])
                            } else {
                                panel.view = "network"
                            }
                        }
                    }
                }

                // Bluetooth Card
                Rectangle {
                    property bool active: panel.btAvailable && panel.btEnabled
                    Layout.fillWidth: true
                    height: 58
                    radius: active ? 16 : 22
                    color: active ? (btMa.containsMouse ? Qt.alpha(Colors.primaryContainer, 0.90) : Qt.alpha(Colors.primaryContainer, 0.70)) : (btMa.containsMouse ? Qt.alpha(Colors.bgAlt, 0.95) : Colors.bgAlt)
                    border.color: active ? Qt.alpha(Colors.primary, 0.47) : Qt.alpha(Colors.fg, 0.14)
                    border.width: 1
                    opacity: panel.btAvailable ? 1.0 : 0.65

                    Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Rectangle {
                            width: 32
                            height: 32
                            radius: 16
                            color: parent.parent.active ? Colors.primary : Qt.alpha(Colors.fg, 0.14)

                            Text {
                                anchors.centerIn: parent
                                text: "\uf293"
                                font.family: "MesloLGLDZ Nerd Font"
                                color: parent.parent.parent.active ? Colors.bg : Qt.alpha(Colors.fg, 0.72)
                                font.pixelSize: 13
                            }
                        }

                        ColumnLayout {
                            spacing: 1
                            Layout.fillWidth: true

                            Text {
                                text: "Bluetooth"
                                color: Colors.fg
                                font.pixelSize: 12
                                font.bold: true
                            }
                            Text {
                                text: !panel.btAvailable ? "No adapter" : (panel.btEnabled ? "On" : "Off")
                                color: parent.parent.parent.active ? Colors.primary : Qt.alpha(Colors.fg, 0.55)
                                font.pixelSize: 10
                            }
                        }
                    }

                    MouseArea {
                        id: btMa
                        anchors.fill: parent
                        hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        cursorShape: Qt.PointingHandCursor
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton && panel.btAvailable) {
                                panel.btEnabled = !panel.btEnabled
                                Quickshell.execDetached(["bluetoothctl", "power", panel.btEnabled ? "on" : "off"])
                            } else {
                                panel.view = "bluetooth"
                            }
                        }
                    }
                }

                // Microphone Card
                Rectangle {
                    property bool active: !panel.micMuted
                    Layout.fillWidth: true
                    height: 58
                    radius: active ? 16 : 22
                    color: active ? (micMa.containsMouse ? Qt.alpha(Colors.primaryContainer, 0.90) : Qt.alpha(Colors.primaryContainer, 0.70)) : (micMa.containsMouse ? Qt.alpha(Colors.urgent, 0.20) : Qt.alpha(Colors.urgent, 0.14))
                    border.color: active ? Qt.alpha(Colors.primary, 0.40) : Qt.alpha(Colors.urgent, 0.40)
                    border.width: 1

                    Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Rectangle {
                            width: 32
                            height: 32
                            radius: 16
                            color: parent.parent.active ? Colors.primary : Colors.urgent

                            Text {
                                anchors.centerIn: parent
                                text: panel.micMuted ? "\uf131" : "\uf130"
                                font.family: "MesloLGLDZ Nerd Font"
                                color: Colors.bg
                                font.pixelSize: 13
                            }
                        }

                        ColumnLayout {
                            spacing: 1
                            Layout.fillWidth: true

                            Text {
                                text: "Microphone"
                                color: Colors.fg
                                font.pixelSize: 12
                                font.bold: true
                            }
                            Text {
                                text: panel.micMuted ? "Muted" : "Live"
                                color: parent.parent.parent.active ? Colors.primary : Colors.urgent
                                font.pixelSize: 10
                            }
                        }
                    }

                    MouseArea {
                        id: micMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            panel.micMuted = !panel.micMuted
                            Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"])
                        }
                    }
                }

                // Do Not Disturb Card
                Rectangle {
                    property bool active: panel.dnd
                    Layout.fillWidth: true
                    height: 58
                    radius: active ? 16 : 22
                    color: active ? (dndMa.containsMouse ? Qt.alpha(Colors.primaryContainer, 0.90) : Qt.alpha(Colors.primaryContainer, 0.70)) : (dndMa.containsMouse ? Qt.alpha(Colors.bgAlt, 0.95) : Colors.bgAlt)
                    border.color: active ? Qt.alpha(Colors.primary, 0.47) : Qt.alpha(Colors.fg, 0.14)
                    border.width: 1

                    Behavior on radius { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 140 } }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 12
                        spacing: 10

                        Rectangle {
                            width: 32
                            height: 32
                            radius: 16
                            color: parent.parent.active ? Colors.primary : Qt.alpha(Colors.fg, 0.14)

                            Text {
                                anchors.centerIn: parent
                                text: panel.dnd ? "\uf1f6" : "\uf0f3"
                                font.family: "MesloLGLDZ Nerd Font"
                                color: parent.parent.parent.active ? Colors.bg : Qt.alpha(Colors.fg, 0.72)
                                font.pixelSize: 13
                            }
                        }

                        ColumnLayout {
                            spacing: 1
                            Layout.fillWidth: true

                            Text {
                                text: "Quiet"
                                color: Colors.fg
                                font.pixelSize: 12
                                font.bold: true
                            }
                            Text {
                                text: panel.dnd ? "DND On" : "Alerts On"
                                color: parent.parent.parent.active ? Colors.primary : Qt.alpha(Colors.fg, 0.55)
                                font.pixelSize: 10
                            }
                        }
                    }

                    MouseArea {
                        id: dndMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.toggleDnd()
                    }
                }
            }

            // --- Sliders Section ---
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 8

                // Output Volume Slider
                Rectangle {
                    Layout.fillWidth: true
                    height: 44
                    radius: 22
                    color: Colors.bgAlt
                    border.color: panel.muted ? Qt.alpha(Colors.urgent, 0.33) : Qt.alpha(Colors.primary, 0.16)
                    border.width: 1
                    clip: true

                    Rectangle {
                        width: parent.width * ((panel.muted ? 0 : panel.volumePercent) / 100)
                        height: parent.height
                        radius: 22
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: panel.muted ? Qt.alpha(Colors.urgent, 0.33) : Qt.alpha(Colors.primary, 0.35) }
                            GradientStop { position: 1.0; color: panel.muted ? Qt.alpha(Colors.urgent, 0.16) : Qt.alpha(Colors.primaryContainer, 0.55) }
                        }
                        Behavior on width { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 7
                        anchors.rightMargin: 14
                        spacing: 10

                        Rectangle {
                            width: 30
                            height: 30
                            radius: 15
                            color: panel.muted ? Colors.urgent : Colors.primary

                            Text {
                                anchors.centerIn: parent
                                text: panel.muted ? "\uf026" : (panel.volumePercent < 40 ? "\uf027" : "\uf028")
                                font.family: "MesloLGLDZ Nerd Font"
                                color: Colors.bg
                                font.pixelSize: 13
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    panel.muted = !panel.muted
                                    Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "toggle"])
                                }
                            }
                        }

                        Text {
                            text: "Volume"
                            color: Colors.fg
                            font.pixelSize: 12
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        Text {
                            text: panel.muted ? "MUTED" : (panel.volumePercent + "%")
                            color: panel.muted ? Colors.urgent : Colors.fg
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.leftMargin: 42
                        cursorShape: Qt.PointingHandCursor
                        onPressed: mouse => panel.setVolume(mouse.x / width)
                        onPositionChanged: mouse => { if (pressed) panel.setVolume(mouse.x / width) }
                        onWheel: wheel => panel.setVolume((panel.volumePercent + (wheel.angleDelta.y > 0 ? 5 : -5)) / 100)
                    }
                }

                // Mic Input Slider
                Rectangle {
                    Layout.fillWidth: true
                    height: 44
                    radius: 22
                    color: Colors.bgAlt
                    border.color: panel.micMuted ? Qt.alpha(Colors.urgent, 0.33) : Qt.alpha(Colors.primary, 0.16)
                    border.width: 1
                    clip: true

                    Rectangle {
                        width: parent.width * ((panel.micMuted ? 0 : panel.micPercent) / 100)
                        height: parent.height
                        radius: 22
                        color: panel.micMuted ? Qt.alpha(Colors.urgent, 0.27) : Qt.alpha(Colors.primaryContainer, 0.65)
                        Behavior on width { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 7
                        anchors.rightMargin: 14
                        spacing: 10

                        Rectangle {
                            width: 30
                            height: 30
                            radius: 15
                            color: panel.micMuted ? Colors.urgent : Colors.primary

                            Text {
                                anchors.centerIn: parent
                                text: panel.micMuted ? "\uf131" : "\uf130"
                                font.family: "MesloLGLDZ Nerd Font"
                                color: Colors.bg
                                font.pixelSize: 13
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    panel.micMuted = !panel.micMuted
                                    Quickshell.execDetached(["wpctl", "set-mute", "@DEFAULT_AUDIO_SOURCE@", "toggle"])
                                }
                            }
                        }

                        Text {
                            text: "Mic Input"
                            color: Colors.fg
                            font.pixelSize: 12
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        Text {
                            text: panel.micMuted ? "MUTED" : (panel.micPercent + "%")
                            color: panel.micMuted ? Colors.urgent : Colors.primary
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        anchors.leftMargin: 42
                        cursorShape: Qt.PointingHandCursor
                        onPressed: mouse => panel.setMicVolume(mouse.x / width)
                        onPositionChanged: mouse => { if (pressed) panel.setMicVolume(mouse.x / width) }
                        onWheel: wheel => panel.setMicVolume((panel.micPercent + (wheel.angleDelta.y > 0 ? 5 : -5)) / 100)
                    }
                }

                // Brightness Slider (hyprsunset gamma, clamped 15%..100%)
                Rectangle {
                    Layout.fillWidth: true
                    height: 44
                    radius: 22
                    color: Colors.bgAlt
                    border.color: Qt.alpha(Colors.primary, 0.16)
                    border.width: 1
                    clip: true

                    Rectangle {
                        width: parent.width * (panel.brightnessPercent / 100)
                        height: parent.height
                        radius: 22
                        gradient: Gradient {
                            orientation: Gradient.Horizontal
                            GradientStop { position: 0.0; color: Qt.alpha(Colors.primary, 0.35) }
                            GradientStop { position: 1.0; color: Qt.alpha(Colors.primaryContainer, 0.55) }
                        }
                        Behavior on width { NumberAnimation { duration: 80; easing.type: Easing.OutCubic } }
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 7
                        anchors.rightMargin: 14
                        spacing: 10

                        Rectangle {
                            width: 30
                            height: 30
                            radius: 15
                            color: Colors.primary

                            Text {
                                anchors.centerIn: parent
                                text: "\uf185"
                                font.family: "MesloLGLDZ Nerd Font"
                                color: Colors.bg
                                font.pixelSize: 13
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panel.setBrightness(panel.brightnessPercent < 100 ? 1.0 : 0.5)
                            }
                        }

                        Text {
                            text: "Brightness"
                            color: Colors.fg
                            font.pixelSize: 12
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        Text {
                            text: panel.brightnessPercent + "%"
                            color: Colors.fg
                            font.pixelSize: 11
                            font.bold: true
                        }
                    }

                    MouseArea {
                        id: briSliderMa
                        anchors.fill: parent
                        anchors.leftMargin: 42
                        cursorShape: Qt.PointingHandCursor
                        onPressed: mouse => panel.setBrightness(mouse.x / width)
                        onPositionChanged: mouse => { if (pressed) panel.setBrightness(mouse.x / width) }
                        onWheel: wheel => panel.setBrightness((panel.brightnessPercent + (wheel.angleDelta.y > 0 ? 5 : -5)) / 100)
                    }
                }

                // Quick Capture & Picker Pill Row (replaces Warmth slider)
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8

                    Repeater {
                        model: [
                            { label: "Area",   icon: "\uf0c4", accent: Colors.primary, cmd: ["sh", "-c", "mkdir -p \"$HOME/Pictures/Screenshots\" && hyprshot -m region --freeze -o \"$HOME/Pictures/Screenshots\""] },
                            { label: "Screen", icon: "\uf030", accent: Colors.primary, cmd: ["sh", "-c", "mkdir -p \"$HOME/Pictures/Screenshots\" && hyprshot -m output --freeze -o \"$HOME/Pictures/Screenshots\""] },
                            { label: "Picker", icon: "\uf1fb", accent: Colors.primary, cmd: ["hyprpicker", "-a"] }
                        ]

                        Rectangle {
                            Layout.fillWidth: true
                            height: 40
                            radius: 20
                            color: qaMa.containsMouse
                                   ? Qt.alpha(Colors.primaryContainer, 0.85)
                                   : Colors.bgAlt
                            border.color: qaMa.containsMouse
                                          ? Qt.alpha(modelData.accent, 0.65)
                                          : Qt.alpha(Colors.fg, 0.14)
                            border.width: 1

                            Behavior on color { ColorAnimation { duration: 130 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

                            Row {
                                anchors.centerIn: parent
                                spacing: 7

                                Rectangle {
                                    width: 24
                                    height: 24
                                    radius: 12
                                    color: qaMa.containsMouse
                                           ? modelData.accent
                                           : Qt.alpha(modelData.accent, 0.20)
                                    anchors.verticalCenter: parent.verticalCenter

                                    Text {
                                        anchors.centerIn: parent
                                        text: modelData.icon
                                        font.family: "MesloLGLDZ Nerd Font"
                                        color: qaMa.containsMouse ? Colors.bg : modelData.accent
                                        font.pixelSize: 11
                                    }
                                }

                                Text {
                                    text: modelData.label
                                    color: qaMa.containsMouse ? Colors.fg : Qt.alpha(Colors.fg, 0.85)
                                    font.pixelSize: 11
                                    font.bold: true
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }

                            MouseArea {
                                id: qaMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: panel.launchAfterClose(modelData.cmd)
                            }
                        }
                    }
                }
            }

            // --- System Stats Strip ---
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    Layout.fillWidth: true
                    height: 50
                    radius: 14
                    color: Colors.bgAlt
                    border.color: Qt.alpha(Colors.fg, 0.11)
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "\uf2db"
                                font.family: "MesloLGLDZ Nerd Font"
                                color: Colors.primary
                                font.pixelSize: 11
                            }
                            Text {
                                text: "CPU"
                                color: Qt.alpha(Colors.fg, 0.65)
                                font.pixelSize: 9
                                font.bold: true
                                Layout.fillWidth: true
                            }
                            Text {
                                text: panel.cpuPercent + "%"
                                color: Colors.fg
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 4
                            radius: 2
                            color: Qt.alpha(Colors.fg, 0.14)

                            Rectangle {
                                width: parent.width * (panel.cpuPercent / 100)
                                height: parent.height
                                radius: 2
                                color: panel.cpuPercent > 80 ? Colors.urgent : Colors.primary
                                Behavior on width { NumberAnimation { duration: 220 } }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 50
                    radius: 14
                    color: Colors.bgAlt
                    border.color: Qt.alpha(Colors.fg, 0.11)
                    border.width: 1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 8
                        spacing: 3

                        RowLayout {
                            Layout.fillWidth: true
                            Text {
                                text: "\uf233"
                                font.family: "MesloLGLDZ Nerd Font"
                                color: Colors.primary
                                font.pixelSize: 10
                            }
                            Text {
                                text: "RAM"
                                color: Qt.alpha(Colors.fg, 0.65)
                                font.pixelSize: 9
                                font.bold: true
                                Layout.fillWidth: true
                            }
                            Text {
                                text: panel.ramPercent + "%"
                                color: Colors.fg
                                font.pixelSize: 10
                                font.bold: true
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 4
                            radius: 2
                            color: Qt.alpha(Colors.fg, 0.14)

                            Rectangle {
                                width: parent.width * (panel.ramPercent / 100)
                                height: parent.height
                                radius: 2
                                color: panel.ramPercent > 85 ? Colors.urgent : Colors.primary
                                Behavior on width { NumberAnimation { duration: 220 } }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 84
                    height: 50
                    radius: 14
                    color: Colors.bgAlt
                    border.color: Qt.alpha(Colors.fg, 0.11)
                    border.width: 1

                    ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 2

                        Row {
                            Layout.alignment: Qt.AlignHCenter
                            spacing: 4
                            Text {
                                text: "\uf017"
                                font.family: "MesloLGLDZ Nerd Font"
                                color: Colors.primary
                                font.pixelSize: 10
                            }
                            Text {
                                text: "UP"
                                color: Qt.alpha(Colors.fg, 0.65)
                                font.pixelSize: 9
                                font.bold: true
                            }
                        }

                        Text {
                            Layout.alignment: Qt.AlignHCenter
                            text: panel.uptimeText
                            color: Colors.fg
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }
            }

            // --- Quick Launch Dock ---
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Repeater {
                    model: [
                        { label: "Mixer",   icon: "\uf028", action: "cmd",    cmd: ["pavucontrol"] },
                        { label: "Network", icon: "\uf0e8", action: "net",    cmd: [] },
                        { label: "Apps",    icon: "\uf002", action: "launch", cmd: ["fuzzel"] },
                        { label: "Term",    icon: "\uf120", action: "cmd",    cmd: ["foot"] }
                    ]

                    Rectangle {
                        Layout.fillWidth: true
                        height: 34
                        radius: 12
                        color: dockMa.containsMouse ? Colors.primaryContainer : Colors.bgAlt
                        border.color: dockMa.containsMouse ? Qt.alpha(Colors.primary, 0.40) : Qt.alpha(Colors.fg, 0.12)
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: 130 } }

                        Row {
                            anchors.centerIn: parent
                            spacing: 5

                            Text {
                                text: modelData.icon
                                font.family: "MesloLGLDZ Nerd Font"
                                color: dockMa.containsMouse ? Colors.primary : Colors.fg
                                font.pixelSize: 11
                                anchors.verticalCenter: parent.verticalCenter
                            }

                            Text {
                                text: modelData.label
                                color: dockMa.containsMouse ? Colors.fg : Qt.alpha(Colors.fg, 0.78)
                                font.pixelSize: 10
                                font.bold: true
                                anchors.verticalCenter: parent.verticalCenter
                            }
                        }

                        MouseArea {
                            id: dockMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.action === "net") {
                                    panel.view = "network"
                                } else if (modelData.action === "launch") {
                                    panel.launchAfterClose(modelData.cmd)
                                } else {
                                    panel.open = false
                                    Quickshell.execDetached(modelData.cmd)
                                }
                            }
                        }
                    }
                }
            }
        }

        // --- Graphical Network Page ---
        NetworkPage {
            id: netPage
            visible: panel.view === "network"
            active: panel.open && panel.view === "network"
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 18
            }
            onBackRequested: {
                panel.view = "main"
                if (!syncProc.running) syncProc.running = true
            }
            onCloseRequested: panel.open = false
        }

        // --- Graphical Bluetooth Page (matches NetworkPage layout) ---
        ColumnLayout {
            id: btPage
            visible: panel.view === "bluetooth"
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 18
            }
            spacing: 12

            // Header
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    width: 30
                    height: 30
                    radius: 15
                    color: btBackMa.containsMouse ? Colors.primaryContainer : Colors.bgAlt
                    border.color: btBackMa.containsMouse ? Qt.alpha(Colors.primary, 0.40) : Qt.alpha(Colors.fg, 0.14)
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: 130 } }

                    Text {
                        anchors.centerIn: parent
                        text: "\uf060"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: btBackMa.containsMouse ? Colors.primary : Colors.fg
                        font.pixelSize: 12
                    }

                    MouseArea {
                        id: btBackMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            panel.view = "main"
                            if (!syncProc.running) syncProc.running = true
                        }
                    }
                }

                ColumnLayout {
                    spacing: 0
                    Layout.fillWidth: true

                    Text {
                        text: "Bluetooth"
                        color: Colors.fg
                        font.pixelSize: 14
                        font.bold: true
                    }

                    Text {
                        text: !panel.btAvailable
                              ? "No adapter detected"
                              : (panel.btEnabled
                                 ? ("On · " + (panel.btConnectedCount > 0 ? (panel.btConnectedCount + " connected") : "Ready"))
                                 : "Powered off")
                        color: !panel.btAvailable ? Colors.urgent : (panel.btEnabled ? Colors.primary : Qt.alpha(Colors.fg, 0.55))
                        font.pixelSize: 10
                    }
                }

                Rectangle {
                    width: 28
                    height: 28
                    radius: 14
                    color: btRefMa.containsMouse ? Colors.primaryContainer : Colors.bgAlt
                    border.color: btRefMa.containsMouse ? Qt.alpha(Colors.primary, 0.40) : Qt.alpha(Colors.fg, 0.12)
                    border.width: 1
                    opacity: panel.btAvailable && panel.btEnabled ? 1.0 : 0.45

                    Behavior on color { ColorAnimation { duration: 130 } }

                    Text {
                        anchors.centerIn: parent
                        text: "\uf021"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: panel.btScanning ? Colors.primary : Qt.alpha(Colors.fg, 0.85)
                        font.pixelSize: 11

                        RotationAnimator on rotation {
                            from: 0
                            to: 360
                            duration: 850
                            loops: Animation.Infinite
                            running: panel.btScanning
                        }
                    }

                    MouseArea {
                        id: btRefMa
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: panel.btAvailable && panel.btEnabled
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: panel.startBtScan()
                    }
                }

                Rectangle {
                    width: 28
                    height: 28
                    radius: 14
                    color: btCloseMa.containsMouse ? Qt.alpha(Colors.urgent, 0.20) : Colors.bgAlt
                    border.color: btCloseMa.containsMouse ? Qt.alpha(Colors.urgent, 0.40) : Qt.alpha(Colors.fg, 0.12)
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: 130 } }

                    Text {
                        anchors.centerIn: parent
                        text: "\uf00d"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: btCloseMa.containsMouse ? Colors.urgent : Qt.alpha(Colors.fg, 0.85)
                        font.pixelSize: 11
                    }

                    MouseArea {
                        id: btCloseMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.open = false
                    }
                }
            }

            // Hero Controller & Power Card
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: btHeroCol.implicitHeight + 24
                radius: 20
                color: panel.btAvailable && panel.btEnabled ? Qt.alpha(Colors.primaryContainer, 0.70) : Qt.alpha(Colors.urgent, 0.10)
                border.color: panel.btAvailable && panel.btEnabled ? Qt.alpha(Colors.primary, 0.35) : Qt.alpha(Colors.urgent, 0.27)
                border.width: 1

                Behavior on color { ColorAnimation { duration: 180 } }
                Behavior on border.color { ColorAnimation { duration: 180 } }

                ColumnLayout {
                    id: btHeroCol
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 12
                    }
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10

                        Rectangle {
                            width: 40
                            height: 40
                            radius: 20
                            color: panel.btAvailable && panel.btEnabled ? Colors.primary : Qt.alpha(Colors.urgent, 0.20)

                            Text {
                                anchors.centerIn: parent
                                text: "\uf293"
                                font.family: "MesloLGLDZ Nerd Font"
                                color: panel.btAvailable && panel.btEnabled ? Colors.bg : Colors.urgent
                                font.pixelSize: 16
                            }
                        }

                        ColumnLayout {
                            spacing: 2
                            Layout.fillWidth: true

                            Text {
                                text: panel.btController
                                color: Colors.fg
                                font.pixelSize: 13
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }

                            Row {
                                spacing: 6
                                Rectangle {
                                    width: 7
                                    height: 7
                                    radius: 3.5
                                    color: panel.btAvailable && panel.btEnabled ? Colors.primary : Colors.urgent
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                                Text {
                                    text: !panel.btAvailable
                                          ? "Hardware unavailable"
                                          : (panel.btEnabled ? (panel.btScanning ? "Scanning..." : "Radio On") : "Radio Off")
                                    color: panel.btAvailable && panel.btEnabled ? Qt.alpha(Colors.fg, 0.85) : Colors.urgent
                                    font.pixelSize: 10
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }

                        // Pill Power Toggle Switch (matches NetworkPage Wi-Fi toggle)
                        Rectangle {
                            visible: panel.btAvailable
                            width: 40
                            height: 22
                            radius: 11
                            color: panel.btEnabled ? Colors.primary : Qt.alpha(Colors.fg, 0.18)

                            Behavior on color { ColorAnimation { duration: 150 } }

                            Rectangle {
                                width: 16
                                height: 16
                                radius: 8
                                y: 3
                                x: panel.btEnabled ? 21 : 3
                                color: panel.btEnabled ? Colors.bg : Qt.alpha(Colors.fg, 0.85)
                                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const next = !panel.btEnabled
                                    panel.btEnabled = next
                                    panel.runBtAction(["bluetoothctl", "power", next ? "on" : "off"], next ? "Bluetooth enabled" : "Bluetooth disabled")
                                }
                            }
                        }
                    }

                    // Paired / Available quick counts
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        visible: panel.btAvailable

                        Rectangle {
                            Layout.fillWidth: true
                            height: 36
                            radius: 11
                            color: Qt.alpha(Colors.bg, 0.35)
                            border.color: Qt.alpha(Colors.fg, 0.12)
                            border.width: 1

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.topMargin: 4
                                anchors.bottomMargin: 4
                                spacing: 0
                                Text { text: "PAIRED"; color: Qt.alpha(Colors.fg, 0.55); font.pixelSize: 8; font.bold: true }
                                Text { text: panel.btPairedDevices.length + ""; color: Colors.fg; font.pixelSize: 10; font.bold: true }
                            }
                        }

                        Rectangle {
                            Layout.fillWidth: true
                            height: 36
                            radius: 11
                            color: Qt.alpha(Colors.bg, 0.35)
                            border.color: Qt.alpha(Colors.fg, 0.12)
                            border.width: 1

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.topMargin: 4
                                anchors.bottomMargin: 4
                                spacing: 0
                                Text { text: "CONNECTED"; color: Qt.alpha(Colors.fg, 0.55); font.pixelSize: 8; font.bold: true }
                                Text { text: panel.btConnectedCount + ""; color: Colors.primary; font.pixelSize: 10; font.bold: true }
                            }
                        }
                    }
                }
            }

            // Paired Devices
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                visible: panel.btAvailable && panel.btEnabled && panel.btPairedDevices.length > 0

                Text {
                    text: "PAIRED DEVICES"
                    color: Qt.alpha(Colors.fg, 0.55)
                    font.pixelSize: 9
                    font.bold: true
                    Layout.leftMargin: 4
                }

                Repeater {
                    model: panel.btPairedDevices

                    Rectangle {
                        Layout.fillWidth: true
                        height: 44
                        radius: 14
                        color: modelData.connected ? Qt.alpha(Colors.primaryContainer, 0.70) : (btDevMa.containsMouse ? Qt.alpha(Colors.bgAlt, 0.95) : Colors.bgAlt)
                        border.color: modelData.connected ? Qt.alpha(Colors.primary, 0.40) : Qt.alpha(Colors.fg, 0.11)
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: 130 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 12
                            spacing: 10

                            Rectangle {
                                width: 26
                                height: 26
                                radius: 13
                                color: modelData.connected ? Colors.primary : Qt.alpha(Colors.fg, 0.14)

                                Text {
                                    anchors.centerIn: parent
                                    text: "\uf293"
                                    font.family: "MesloLGLDZ Nerd Font"
                                    color: modelData.connected ? Colors.bg : Qt.alpha(Colors.fg, 0.72)
                                    font.pixelSize: 11
                                }
                            }

                            ColumnLayout {
                                spacing: 0
                                Layout.fillWidth: true

                                Text {
                                    text: modelData.name
                                    color: Colors.fg
                                    font.pixelSize: 11
                                    font.bold: true
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    text: modelData.connected ? "Connected" : modelData.mac
                                    color: modelData.connected ? Colors.primary : Qt.alpha(Colors.fg, 0.55)
                                    font.pixelSize: 9
                                }
                            }

                            Text {
                                text: modelData.connected ? "\uf058" : "\uf0c1"
                                font.family: "MesloLGLDZ Nerd Font"
                                color: modelData.connected ? Colors.primary : Qt.alpha(Colors.fg, 0.65)
                                font.pixelSize: 12
                            }
                        }

                        MouseArea {
                            id: btDevMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (modelData.connected) {
                                    panel.showBtStatus("Disconnecting " + modelData.name + "...", false)
                                    panel.runBtAction(["bluetoothctl", "disconnect", modelData.mac], "Disconnected " + modelData.name)
                                } else {
                                    panel.showBtStatus("Connecting " + modelData.name + "...", false)
                                    panel.runBtAction(["bluetoothctl", "connect", modelData.mac], "Connected " + modelData.name)
                                }
                            }
                        }
                    }
                }
            }

            // Available / Nearby Devices Card (matches Wi-Fi card style)
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: btAvailCol.implicitHeight + 20
                radius: 18
                color: Colors.bgAlt
                border.color: Qt.alpha(Colors.fg, 0.12)
                border.width: 1

                ColumnLayout {
                    id: btAvailCol
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 10
                    }
                    spacing: 8

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: "\uf294"
                            font.family: "MesloLGLDZ Nerd Font"
                            color: panel.btAvailable && panel.btEnabled ? Colors.primary : Qt.alpha(Colors.fg, 0.55)
                            font.pixelSize: 12
                        }

                        Text {
                            text: "Available Devices"
                            color: Colors.fg
                            font.pixelSize: 12
                            font.bold: true
                            Layout.fillWidth: true
                        }

                        Rectangle {
                            visible: panel.btAvailable && panel.btEnabled
                            height: 22
                            implicitWidth: scanTxt.implicitWidth + 16
                            radius: 11
                            color: panel.btScanning ? Colors.primaryContainer : (scanBtnMa.containsMouse ? Qt.alpha(Colors.primaryContainer, 0.80) : Qt.alpha(Colors.fg, 0.10))
                            border.color: panel.btScanning ? Qt.alpha(Colors.primary, 0.40) : Qt.alpha(Colors.fg, 0.14)
                            border.width: 1

                            Text {
                                id: scanTxt
                                anchors.centerIn: parent
                                text: panel.btScanning ? "Scanning" : "Scan"
                                color: panel.btScanning ? Colors.primary : Qt.alpha(Colors.fg, 0.85)
                                font.pixelSize: 9
                                font.bold: true
                            }

                            MouseArea {
                                id: scanBtnMa
                                anchors.fill: parent
                                hoverEnabled: true
                                enabled: !panel.btScanning
                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                onClicked: panel.startBtScan()
                            }
                        }
                    }

                    Text {
                        visible: !panel.btAvailable
                        text: "No Bluetooth adapter detected on this PC"
                        color: Qt.alpha(Colors.fg, 0.55)
                        font.pixelSize: 10
                        Layout.leftMargin: 2
                    }

                    Text {
                        visible: panel.btAvailable && !panel.btEnabled
                        text: "Bluetooth radio is turned off"
                        color: Qt.alpha(Colors.fg, 0.55)
                        font.pixelSize: 10
                        Layout.leftMargin: 2
                    }

                    Text {
                        visible: panel.btAvailable && panel.btEnabled && panel.btAvailableDevices.length === 0
                        text: panel.btScanning ? "Searching for nearby devices..." : "Tap Scan to discover nearby devices"
                        color: Qt.alpha(Colors.fg, 0.55)
                        font.pixelSize: 10
                        Layout.leftMargin: 2
                    }

                    Flickable {
                        visible: panel.btAvailable && panel.btEnabled && panel.btAvailableDevices.length > 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.min(btAvailListCol.implicitHeight, 152)
                        contentHeight: btAvailListCol.implicitHeight
                        clip: true

                        ColumnLayout {
                            id: btAvailListCol
                            width: parent.width
                            spacing: 5

                            Repeater {
                                model: panel.btAvailableDevices

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 36
                                    radius: 10
                                    color: btAvMa.containsMouse ? Qt.alpha(Colors.fg, 0.12) : Qt.alpha(Colors.bg, 0.30)
                                    border.color: "transparent"
                                    border.width: 1

                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 10
                                        anchors.rightMargin: 10
                                        spacing: 8

                                        Text {
                                            text: "\uf293"
                                            font.family: "MesloLGLDZ Nerd Font"
                                            color: Colors.primary
                                            font.pixelSize: 10
                                        }

                                        Text {
                                            text: modelData.name
                                            color: Colors.fg
                                            font.pixelSize: 11
                                            elide: Text.ElideRight
                                            Layout.fillWidth: true
                                        }

                                        Text {
                                            text: "Pair"
                                            color: btAvMa.containsMouse ? Colors.primary : Qt.alpha(Colors.fg, 0.65)
                                            font.pixelSize: 9
                                            font.bold: true
                                        }
                                    }

                                    MouseArea {
                                        id: btAvMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                            panel.showBtStatus("Pairing " + modelData.name + "...", false)
                                            panel.runBtAction(
                                                ["sh", "-c", "bluetoothctl pair \"$1\" && bluetoothctl trust \"$1\" && bluetoothctl connect \"$1\"", "--", modelData.mac],
                                                "Connected " + modelData.name
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Status Toast
            Rectangle {
                visible: panel.btStatusMsg !== ""
                Layout.fillWidth: true
                height: 28
                radius: 10
                color: panel.btStatusError ? Qt.alpha(Colors.urgent, 0.18) : Qt.alpha(Colors.primaryContainer, 0.70)
                border.color: panel.btStatusError ? Qt.alpha(Colors.urgent, 0.40) : Qt.alpha(Colors.primary, 0.35)
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: panel.btStatusMsg
                    color: panel.btStatusError ? Colors.urgent : Colors.fg
                    font.pixelSize: 10
                    font.bold: true
                    elide: Text.ElideRight
                    width: parent.width - 16
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }
}
