import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: netPage

    property bool active: false
    signal backRequested()
    signal closeRequested()

    property string devName: "none"
    property string devType: "none"
    property string devState: "disconnected"
    property string connName: "Not connected"
    property string ipAddr: "--"
    property string gateway: "--"
    property string dnsServer: "--"
    property int linkSpeed: 0
    property bool wifiAvailable: false
    property bool wifiEnabled: true
    property bool scanning: false
    property string statusMsg: ""
    property bool statusError: false

    property real prevRx: 0
    property real prevTx: 0
    property string rxRate: "0 B/s"
    property string txRate: "0 B/s"

    property string pendingSsid: ""
    property bool pendingNeedsPass: false

    readonly property bool isConnected: devState === "connected"

    property var savedConns: []
    property var wifiNets: []

    property var _tmpConns: []
    property var _tmpWifi: []

    spacing: 12

    function formatRate(bps) {
        if (bps >= 1048576) return (bps / 1048576).toFixed(1) + " MB/s"
        if (bps >= 1024) return Math.round(bps / 1024) + " KB/s"
        return Math.round(bps) + " B/s"
    }

    function showStatus(msg, isErr) {
        netPage.statusMsg = msg
        netPage.statusError = !!isErr
        statusClearTimer.restart()
    }

    function refresh(rescan) {
        if (netProc.running) return
        netPage._tmpConns = []
        netPage._tmpWifi = []
        netPage.scanning = !!rescan
        netProc.rescanFlag = rescan ? "yes" : "no"
        netProc.running = true
    }

    function runAction(cmdArgs, okMsg) {
        if (actionProc.running) return
        actionProc.okMsg = okMsg
        actionProc.errBuf = ""
        actionProc.command = cmdArgs
        actionProc.running = true
    }

    Timer {
        id: statusClearTimer
        interval: 2800
        repeat: false
        onTriggered: netPage.statusMsg = ""
    }

    Timer {
        id: refreshTimer
        interval: 2000
        running: netPage.active
        repeat: true
        onTriggered: netPage.refresh(false)
    }

    onActiveChanged: {
        if (active) {
            netPage.pendingSsid = ""
            netPage.prevRx = 0
            netPage.prevTx = 0
            netPage.refresh(false)
        } else {
            netPage.pendingSsid = ""
            netPage.statusMsg = ""
        }
    }

    Process {
        id: actionProc
        property string okMsg: ""
        property string errBuf: ""
        stderr: SplitParser {
            onRead: line => {
                if (line.trim().length > 0) actionProc.errBuf = line.trim()
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                if (actionProc.okMsg !== "") netPage.showStatus(actionProc.okMsg, false)
            } else {
                netPage.showStatus(actionProc.errBuf !== "" ? actionProc.errBuf : "Action failed", true)
            }
            refreshDelay.restart()
        }
    }

    Timer {
        id: refreshDelay
        interval: 550
        repeat: false
        onTriggered: netPage.refresh(false)
    }

    Process {
        id: netProc
        property string rescanFlag: "no"
        command: [
            "sh", "-c",
            "rescan=\"$1\"; " +
            "dev=$(nmcli -t -f DEVICE,TYPE,STATE dev 2>/dev/null | awk -F: '$2!=\"loopback\" && $3==\"connected\"{print $1; exit}'); " +
            "[ -z \"$dev\" ] && dev=$(nmcli -t -f DEVICE,TYPE dev 2>/dev/null | awk -F: '$2!=\"loopback\"{print $1; exit}'); " +
            "type=$(nmcli -t -f DEVICE,TYPE dev 2>/dev/null | awk -F: -v d=\"$dev\" '$1==d{print $2; exit}'); " +
            "state=$(nmcli -t -f DEVICE,STATE dev 2>/dev/null | awk -F: -v d=\"$dev\" '$1==d{print $2; exit}'); " +
            "conn=$(nmcli -t -f DEVICE,CONNECTION dev 2>/dev/null | awk -F: -v d=\"$dev\" '$1==d{print $2; exit}'); " +
            "ip=$(ip -4 -o addr show dev \"$dev\" scope global 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1); " +
            "gw=$(ip route show default dev \"$dev\" 2>/dev/null | awk '/default/{print $3; exit}'); " +
            "dns=$(nmcli -t -f IP4.DNS dev show \"$dev\" 2>/dev/null | head -n1 | cut -d: -f2); " +
            "spd=$(cat \"/sys/class/net/$dev/speed\" 2>/dev/null); " +
            "rx=$(cat \"/sys/class/net/$dev/statistics/rx_bytes\" 2>/dev/null); " +
            "tx=$(cat \"/sys/class/net/$dev/statistics/tx_bytes\" 2>/dev/null); " +
            "wificap=$(nmcli -t -f TYPE dev 2>/dev/null | grep -q '^wifi$' && echo 1 || echo 0); " +
            "wifien=$(nmcli radio wifi 2>/dev/null | grep -qi enabled && echo 1 || echo 0); " +
            "printf 'INFO|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s|%s\\n' " +
            "\"${dev:-none}\" \"${type:-none}\" \"${state:-disconnected}\" \"${conn:-Not connected}\" " +
            "\"${ip:---}\" \"${gw:---}\" \"${dns:---}\" \"${spd:-0}\" \"$wificap\" \"$wifien\" \"${rx:-0}\" \"${tx:-0}\"; " +
            "nmcli -t -f NAME,TYPE,DEVICE,ACTIVE con show 2>/dev/null | awk -F: '$2!=\"loopback\"{printf \"CON|%s|%s|%s|%s\\n\", $1, $2, $3, $4}'; " +
            "if [ \"$wificap\" = \"1\" ] && [ \"$wifien\" = \"1\" ]; then " +
            "  nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY dev wifi list --rescan \"$rescan\" 2>/dev/null | awk -F: '$2!=\"\"{printf \"WIFI|%s|%s|%s|%s\\n\", $1, $2, $3, $4}' | head -n 12; " +
            "fi",
            "--",
            rescanFlag
        ]
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim().split("|")
                if (p[0] === "INFO" && p.length >= 13) {
                    netPage.devName = p[1] || "none"
                    netPage.devType = p[2] || "none"
                    netPage.devState = p[3] || "disconnected"
                    netPage.connName = (p[4] && p[4] !== "--") ? p[4] : "Not connected"
                    netPage.ipAddr = p[5] || "--"
                    netPage.gateway = p[6] || "--"
                    netPage.dnsServer = p[7] || "--"
                    netPage.linkSpeed = Math.max(0, Number(p[8]) || 0)
                    netPage.wifiAvailable = p[9] === "1"
                    netPage.wifiEnabled = p[10] === "1"

                    const rx = Number(p[11]) || 0
                    const tx = Number(p[12]) || 0
                    if (netPage.prevRx > 0 && rx >= netPage.prevRx) {
                        netPage.rxRate = netPage.formatRate((rx - netPage.prevRx) / 2)
                    }
                    if (netPage.prevTx > 0 && tx >= netPage.prevTx) {
                        netPage.txRate = netPage.formatRate((tx - netPage.prevTx) / 2)
                    }
                    netPage.prevRx = rx
                    netPage.prevTx = tx
                } else if (p[0] === "CON" && p.length >= 5) {
                    netPage._tmpConns.push({
                        name: p[1],
                        type: p[2],
                        device: p[3],
                        active: p[4] === "yes"
                    })
                } else if (p[0] === "WIFI" && p.length >= 5) {
                    netPage._tmpWifi.push({
                        inUse: p[1] === "*",
                        ssid: p[2],
                        signal: Math.max(0, Math.min(100, Number(p[3]) || 0)),
                        security: p[4] || ""
                    })
                }
            }
        }
        onExited: {
            netPage.savedConns = netPage._tmpConns.slice()
            netPage.wifiNets = netPage._tmpWifi.slice()
            netPage.scanning = false
        }
    }

    // --- Header ---
    RowLayout {
        Layout.fillWidth: true
        spacing: 8

        Rectangle {
            width: 30
            height: 30
            radius: 15
            color: backMa.containsMouse ? Colors.primaryContainer : Colors.bgAlt
            border.color: backMa.containsMouse ? Qt.alpha(Colors.primary, 0.40) : Qt.alpha(Colors.fg, 0.14)
            border.width: 1

            Behavior on color { ColorAnimation { duration: 130 } }

            Text {
                anchors.centerIn: parent
                text: "\uf060"
                font.family: "MesloLGLDZ Nerd Font"
                color: backMa.containsMouse ? Colors.primary : Colors.fg
                font.pixelSize: 12
            }

            MouseArea {
                id: backMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: netPage.backRequested()
            }
        }

        ColumnLayout {
            spacing: 0
            Layout.fillWidth: true

            Text {
                text: "Network"
                color: Colors.fg
                font.pixelSize: 14
                font.bold: true
            }

            Text {
                text: netPage.isConnected
                      ? ((netPage.devType === "ethernet" ? "Ethernet" : "Wi-Fi") + (netPage.linkSpeed > 0 ? (" · " + netPage.linkSpeed + " Mbps") : " · Connected"))
                      : "Disconnected"
                color: netPage.isConnected ? Colors.primary : Colors.urgent
                font.pixelSize: 10
            }
        }

        Rectangle {
            width: 28
            height: 28
            radius: 14
            color: refMa.containsMouse ? Colors.primaryContainer : Colors.bgAlt
            border.color: refMa.containsMouse ? Qt.alpha(Colors.primary, 0.40) : Qt.alpha(Colors.fg, 0.12)
            border.width: 1

            Behavior on color { ColorAnimation { duration: 130 } }

            Text {
                id: refIcon
                anchors.centerIn: parent
                text: "\uf021"
                font.family: "MesloLGLDZ Nerd Font"
                color: netPage.scanning ? Colors.primary : Qt.alpha(Colors.fg, 0.85)
                font.pixelSize: 11

                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 850
                    loops: Animation.Infinite
                    running: netPage.scanning
                }
            }

            MouseArea {
                id: refMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    netPage.showStatus("Refreshing...", false)
                    netPage.refresh(true)
                }
            }
        }

        Rectangle {
            width: 28
            height: 28
            radius: 14
            color: netCloseMa.containsMouse ? Qt.alpha(Colors.urgent, 0.20) : Colors.bgAlt
            border.color: netCloseMa.containsMouse ? Qt.alpha(Colors.urgent, 0.40) : Qt.alpha(Colors.fg, 0.12)
            border.width: 1

            Behavior on color { ColorAnimation { duration: 130 } }

            Text {
                anchors.centerIn: parent
                text: "\uf00d"
                font.family: "MesloLGLDZ Nerd Font"
                color: netCloseMa.containsMouse ? Colors.urgent : Qt.alpha(Colors.fg, 0.85)
                font.pixelSize: 11
            }

            MouseArea {
                id: netCloseMa
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: netPage.closeRequested()
            }
        }
    }

    // --- Hero Active Connection Card ---
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: heroCol.implicitHeight + 24
        radius: 20
        color: netPage.isConnected ? Qt.alpha(Colors.primaryContainer, 0.70) : Qt.alpha(Colors.urgent, 0.10)
        border.color: netPage.isConnected ? Qt.alpha(Colors.primary, 0.35) : Qt.alpha(Colors.urgent, 0.27)
        border.width: 1

        Behavior on color { ColorAnimation { duration: 180 } }
        Behavior on border.color { ColorAnimation { duration: 180 } }

        ColumnLayout {
            id: heroCol
            anchors {
                top: parent.top
                left: parent.left
                right: parent.right
                margins: 12
            }
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Rectangle {
                    width: 40
                    height: 40
                    radius: 20
                    color: netPage.isConnected ? Colors.primary : Qt.alpha(Colors.urgent, 0.20)

                    Text {
                        anchors.centerIn: parent
                        text: netPage.devType === "ethernet" ? "\uf0e8" : (netPage.devType === "wifi" ? "\uf1eb" : "\uf05e")
                        font.family: "MesloLGLDZ Nerd Font"
                        color: netPage.isConnected ? Colors.bg : Colors.urgent
                        font.pixelSize: 16
                    }
                }

                ColumnLayout {
                    spacing: 2
                    Layout.fillWidth: true

                    RowLayout {
                        spacing: 6
                        Text {
                            text: netPage.connName
                            color: Colors.fg
                            font.pixelSize: 13
                            font.bold: true
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    Row {
                        spacing: 6
                        Rectangle {
                            width: 7
                            height: 7
                            radius: 3.5
                            color: netPage.isConnected ? Colors.primary : Colors.urgent
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: netPage.devName + " · " + (netPage.isConnected ? "Online" : "Offline")
                            color: netPage.isConnected ? Qt.alpha(Colors.fg, 0.88) : Colors.urgent
                            font.pixelSize: 10
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }

                // Connect / Disconnect button
                Rectangle {
                    visible: netPage.devName !== "none"
                    height: 30
                    implicitWidth: toggleNetRow.implicitWidth + 18
                    radius: 15
                    color: netPage.isConnected
                           ? (toggleNetMa.containsMouse ? Qt.alpha(Colors.urgent, 0.27) : Qt.alpha(Colors.urgent, 0.14))
                           : (toggleNetMa.containsMouse ? Qt.alpha(Colors.primary, 0.27) : Qt.alpha(Colors.primary, 0.14))
                    border.color: netPage.isConnected ? Qt.alpha(Colors.urgent, 0.55) : Qt.alpha(Colors.primary, 0.55)
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: 130 } }

                    Row {
                        id: toggleNetRow
                        anchors.centerIn: parent
                        spacing: 5
                        Text {
                            text: netPage.isConnected ? "\uf127" : "\uf0c1"
                            font.family: "MesloLGLDZ Nerd Font"
                            color: netPage.isConnected ? Colors.urgent : Colors.primary
                            font.pixelSize: 10
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        Text {
                            text: netPage.isConnected ? "Off" : "Connect"
                            color: netPage.isConnected ? Colors.urgent : Colors.primary
                            font.pixelSize: 10
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: toggleNetMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (netPage.isConnected) {
                                netPage.runAction(["nmcli", "device", "disconnect", netPage.devName], "Disconnected " + netPage.devName)
                            } else {
                                netPage.runAction(["nmcli", "device", "connect", netPage.devName], "Connected " + netPage.devName)
                            }
                        }
                    }
                }
            }

            // 2x2 Info Grid
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 8
                rowSpacing: 6

                Repeater {
                    model: [
                        { label: "IP ADDRESS", val: netPage.ipAddr,  accent: Colors.fg },
                        { label: "GATEWAY",    val: netPage.gateway, accent: Qt.alpha(Colors.fg, 0.88) },
                        { label: "DNS",        val: netPage.dnsServer, accent: Colors.primary },
                        { label: "TRAFFIC",    val: "↓ " + netPage.rxRate + "  ↑ " + netPage.txRate, accent: Colors.primary }
                    ]

                    Rectangle {
                        Layout.fillWidth: true
                        height: 40
                        radius: 11
                        color: Qt.alpha(Colors.bg, 0.35)
                        border.color: Qt.alpha(Colors.fg, 0.12)
                        border.width: 1

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            anchors.rightMargin: 8
                            anchors.topMargin: 5
                            anchors.bottomMargin: 5
                            spacing: 1

                            Text {
                                text: modelData.label
                                color: Qt.alpha(Colors.fg, 0.55)
                                font.pixelSize: 8
                                font.bold: true
                            }
                            Text {
                                text: modelData.val
                                color: modelData.accent
                                font.pixelSize: 10
                                font.bold: true
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }
                    }
                }
            }
        }
    }

    // --- Saved / Wired Profiles ---
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 6
        visible: netPage.savedConns.length > 0

        Text {
            text: "CONNECTIONS"
            color: Qt.alpha(Colors.fg, 0.55)
            font.pixelSize: 9
            font.bold: true
            Layout.leftMargin: 4
        }

        Repeater {
            model: netPage.savedConns

            Rectangle {
                Layout.fillWidth: true
                height: 44
                radius: 14
                color: modelData.active ? Qt.alpha(Colors.primaryContainer, 0.70) : (conMa.containsMouse ? Qt.alpha(Colors.bgAlt, 0.95) : Colors.bgAlt)
                border.color: modelData.active ? Qt.alpha(Colors.primary, 0.40) : Qt.alpha(Colors.fg, 0.11)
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
                        color: modelData.active ? Colors.primary : Qt.alpha(Colors.fg, 0.14)

                        Text {
                            anchors.centerIn: parent
                            text: modelData.type.indexOf("ethernet") >= 0 ? "\uf0e8" : "\uf1eb"
                            font.family: "MesloLGLDZ Nerd Font"
                            color: modelData.active ? Colors.bg : Qt.alpha(Colors.fg, 0.72)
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
                            text: modelData.device !== "" ? modelData.device : modelData.type
                            color: Qt.alpha(Colors.fg, 0.55)
                            font.pixelSize: 9
                        }
                    }

                    Text {
                        text: modelData.active ? "\uf058" : "\uf0c1"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: modelData.active ? Colors.primary : Qt.alpha(Colors.fg, 0.65)
                        font.pixelSize: 12
                    }
                }

                MouseArea {
                    id: conMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (modelData.active) {
                            netPage.runAction(["nmcli", "connection", "down", modelData.name], "Disconnected " + modelData.name)
                        } else {
                            netPage.runAction(["nmcli", "connection", "up", modelData.name], "Connected " + modelData.name)
                        }
                    }
                }
            }
        }
    }

    // --- Wi-Fi Section ---
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: wifiCol.implicitHeight + 20
        radius: 18
        color: Colors.bgAlt
        border.color: Qt.alpha(Colors.fg, 0.12)
        border.width: 1

        ColumnLayout {
            id: wifiCol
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
                    text: "\uf1eb"
                    font.family: "MesloLGLDZ Nerd Font"
                    color: netPage.wifiAvailable && netPage.wifiEnabled ? Colors.primary : Qt.alpha(Colors.fg, 0.55)
                    font.pixelSize: 12
                }

                Text {
                    text: "Wi-Fi"
                    color: Colors.fg
                    font.pixelSize: 12
                    font.bold: true
                    Layout.fillWidth: true
                }

                // Pill Toggle Switch
                Rectangle {
                    visible: netPage.wifiAvailable
                    width: 40
                    height: 22
                    radius: 11
                    color: netPage.wifiEnabled ? Colors.primary : Qt.alpha(Colors.fg, 0.18)

                    Behavior on color { ColorAnimation { duration: 150 } }

                    Rectangle {
                        width: 16
                        height: 16
                        radius: 8
                        y: 3
                        x: netPage.wifiEnabled ? 21 : 3
                        color: netPage.wifiEnabled ? Colors.bg : Qt.alpha(Colors.fg, 0.85)
                        Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const next = !netPage.wifiEnabled
                            netPage.wifiEnabled = next
                            netPage.runAction(["nmcli", "radio", "wifi", next ? "on" : "off"], next ? "Wi-Fi enabled" : "Wi-Fi disabled")
                        }
                    }
                }
            }

            // No adapter state
            Text {
                visible: !netPage.wifiAvailable
                text: "No Wi-Fi adapter detected on this PC"
                color: Qt.alpha(Colors.fg, 0.55)
                font.pixelSize: 10
                Layout.leftMargin: 2
            }

            // Wi-Fi disabled state
            Text {
                visible: netPage.wifiAvailable && !netPage.wifiEnabled
                text: "Wi-Fi radio is turned off"
                color: Qt.alpha(Colors.fg, 0.55)
                font.pixelSize: 10
                Layout.leftMargin: 2
            }

            // Available Wi-Fi Networks
            Flickable {
                visible: netPage.wifiAvailable && netPage.wifiEnabled && netPage.wifiNets.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(wifiListCol.implicitHeight, 152)
                contentHeight: wifiListCol.implicitHeight
                clip: true

                ColumnLayout {
                    id: wifiListCol
                    width: parent.width
                    spacing: 5

                    Repeater {
                        model: netPage.wifiNets

                        Rectangle {
                            Layout.fillWidth: true
                            height: 36
                            radius: 10
                            color: modelData.inUse ? Qt.alpha(Colors.primaryContainer, 0.75) : (wfMa.containsMouse ? Qt.alpha(Colors.fg, 0.12) : Qt.alpha(Colors.bg, 0.30))
                            border.color: modelData.inUse ? Qt.alpha(Colors.primary, 0.40) : "transparent"
                            border.width: 1

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10
                                spacing: 8

                                Text {
                                    text: "\uf012"
                                    font.family: "MesloLGLDZ Nerd Font"
                                    color: modelData.signal >= 65 ? Colors.primary : (modelData.signal >= 35 ? Qt.alpha(Colors.primary, 0.75) : Colors.urgent)
                                    font.pixelSize: 10
                                }

                                Text {
                                    text: modelData.ssid
                                    color: Colors.fg
                                    font.pixelSize: 11
                                    font.bold: modelData.inUse
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                Text {
                                    visible: modelData.security !== "" && modelData.security !== "--"
                                    text: "\uf023"
                                    font.family: "MesloLGLDZ Nerd Font"
                                    color: Qt.alpha(Colors.fg, 0.55)
                                    font.pixelSize: 9
                                }

                                Text {
                                    text: modelData.inUse ? "\uf058" : (modelData.signal + "%")
                                    font.family: modelData.inUse ? "MesloLGLDZ Nerd Font" : ""
                                    color: modelData.inUse ? Colors.primary : Qt.alpha(Colors.fg, 0.65)
                                    font.pixelSize: modelData.inUse ? 11 : 9
                                    font.bold: true
                                }
                            }

                            MouseArea {
                                id: wfMa
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    if (modelData.inUse) {
                                        netPage.runAction(["nmcli", "connection", "down", modelData.ssid], "Disconnected")
                                    } else if (modelData.security !== "" && modelData.security !== "--") {
                                        netPage.pendingSsid = modelData.ssid
                                        passInput.text = ""
                                        passInput.forceActiveFocus()
                                    } else {
                                        netPage.runAction(["nmcli", "device", "wifi", "connect", modelData.ssid], "Connecting to " + modelData.ssid)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // Inline Wi-Fi Password Prompt
            Rectangle {
                visible: netPage.pendingSsid !== ""
                Layout.fillWidth: true
                implicitHeight: passCol.implicitHeight + 16
                radius: 12
                color: Qt.alpha(Colors.primaryContainer, 0.70)
                border.color: Qt.alpha(Colors.primary, 0.35)
                border.width: 1

                ColumnLayout {
                    id: passCol
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 8
                    }
                    spacing: 6

                    Text {
                        text: "Password for " + netPage.pendingSsid
                        color: Colors.fg
                        font.pixelSize: 10
                        font.bold: true
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 6

                        Rectangle {
                            Layout.fillWidth: true
                            height: 28
                            radius: 8
                            color: Qt.alpha(Colors.bg, 0.80)
                            border.color: Qt.alpha(Colors.fg, 0.20)
                            border.width: 1

                            TextInput {
                                id: passInput
                                anchors.fill: parent
                                anchors.leftMargin: 8
                                anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                color: Colors.fg
                                font.pixelSize: 11
                                echoMode: TextInput.Password
                                clip: true
                                onAccepted: {
                                    const s = netPage.pendingSsid
                                    const pw = text
                                    netPage.pendingSsid = ""
                                    netPage.runAction(["nmcli", "device", "wifi", "connect", s, "password", pw], "Connected to " + s)
                                }
                            }
                        }

                        Rectangle {
                            height: 28
                            implicitWidth: 58
                            radius: 8
                            color: Colors.primary

                            Text {
                                anchors.centerIn: parent
                                text: "Join"
                                color: Colors.bg
                                font.pixelSize: 10
                                font.bold: true
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const s = netPage.pendingSsid
                                    const pw = passInput.text
                                    netPage.pendingSsid = ""
                                    netPage.runAction(["nmcli", "device", "wifi", "connect", s, "password", pw], "Connected to " + s)
                                }
                            }
                        }

                        Rectangle {
                            width: 28
                            height: 28
                            radius: 8
                            color: Qt.alpha(Colors.fg, 0.14)

                            Text {
                                anchors.centerIn: parent
                                text: "\uf00d"
                                font.family: "MesloLGLDZ Nerd Font"
                                color: Qt.alpha(Colors.fg, 0.85)
                                font.pixelSize: 10
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: netPage.pendingSsid = ""
                            }
                        }
                    }
                }
            }
        }
    }

    // --- Status Toast ---
    Rectangle {
        visible: netPage.statusMsg !== ""
        Layout.fillWidth: true
        height: 28
        radius: 10
        color: netPage.statusError ? Qt.alpha(Colors.urgent, 0.18) : Qt.alpha(Colors.primaryContainer, 0.70)
        border.color: netPage.statusError ? Qt.alpha(Colors.urgent, 0.40) : Qt.alpha(Colors.primary, 0.35)
        border.width: 1

        Text {
            anchors.centerIn: parent
            text: netPage.statusMsg
            color: netPage.statusError ? Colors.urgent : Colors.fg
            font.pixelSize: 10
            font.bold: true
            elide: Text.ElideRight
            width: parent.width - 16
            horizontalAlignment: Text.AlignHCenter
        }
    }
}
