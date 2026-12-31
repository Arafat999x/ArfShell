import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

DesktopWidgetFrame {
    id: widget

    property int cpuPercent: 0
    property int ramPercent: 0
    property int gpuPercent: 0
    property bool gpuAvailable: false
    property string ramText: "0.0 / 0.0G"
    property string uptimeText: "0m"
    property real prevCpuTotal: 0
    property real prevCpuIdle: 0
    property bool hasCpuBaseline: false

    stateFileName: "desktop-widget-state.json"
    layerNamespace: "quickshell-desktop-widget"
    widgetVisible: Settings.showDesktopWidget
    showHeader: true
    widgetTitle: "System"
    widgetIcon: "\uf108"
    dragHeaderOnly: false
    keyboardFocusActive: false

    defaultAnchor: "bottom-right"
    defaultOffsetX: 16
    defaultOffsetY: 16
    defaultWidth: 264
    defaultHeight: 196
    minWidth: 220
    maxWidth: 480
    minHeight: 176
    maxHeight: 340

    headerExtraData: Rectangle {
        implicitWidth: uptimeRow.implicitWidth + 14
        implicitHeight: 20
        radius: 10
        color: Qt.alpha(Colors.bgAlt, 0.85)
        border.color: Qt.alpha(Colors.fg, 0.12)
        border.width: 1

        Row {
            id: uptimeRow
            anchors.centerIn: parent
            spacing: 5

            Text {
                text: "\uf017"
                font.family: "MesloLGLDZ Nerd Font"
                font.pixelSize: 10
                color: Colors.primary
                anchors.verticalCenter: parent.verticalCenter
            }

            Text {
                text: widget.uptimeText
                font.family: "MesloLGLDZ Nerd Font"
                font.pixelSize: 10
                color: Qt.alpha(Colors.fg, 0.80)
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    Process {
        id: statsProc
        running: false
        command: [
            "sh", "-c",
            "cpu=$(awk '/^cpu /{tot=0; for(i=2;i<=NF;i++) tot+=$i; idle=$5+$6; printf \"%s:%s\", tot, idle; exit}' /proc/stat); " +
            "ram=$(awk '/MemTotal/{t=$2} /MemAvailable/{a=$2} END{u=t-a; p=(t>0)?int(u*100/t):0; printf \"%d:%.1f/%.1fG\", p, u/1048576, t/1048576}' /proc/meminfo); " +
            "up=$(awk '{s=int($1); d=int(s/86400); h=int((s%86400)/3600); m=int((s%3600)/60); if(d>0) printf \"%dd %dh\", d, h; else if(h>0) printf \"%dh %dm\", h, m; else printf \"%dm\", m}' /proc/uptime); " +
            "gpu=\"N/A\"; " +
            "for f in /sys/class/drm/card*/device/gpu_busy_percent; do " +
            "if [ -r \"$f\" ]; then v=$(cat \"$f\" 2>/dev/null | tr -d '[:space:]'); if [ -n \"$v\" ]; then gpu=\"$v\"; break; fi; fi; " +
            "done; " +
            "if [ \"$gpu\" = \"N/A\" ] && command -v nvidia-smi >/dev/null 2>&1; then " +
            "v=$(nvidia-smi --query-gpu=utilization.gpu --format=csv,noheader,nounits 2>/dev/null | head -n 1 | tr -d '[:space:]'); if [ -n \"$v\" ]; then gpu=\"$v\"; fi; " +
            "fi; " +
            "printf '%s|%s|%s|%s\\n' \"$cpu\" \"$ram\" \"$up\" \"$gpu\""
        ]
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim().split("|")
                if (p.length < 3) return

                const cpuParts = (p[0] || "").split(":")
                if (cpuParts.length === 2) {
                    const tot = Number(cpuParts[0]) || 0
                    const idle = Number(cpuParts[1]) || 0
                    if (widget.prevCpuTotal > 0 && tot > widget.prevCpuTotal) {
                        const dt = tot - widget.prevCpuTotal
                        const di = idle - widget.prevCpuIdle
                        widget.cpuPercent = Math.max(0, Math.min(100, Math.round((1 - di / dt) * 100)))
                    } else if (!widget.hasCpuBaseline) {
                        fastInitTimer.restart()
                    }
                    widget.hasCpuBaseline = true
                    widget.prevCpuTotal = tot
                    widget.prevCpuIdle = idle
                }

                const ramParts = (p[1] || "").split(":")
                if (ramParts.length === 2) {
                    widget.ramPercent = Math.max(0, Math.min(100, Number(ramParts[0]) || 0))
                    widget.ramText = ramParts[1]
                }

                widget.uptimeText = p[2] || "0m"

                if (p.length >= 4) {
                    const gpuRaw = (p[3] || "").trim()
                    const gpuNum = Number(gpuRaw)
                    if (gpuRaw !== "" && gpuRaw !== "N/A" && isFinite(gpuNum)) {
                        widget.gpuAvailable = true
                        widget.gpuPercent = Math.max(0, Math.min(100, Math.round(gpuNum)))
                    } else {
                        widget.gpuAvailable = false
                        widget.gpuPercent = 0
                    }
                }
            }
        }
    }

    Timer {
        id: fastInitTimer
        interval: 350
        repeat: false
        onTriggered: {
            if (!statsProc.running) statsProc.running = true
        }
    }

    Timer {
        interval: 2000
        running: widget.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!statsProc.running) statsProc.running = true
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "\uf2db"
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: 11
                    color: widget.cpuPercent > 80 ? Colors.urgent : Colors.primary
                }

                Text {
                    text: "CPU"
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: 11
                    color: Qt.alpha(Colors.fg, 0.72)
                    Layout.fillWidth: true
                }

                Text {
                    text: widget.cpuPercent + "%"
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: 11
                    font.bold: true
                    color: widget.cpuPercent > 80 ? Colors.urgent : Colors.fg
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 5
                radius: 3
                color: Qt.alpha(Colors.bgAlt, 0.90)

                Rectangle {
                    width: parent.width * (widget.cpuPercent / 100)
                    height: parent.height
                    radius: 3
                    color: widget.cpuPercent > 80 ? Colors.urgent : Colors.primary

                    Behavior on width {
                        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "\uf233"
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: 11
                    color: widget.ramPercent > 85 ? Colors.urgent : Colors.primary
                }

                Text {
                    text: "RAM"
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: 11
                    color: Qt.alpha(Colors.fg, 0.72)
                    Layout.fillWidth: true
                }

                Text {
                    text: widget.ramText + " · " + widget.ramPercent + "%"
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: 10
                    font.bold: true
                    color: widget.ramPercent > 85 ? Colors.urgent : Colors.fg
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 5
                radius: 3
                color: Qt.alpha(Colors.bgAlt, 0.90)

                Rectangle {
                    width: parent.width * (widget.ramPercent / 100)
                    height: parent.height
                    radius: 3
                    color: widget.ramPercent > 85 ? Colors.urgent : Colors.primary

                    Behavior on width {
                        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 5

            RowLayout {
                Layout.fillWidth: true
                spacing: 6

                Text {
                    text: "\uf26c"
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: 11
                    color: (widget.gpuAvailable && widget.gpuPercent > 80) ? Colors.urgent : Colors.primary
                }

                Text {
                    text: "GPU"
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: 11
                    color: Qt.alpha(Colors.fg, 0.72)
                    Layout.fillWidth: true
                }

                Text {
                    text: widget.gpuAvailable ? (widget.gpuPercent + "%") : "N/A"
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: 11
                    font.bold: true
                    color: (widget.gpuAvailable && widget.gpuPercent > 80)
                           ? Colors.urgent
                           : (widget.gpuAvailable ? Colors.fg : Qt.alpha(Colors.fg, 0.5))
                }
            }

            Rectangle {
                Layout.fillWidth: true
                height: 5
                radius: 3
                color: Qt.alpha(Colors.bgAlt, 0.90)

                Rectangle {
                    width: widget.gpuAvailable ? parent.width * (widget.gpuPercent / 100) : 0
                    height: parent.height
                    radius: 3
                    color: (widget.gpuAvailable && widget.gpuPercent > 80) ? Colors.urgent : Colors.primary

                    Behavior on width {
                        NumberAnimation { duration: 280; easing.type: Easing.OutCubic }
                    }
                }
            }
        }

        Item {
            Layout.fillHeight: true
            Layout.minimumHeight: 0
        }
    }
}
