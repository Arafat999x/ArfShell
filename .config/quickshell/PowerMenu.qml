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
    property string hostInfo: "Session"
    property string uptimeText: ""
    property string pendingId: ""
    property string pendingLabel: ""
    property color pendingColor: Colors.primary
    property var pendingCmd: []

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

    implicitWidth: 344
    implicitHeight: card.implicitHeight + 16
    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay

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
            if (!panel.pillHovered && !panel.cardHovered) {
                panel.open = false
            }
        }
    }

    Process {
        id: infoProc
        running: false
        command: [
            "sh", "-c",
            "u=$(whoami); h=$(cat /etc/hostname 2>/dev/null || uname -n); " +
            "up=$(awk '{s=int($1); d=int(s/86400); hr=int((s%86400)/3600); m=int((s%3600)/60); " +
            "if(d>0) printf \"%dd %dh\", d, hr; else if(hr>0) printf \"%dh %dm\", hr, m; else printf \"%dm\", m}' /proc/uptime); " +
            "printf '%s@%s|%s\\n' \"$u\" \"$h\" \"$up\""
        ]
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim().split("|")
                if (p.length >= 2) {
                    panel.hostInfo = p[0]
                    panel.uptimeText = p[1]
                }
            }
        }
    }

    Timer {
        id: confirmTimeout
        interval: 5000
        repeat: false
        onTriggered: panel.clearPending()
    }

    onOpenChanged: {
        hideTimer.stop()
        if (open) {
            panel.clearPending()
            if (!infoProc.running) infoProc.running = true
        } else {
            panel.clearPending()
        }
    }

    function clearPending() {
        confirmTimeout.stop()
        panel.pendingId = ""
        panel.pendingLabel = ""
        panel.pendingCmd = []
    }

    function triggerAction(action) {
        if (!action.confirm) {
            panel.clearPending()
            panel.open = false
            Quickshell.execDetached(action.cmd)
            return
        }

        if (panel.pendingId === action.id) {
            const cmd = action.cmd
            panel.clearPending()
            panel.open = false
            Quickshell.execDetached(cmd)
        } else {
            panel.pendingId = action.id
            panel.pendingLabel = action.title
            panel.pendingColor = action.accent
            panel.pendingCmd = action.cmd
            confirmTimeout.restart()
        }
    }

    function confirmPending() {
        if (panel.pendingId === "") return
        const cmd = panel.pendingCmd
        panel.clearPending()
        panel.open = false
        Quickshell.execDetached(cmd)
    }

    Rectangle {
        id: card
        x: 8
        y: panel.open ? 6 : -6
        width: parent.width - 16
        implicitHeight: col.implicitHeight + 36
        radius: 26
        color: Qt.alpha(Colors.bg, 0.90)
        border.color: panel.pendingId !== "" ? Qt.alpha(panel.pendingColor, 0.45) : Qt.alpha(Colors.fg, 0.20)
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
        Behavior on border.color { ColorAnimation { duration: 160 } }

        // Subtle primary glow wash at the top edge
        Rectangle {
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            height: 86
            gradient: Gradient {
                GradientStop { position: 0.0; color: Qt.alpha(Colors.primary, 0.10) }
                GradientStop { position: 1.0; color: Qt.alpha(Colors.bg, 0.0) }
            }
        }

        ColumnLayout {
            id: col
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
                    border.color: Qt.alpha(Colors.primary, 0.35)
                    border.width: 1

                    Text {
                        anchors.centerIn: parent
                        text: "\uf011"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: Colors.primary
                        font.pixelSize: 14
                    }
                }

                ColumnLayout {
                    spacing: 1
                    Layout.fillWidth: true

                    Text {
                        text: "Power Menu"
                        color: Colors.fg
                        font.pixelSize: 14
                        font.bold: true
                    }

                    Text {
                        text: panel.uptimeText !== ""
                              ? (panel.hostInfo + " · up " + panel.uptimeText)
                              : panel.hostInfo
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
                    color: closeMa.containsMouse ? Colors.primaryContainer : Colors.bgAlt
                    border.color: closeMa.containsMouse ? Qt.alpha(Colors.primary, 0.45) : Qt.alpha(Colors.fg, 0.12)
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: 130 } }

                    Text {
                        anchors.centerIn: parent
                        text: "\uf00d"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: closeMa.containsMouse ? Colors.primary : Colors.fg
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

            // --- 2x3 Power Actions Grid ---
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 10
                rowSpacing: 10

                Repeater {
                    model: [
                        {
                            id: "poweroff",
                            title: "Power Off",
                            sub: "Shut down",
                            icon: "\uf011",
                            accent: Colors.urgent,
                            destructive: true,
                            confirm: true,
                            cmd: ["systemctl", "poweroff"]
                        },
                        {
                            id: "reboot",
                            title: "Restart",
                            sub: "Reboot system",
                            icon: "\uf021",
                            accent: Colors.primary,
                            destructive: false,
                            confirm: true,
                            cmd: ["systemctl", "reboot"]
                        },
                        {
                            id: "suspend",
                            title: "Suspend",
                            sub: "Sleep to RAM",
                            icon: "\uf186",
                            accent: Colors.primary,
                            destructive: false,
                            confirm: false,
                            cmd: ["systemctl", "suspend"]
                        },
                        {
                            id: "hibernate",
                            title: "Hibernate",
                            sub: "Save to disk",
                            icon: "\uf2dc",
                            accent: Colors.primary,
                            destructive: false,
                            confirm: true,
                            cmd: ["systemctl", "hibernate"]
                        },
                        {
                            id: "lock",
                            title: "Lock",
                            sub: "Lock screen",
                            icon: "\uf023",
                            accent: Colors.primary,
                            destructive: false,
                            confirm: false,
                            cmd: ["hyprlock"]
                        },
                        {
                            id: "logout",
                            title: "Log Out",
                            sub: "Exit Hyprland",
                            icon: "\uf2f5",
                            accent: Colors.primary,
                            destructive: false,
                            confirm: true,
                            cmd: ["hyprctl", "dispatch", "hl.dsp.exit()"]
                        }
                    ]

                    Rectangle {
                        property bool armed: panel.pendingId === modelData.id

                        Layout.fillWidth: true
                        height: 62
                        radius: armed ? 14 : 18
                        color: armed
                               ? (modelData.destructive ? Qt.alpha(Colors.urgent, 0.25) : Colors.primaryContainer)
                               : (actMa.containsMouse
                                  ? (modelData.destructive ? Qt.alpha(Colors.urgent, 0.16) : Qt.alpha(Colors.primaryContainer, 0.70))
                                  : Colors.bgAlt)
                        border.color: armed
                                      ? modelData.accent
                                      : (actMa.containsMouse
                                         ? Qt.alpha(modelData.accent, 0.55)
                                         : Qt.alpha(Colors.fg, 0.12))
                        border.width: armed ? 1.5 : 1

                        Behavior on radius { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        Behavior on color { ColorAnimation { duration: 140 } }
                        Behavior on border.color { ColorAnimation { duration: 140 } }

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: 10
                            spacing: 10

                            Rectangle {
                                width: 34
                                height: 34
                                radius: 17
                                color: (parent.parent.armed || actMa.containsMouse)
                                       ? modelData.accent
                                       : (modelData.destructive ? Qt.alpha(Colors.urgent, 0.18) : Qt.alpha(Colors.primaryContainer, 0.70))

                                Behavior on color { ColorAnimation { duration: 140 } }

                                Text {
                                    anchors.centerIn: parent
                                    text: modelData.icon
                                    font.family: "MesloLGLDZ Nerd Font"
                                    color: (parent.parent.parent.armed || actMa.containsMouse) ? Colors.bg : modelData.accent
                                    font.pixelSize: 13
                                }
                            }

                            ColumnLayout {
                                spacing: 1
                                Layout.fillWidth: true

                                Text {
                                    text: modelData.title
                                    color: Colors.fg
                                    font.pixelSize: 12
                                    font.bold: true
                                }

                                Text {
                                    text: parent.parent.parent.armed ? "Click again" : modelData.sub
                                    color: parent.parent.parent.armed ? modelData.accent : Qt.alpha(Colors.fg, 0.55)
                                    font.pixelSize: 9
                                    font.bold: parent.parent.parent.armed
                                }
                            }
                        }

                        MouseArea {
                            id: actMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.triggerAction(modelData)
                        }
                    }
                }
            }

            // --- Inline Confirmation Banner ---
            Rectangle {
                visible: panel.pendingId !== ""
                Layout.fillWidth: true
                height: 44
                radius: 14
                color: panel.pendingColor === Colors.urgent ? Qt.alpha(Colors.urgent, 0.14) : Qt.alpha(Colors.primaryContainer, 0.55)
                border.color: panel.pendingColor
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 8
                    spacing: 8

                    Text {
                        text: "\uf071"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: panel.pendingColor
                        font.pixelSize: 12
                    }

                    Text {
                        text: panel.pendingLabel + "?"
                        color: Colors.fg
                        font.pixelSize: 11
                        font.bold: true
                        Layout.fillWidth: true
                    }

                    Rectangle {
                        height: 28
                        implicitWidth: cancelTxt.implicitWidth + 18
                        radius: 10
                        color: cancelConfMa.containsMouse ? Colors.primaryContainer : Colors.bgAlt
                        border.color: cancelConfMa.containsMouse ? Qt.alpha(Colors.primary, 0.45) : Qt.alpha(Colors.fg, 0.12)
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: 130 } }

                        Text {
                            id: cancelTxt
                            anchors.centerIn: parent
                            text: "No"
                            color: cancelConfMa.containsMouse ? Colors.primary : Colors.fg
                            font.pixelSize: 10
                            font.bold: true
                        }

                        MouseArea {
                            id: cancelConfMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.clearPending()
                        }
                    }

                    Rectangle {
                        height: 28
                        implicitWidth: yesTxt.implicitWidth + 20
                        radius: 10
                        color: panel.pendingColor

                        Text {
                            id: yesTxt
                            anchors.centerIn: parent
                            text: "Confirm"
                            color: Colors.bg
                            font.pixelSize: 10
                            font.bold: true
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: panel.confirmPending()
                        }
                    }
                }
            }

            // --- Footer Row: UEFI Reboot & Close ---
            RowLayout {
                Layout.fillWidth: true
                spacing: 8

                Rectangle {
                    property bool armed: panel.pendingId === "bios"
                    Layout.fillWidth: true
                    height: 36
                    radius: 12
                    color: armed ? Qt.alpha(Colors.primaryContainer, 0.85) : (biosMa.containsMouse ? Qt.alpha(Colors.primaryContainer, 0.65) : Colors.bgAlt)
                    border.color: armed ? Colors.primary : (biosMa.containsMouse ? Qt.alpha(Colors.primary, 0.35) : Qt.alpha(Colors.fg, 0.12))
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: 130 } }

                    Row {
                        anchors.centerIn: parent
                        spacing: 6

                        Text {
                            text: "\uf013"
                            font.family: "MesloLGLDZ Nerd Font"
                            color: (parent.parent.armed || biosMa.containsMouse) ? Colors.primary : Qt.alpha(Colors.fg, 0.78)
                            font.pixelSize: 11
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: parent.parent.armed ? "Confirm BIOS?" : "Reboot to BIOS"
                            color: parent.parent.armed ? Colors.primary : Qt.alpha(Colors.fg, 0.85)
                            font.pixelSize: 10
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: biosMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.triggerAction({
                            id: "bios",
                            title: "Reboot to BIOS",
                            accent: Colors.primary,
                            confirm: true,
                            cmd: ["systemctl", "reboot", "--firmware-setup"]
                        })
                    }
                }

                Rectangle {
                    Layout.preferredWidth: 82
                    height: 36
                    radius: 12
                    color: footCancelMa.containsMouse ? Colors.primaryContainer : Colors.bgAlt
                    border.color: footCancelMa.containsMouse ? Qt.alpha(Colors.primary, 0.45) : Qt.alpha(Colors.fg, 0.12)
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: 130 } }

                    Text {
                        anchors.centerIn: parent
                        text: "Cancel"
                        color: footCancelMa.containsMouse ? Colors.primary : Colors.fg
                        font.pixelSize: 10
                        font.bold: true
                    }

                    MouseArea {
                        id: footCancelMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.open = false
                    }
                }
            }
        }
    }
}
