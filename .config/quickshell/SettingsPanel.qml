import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

PanelWindow {
    id: panel

    readonly property bool isOpen: Settings.settingsOpen

    // Display state
    property var monitors: []
    property int selectedMonitorIdx: 0
    property string selectedResolution: ""
    property string selectedRefresh: ""
    property real selectedScale: 1
    property var resolutionList: []
    property var refreshList: []
    readonly property var scalePresets: [0.75, 1, 1.25, 1.5, 1.75, 2]

    // Revert / toast state
    property bool revertActive: false
    property int revertSeconds: 10
    property bool useCustomMode: false
    property string customModeText: ""
    property string previousMonitorName: ""
    property string previousMonitorMode: ""
    property string previousMonitorPos: "auto"
    property real previousMonitorScale: 1
    property string pendingMonitorName: ""
    property string pendingMonitorMode: ""
    property string pendingMonitorPos: "auto"
    property real pendingMonitorScale: 1
    property string pendingStdout: ""
    property string pendingStderr: ""
    property string revertStdout: ""
    property string revertStderr: ""
    property string monitorsLuaStderr: ""
    property bool activeActionIsRevert: false
    property bool activeActionUsedFallback: false
    property string toastMessage: ""
    property bool toastIsError: false

    readonly property var savedGoodModeForCurrent: {
        const mon = panel.currentMonitor
        if (!mon || !Settings.lastGoodMonitorModes) return null
        return Settings.lastGoodMonitorModes[mon.name] || null
    }
    readonly property bool canRevertCurrent: panel.previousMonitorMode !== "" || panel.savedGoodModeForCurrent !== null

    readonly property var currentMonitor: (monitors.length > 0 && selectedMonitorIdx >= 0 && selectedMonitorIdx < monitors.length)
                                          ? monitors[selectedMonitorIdx]
                                          : null

    visible: isOpen || revertActive

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    exclusiveZone: 0
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: isOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    WlrLayershell.namespace: "quickshell-settings"

    onIsOpenChanged: {
        if (isOpen) {
            refreshMonitors()
            keyHost.forceActiveFocus()
        }
    }

    function showToast(msg, isErr) {
        panel.toastMessage = msg
        panel.toastIsError = !!isErr
        toastTimer.restart()
    }

    function refreshMonitors() {
        monitorsProc.running = false
        monitorsProc.running = true
    }

    function rebuildModeOptions(keepSelection) {
        const mon = panel.currentMonitor
        if (!mon) {
            panel.resolutionList = []
            panel.refreshList = []
            panel.selectedResolution = ""
            panel.selectedRefresh = ""
            return
        }

        const rawModes = Array.isArray(mon.availableModes) ? mon.availableModes : []
        const resSet = {}
        const resArr = []
        for (let i = 0; i < rawModes.length; i++) {
            const m = String(rawModes[i]).match(/^(\d+x\d+)@([0-9.]+)Hz$/i)
            if (!m) continue
            const res = m[1]
            if (!resSet[res]) {
                resSet[res] = true
                resArr.push(res)
            }
        }
        panel.resolutionList = resArr

        const curRes = mon.width + "x" + mon.height
        if (!keepSelection || resArr.indexOf(panel.selectedResolution) === -1) {
            panel.selectedResolution = resArr.indexOf(curRes) !== -1
                                       ? curRes
                                       : (resArr.length > 0 ? resArr[0] : "")
        }

        panel.rebuildRefreshOptions(keepSelection)

        if (!keepSelection && typeof mon.scale === "number" && isFinite(mon.scale)) {
            panel.selectedScale = Number(mon.scale.toFixed(2))
        }
    }

    function rebuildRefreshOptions(keepSelection) {
        const mon = panel.currentMonitor
        if (!mon || panel.selectedResolution === "") {
            panel.refreshList = []
            panel.selectedRefresh = ""
            return
        }

        const rawModes = Array.isArray(mon.availableModes) ? mon.availableModes : []
        const hzSet = {}
        const hzArr = []
        for (let i = 0; i < rawModes.length; i++) {
            const m = String(rawModes[i]).match(/^(\d+x\d+)@([0-9.]+)Hz$/i)
            if (!m || m[1] !== panel.selectedResolution) continue
            const hz = m[2]
            if (!hzSet[hz]) {
                hzSet[hz] = true
                hzArr.push(hz)
            }
        }
        hzArr.sort((a, b) => Number(b) - Number(a))
        panel.refreshList = hzArr

        const curHz = Number(mon.refreshRate || 60).toFixed(2)
        if (!keepSelection || hzArr.indexOf(panel.selectedRefresh) === -1) {
            panel.selectedRefresh = hzArr.indexOf(curHz) !== -1
                                    ? curHz
                                    : (hzArr.length > 0 ? hzArr[0] : curHz)
        }
    }

    function escapeLuaString(val) {
        return String(val === undefined || val === null ? "" : val)
            .replace(/\\/g, "\\\\")
            .replace(/"/g, "\\\"")
            .replace(/\r/g, "\\r")
            .replace(/\n/g, "\\n")
    }

    function buildMonitorsLuaContent(outputName, modeStr, posStr, scaleVal) {
        const outEsc = panel.escapeLuaString(outputName)
        const modeEsc = panel.escapeLuaString(modeStr)
        const posEsc = panel.escapeLuaString(posStr || "auto")
        const numScale = Number(scaleVal)
        const safeScale = (isFinite(numScale) && numScale > 0) ? String(numScale) : "1"
        return 'hl.monitor({\n'
            + '    output   = "' + outEsc + '",\n'
            + '    mode     = "' + modeEsc + '",\n'
            + '    position = "' + posEsc + '",\n'
            + '    scale    = "' + safeScale + '",\n'
            + '})\n'
    }

    function writeMonitorsLua(outputName, modeStr, posStr, scaleVal) {
        const luaContent = panel.buildMonitorsLuaContent(outputName, modeStr, posStr, scaleVal)
        panel.monitorsLuaStderr = ""
        monitorsLuaProc.running = false
        monitorsLuaProc.command = [
            "sh", "-c",
            'dir="$HOME/.config/hypr"; cfg="$dir/monitors.lua"; bak="$dir/.monitors.lua.bak"; tmp="$dir/.monitors.lua.tmp.$$"; ' +
            'mkdir -p "$dir" && ' +
            'if [ -f "$cfg" ]; then cp -f -- "$cfg" "$bak"; else rm -f -- "$bak"; : > "$bak.absent"; fi && ' +
            'if [ -f "$cfg" ]; then rm -f -- "$bak.absent"; fi && ' +
            'printf "%s" "$1" > "$tmp" && mv -f -- "$tmp" "$cfg"',
            "_",
            luaContent
        ]
        monitorsLuaProc.running = true
    }

    function restoreMonitorsLua(outputName, modeStr, posStr, scaleVal) {
        const fallbackContent = (outputName !== "" && modeStr !== "")
                                ? panel.buildMonitorsLuaContent(outputName, modeStr, posStr, scaleVal)
                                : ""
        panel.monitorsLuaStderr = ""
        monitorsLuaProc.running = false
        monitorsLuaProc.command = [
            "sh", "-c",
            'dir="$HOME/.config/hypr"; cfg="$dir/monitors.lua"; bak="$dir/.monitors.lua.bak"; ' +
            'if [ -f "$bak" ]; then mkdir -p "$dir" && cp -f -- "$bak" "$cfg" && rm -f -- "$bak" "$bak.absent"; ' +
            'elif [ -f "$bak.absent" ]; then rm -f -- "$cfg" "$bak.absent"; ' +
            'elif [ -n "$1" ]; then tmp="$dir/.monitors.lua.tmp.$$"; mkdir -p "$dir" && printf "%s" "$1" > "$tmp" && mv -f -- "$tmp" "$cfg"; fi',
            "_",
            fallbackContent
        ]
        monitorsLuaProc.running = true
    }

    function buildEvalCommand(outputName, modeStr, posStr, scaleVal) {
        const outEsc = panel.escapeLuaString(outputName)
        const modeEsc = panel.escapeLuaString(modeStr)
        const posEsc = panel.escapeLuaString(posStr || "auto")
        const numScale = Number(scaleVal)
        const safeScale = (isFinite(numScale) && numScale > 0) ? numScale : 1
        const expr = 'hl.monitor({ output = "' + outEsc + '", mode = "' + modeEsc + '", position = "' + posEsc + '", scale = ' + safeScale + ' })'
        return ["hyprctl", "eval", expr]
    }

    function buildKeywordCommand(outputName, modeStr, posStr, scaleVal) {
        const numScale = Number(scaleVal)
        const safeScale = (isFinite(numScale) && numScale > 0) ? numScale : 1
        const rule = String(outputName) + "," + String(modeStr) + "," + String(posStr || "auto") + "," + safeScale
        return ["hyprctl", "keyword", "monitor", rule]
    }

    function executeMonitorApply(outputName, modeStr, posStr, scaleVal, isRevert, useFallback) {
        panel.activeActionIsRevert = !!isRevert
        panel.activeActionUsedFallback = !!useFallback
        panel.pendingStdout = ""
        panel.pendingStderr = ""
        applyProc.running = false
        applyProc.command = useFallback
                            ? panel.buildKeywordCommand(outputName, modeStr, posStr, scaleVal)
                            : panel.buildEvalCommand(outputName, modeStr, posStr, scaleVal)
        applyProc.running = true
    }

    function applyMonitorMode() {
        const mon = panel.currentMonitor
        if (!mon) {
            showToast("No monitor detected", true)
            return
        }

        const modeStr = panel.useCustomMode
                        ? panel.customModeText.trim()
                        : (panel.selectedResolution !== "" && panel.selectedRefresh !== ""
                           ? (panel.selectedResolution + "@" + panel.selectedRefresh)
                           : "")

        if (modeStr === "") {
            showToast("No valid monitor mode selected", true)
            return
        }

        const curHz = Number(mon.refreshRate || 60).toFixed(2)
        const curScale = (typeof mon.scale === "number" && isFinite(mon.scale) && mon.scale > 0) ? mon.scale : 1
        panel.previousMonitorName = String(mon.name)
        panel.previousMonitorMode = mon.width + "x" + mon.height + "@" + curHz
        panel.previousMonitorPos = "auto"
        panel.previousMonitorScale = curScale

        panel.pendingMonitorName = String(mon.name)
        panel.pendingMonitorMode = modeStr
        panel.pendingMonitorPos = "auto"
        panel.pendingMonitorScale = panel.selectedScale

        panel.executeMonitorApply(
            panel.pendingMonitorName,
            panel.pendingMonitorMode,
            panel.pendingMonitorPos,
            panel.pendingMonitorScale,
            false,
            false
        )
    }

    function keepMonitorMode() {
        revertTimer.stop()
        panel.revertActive = false
        if (panel.pendingMonitorName !== "" && panel.pendingMonitorMode !== "") {
            Settings.setLastGoodMonitorMode(panel.pendingMonitorName, {
                mode: panel.pendingMonitorMode,
                position: panel.pendingMonitorPos || "auto",
                scale: panel.pendingMonitorScale
            })
        }
        showToast("Display settings saved for " + panel.pendingMonitorName, false)
        refreshMonitors()
    }

    function revertMonitorMode() {
        revertTimer.stop()
        panel.revertActive = false

        let targetName = panel.previousMonitorName
        let targetMode = panel.previousMonitorMode
        let targetPos = panel.previousMonitorPos || "auto"
        let targetScale = panel.previousMonitorScale

        if (targetMode === "" && panel.savedGoodModeForCurrent && panel.currentMonitor) {
            targetName = String(panel.currentMonitor.name)
            targetMode = String(panel.savedGoodModeForCurrent.mode || "")
            targetPos = String(panel.savedGoodModeForCurrent.position || "auto")
            targetScale = Number(panel.savedGoodModeForCurrent.scale || 1)
        }

        if (targetName === "" || targetMode === "") {
            showToast("No previous mode recorded to revert to", true)
            return
        }

        panel.pendingMonitorName = targetName
        panel.pendingMonitorMode = targetMode
        panel.pendingMonitorPos = targetPos
        panel.pendingMonitorScale = targetScale

        panel.restoreMonitorsLua(targetName, targetMode, targetPos, targetScale)
        panel.executeMonitorApply(targetName, targetMode, targetPos, targetScale, true, false)
    }

    Timer {
        id: revertTimer
        interval: 1000
        repeat: true
        onTriggered: {
            panel.revertSeconds -= 1
            if (panel.revertSeconds <= 0) {
                panel.revertMonitorMode()
            }
        }
    }

    Timer {
        id: toastTimer
        interval: 4000
        repeat: false
        onTriggered: panel.toastMessage = ""
    }

    Process {
        id: monitorsProc
        running: false
        command: ["hyprctl", "-j", "monitors"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    if (Array.isArray(data)) {
                        panel.monitors = data
                        if (panel.selectedMonitorIdx >= data.length) {
                            panel.selectedMonitorIdx = 0
                        }
                        panel.rebuildModeOptions(false)
                    }
                } catch (e) {
                    panel.showToast("Failed to parse hyprctl monitors", true)
                }
            }
        }
    }

    Process {
        id: applyProc
        running: false
        stdout: StdioCollector {
            onStreamFinished: panel.pendingStdout = (text || "").trim()
        }
        stderr: StdioCollector {
            onStreamFinished: panel.pendingStderr = (text || "").trim()
        }
        onExited: (exitCode, exitStatus) => {
            const out = panel.pendingStdout
            const err = panel.pendingStderr
            const combined = (out + " " + err).trim()
            const unknownReq = combined.toLowerCase().indexOf("unknown request") !== -1

            if (!panel.activeActionUsedFallback && unknownReq) {
                panel.executeMonitorApply(
                    panel.pendingMonitorName,
                    panel.pendingMonitorMode,
                    panel.pendingMonitorPos,
                    panel.pendingMonitorScale,
                    panel.activeActionIsRevert,
                    true
                )
                return
            }

            const okOutput = (out === "" || out.toLowerCase() === "ok")
            if (exitCode === 0 && okOutput && err === "") {
                if (panel.activeActionIsRevert) {
                    panel.showToast("Reverted " + panel.pendingMonitorName + " to " + panel.pendingMonitorMode, false)
                    panel.refreshMonitors()
                } else {
                    panel.writeMonitorsLua(
                        panel.pendingMonitorName,
                        panel.pendingMonitorMode,
                        panel.pendingMonitorPos,
                        panel.pendingMonitorScale
                    )
                    panel.revertSeconds = 10
                    panel.revertActive = true
                    revertTimer.restart()
                    panel.showToast("Applied " + panel.pendingMonitorName + " " + panel.pendingMonitorMode + " — keep within 10s", false)
                }
            } else {
                const detail = [
                    out !== "" ? ("stdout: " + out) : "",
                    err !== "" ? ("stderr: " + err) : "",
                    (out === "" && err === "") ? ("exit code " + exitCode) : ""
                ].filter(s => s !== "").join(" | ")
                panel.showToast("Display command failed (" + detail + ")", true)
            }
        }
    }

    Process {
        id: monitorsLuaProc
        running: false
        stderr: StdioCollector {
            onStreamFinished: panel.monitorsLuaStderr = (text || "").trim()
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                const detail = panel.monitorsLuaStderr !== "" ? panel.monitorsLuaStderr : ("exit code " + exitCode)
                panel.showToast("Failed to update monitors.lua (" + detail + ")", true)
            }
        }
    }

    // Inline toggle switch component
    component SettingSwitch: Rectangle {
        id: sw
        property bool checked: false
        signal toggled()

        implicitWidth: 40
        implicitHeight: 22
        radius: 11
        color: checked ? Colors.primary : Qt.alpha(Colors.bgAlt, 0.95)
        border.color: checked ? Colors.primary : Qt.alpha(Colors.fg, 0.22)
        border.width: 1

        Behavior on color { ColorAnimation { duration: 140 } }

        Rectangle {
            width: 16
            height: 16
            radius: 8
            y: 3
            x: sw.checked ? (sw.width - width - 3) : 3
            color: sw.checked ? Colors.bg : Qt.alpha(Colors.fg, 0.78)

            Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        }

        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: sw.toggled()
        }
    }

    component SectionHeader: Text {
        font.family: "MesloLGLDZ Nerd Font"
        font.pixelSize: 10
        font.bold: true
        color: Colors.primary
        Layout.topMargin: 4
    }

    component ToggleRow: RowLayout {
        id: tr
        property string icon: ""
        property string label: ""
        property string subtitle: ""
        property bool checked: false
        signal toggled()

        Layout.fillWidth: true
        spacing: 10

        Rectangle {
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28
            radius: 8
            color: tr.checked ? Qt.alpha(Colors.primary, 0.16) : Qt.alpha(Colors.bgAlt, 0.85)
            border.color: tr.checked ? Qt.alpha(Colors.primary, 0.35) : Qt.alpha(Colors.fg, 0.10)
            border.width: 1

            Text {
                anchors.centerIn: parent
                text: tr.icon
                font.family: "MesloLGLDZ Nerd Font"
                font.pixelSize: 12
                color: tr.checked ? Colors.primary : Qt.alpha(Colors.fg, 0.65)
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1

            Text {
                text: tr.label
                font.family: "MesloLGLDZ Nerd Font"
                font.pixelSize: 12
                font.bold: true
                color: Colors.fg
            }

            Text {
                visible: tr.subtitle !== ""
                text: tr.subtitle
                font.family: "MesloLGLDZ Nerd Font"
                font.pixelSize: 10
                color: Qt.alpha(Colors.fg, 0.56)
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
        }

        SettingSwitch {
            checked: tr.checked
            onToggled: tr.toggled()
        }
    }

    component ChipButton: Rectangle {
        id: chip
        property string label: ""
        property bool active: false
        signal clicked()

        implicitWidth: Math.max(54, chipLbl.implicitWidth + 18)
        implicitHeight: 28
        radius: 8
        color: active
               ? Colors.primary
               : (chipMa.containsMouse ? Qt.alpha(Colors.primaryContainer, 0.72) : Qt.alpha(Colors.bgAlt, 0.85))
        border.color: active ? Colors.primary : Qt.alpha(Colors.fg, 0.14)
        border.width: 1

        Behavior on color { ColorAnimation { duration: 120 } }

        Text {
            id: chipLbl
            anchors.centerIn: parent
            text: chip.label
            font.family: "MesloLGLDZ Nerd Font"
            font.pixelSize: 11
            font.bold: chip.active
            color: chip.active ? Colors.bg : Qt.alpha(Colors.fg, 0.88)
        }

        MouseArea {
            id: chipMa
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    Item {
        id: keyHost
        anchors.fill: parent
        focus: panel.isOpen
        Keys.onEscapePressed: {
            if (panel.isOpen) Settings.settingsOpen = false
        }

        // Click-away backdrop
        Rectangle {
            anchors.fill: parent
            visible: panel.isOpen
            color: Qt.alpha("#000000", 0.34)

            MouseArea {
                anchors.fill: parent
                onClicked: Settings.settingsOpen = false
            }
        }

        // Main settings card
        Rectangle {
            id: card
            visible: panel.isOpen
            anchors.centerIn: parent
            width: Math.min(480, Math.max(360, parent.width - 48))
            height: Math.min(640, parent.height - 80)
            radius: 20
            color: Qt.alpha(Colors.bg, 0.94)
            border.color: Qt.alpha(Colors.primary, 0.28)
            border.width: 1
            clip: true

            MouseArea {
                anchors.fill: parent
                onClicked: {} // prevent backdrop click-through
            }

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 76
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.alpha(Colors.primary, 0.12) }
                    GradientStop { position: 1.0; color: Qt.alpha(Colors.bg, 0.0) }
                }
            }

            ColumnLayout {
                anchors {
                    fill: parent
                    margins: 18
                }
                spacing: 12

                // Title bar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 10

                    Rectangle {
                        Layout.preferredWidth: 32
                        Layout.preferredHeight: 32
                        radius: 10
                        color: Qt.alpha(Colors.primaryContainer, 0.72)
                        border.color: Qt.alpha(Colors.primary, 0.36)
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "\uf013"
                            font.family: "MesloLGLDZ Nerd Font"
                            font.pixelSize: 15
                            color: Colors.primary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 1

                        Text {
                            text: "Shell Settings"
                            font.family: "MesloLGLDZ Nerd Font"
                            font.pixelSize: 14
                            font.bold: true
                            color: Colors.fg
                        }

                        Text {
                            text: "Widgets, bar layout & display"
                            font.family: "MesloLGLDZ Nerd Font"
                            font.pixelSize: 10
                            color: Qt.alpha(Colors.fg, 0.56)
                        }
                    }

                    Rectangle {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 8
                        color: closeMa.containsMouse ? Qt.alpha(Colors.urgent, 0.20) : Qt.alpha(Colors.bgAlt, 0.85)
                        border.color: closeMa.containsMouse ? Qt.alpha(Colors.urgent, 0.45) : Qt.alpha(Colors.fg, 0.14)
                        border.width: 1

                        Text {
                            anchors.centerIn: parent
                            text: "\uf00d"
                            font.family: "MesloLGLDZ Nerd Font"
                            font.pixelSize: 12
                            color: closeMa.containsMouse ? Colors.urgent : Colors.fg
                        }

                        MouseArea {
                            id: closeMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Settings.settingsOpen = false
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.alpha(Colors.fg, 0.12)
                }

                // Revert countdown banner inside panel
                Rectangle {
                    visible: panel.revertActive
                    Layout.fillWidth: true
                    implicitHeight: revertRow.implicitHeight + 16
                    radius: 12
                    color: Qt.alpha(Colors.primaryContainer, 0.72)
                    border.color: Qt.alpha(Colors.primary, 0.50)
                    border.width: 1

                    RowLayout {
                        id: revertRow
                        anchors {
                            fill: parent
                            margins: 10
                        }
                        spacing: 8

                        Text {
                            text: "\uf071"
                            font.family: "MesloLGLDZ Nerd Font"
                            font.pixelSize: 13
                            color: Colors.primary
                        }

                        Text {
                            Layout.fillWidth: true
                            text: "Keep display mode? Reverting in " + panel.revertSeconds + "s"
                            font.family: "MesloLGLDZ Nerd Font"
                            font.pixelSize: 11
                            color: Colors.fg
                            wrapMode: Text.WordWrap
                        }

                        ChipButton {
                            label: "Revert"
                            active: false
                            onClicked: panel.revertMonitorMode()
                        }

                        ChipButton {
                            label: "Keep"
                            active: true
                            onClicked: panel.keepMonitorMode()
                        }
                    }
                }

                // Toast / error banner
                Rectangle {
                    visible: panel.toastMessage !== "" && !panel.revertActive
                    Layout.fillWidth: true
                    implicitHeight: toastLbl.implicitHeight + 14
                    radius: 10
                    color: panel.toastIsError
                           ? Qt.alpha(Colors.urgent, 0.18)
                           : Qt.alpha(Colors.bgAlt, 0.90)
                    border.color: panel.toastIsError
                                  ? Qt.alpha(Colors.urgent, 0.55)
                                  : Qt.alpha(Colors.primary, 0.30)
                    border.width: 1

                    Text {
                        id: toastLbl
                        anchors {
                            fill: parent
                            margins: 8
                        }
                        text: panel.toastMessage
                        font.family: "MesloLGLDZ Nerd Font"
                        font.pixelSize: 10
                        color: panel.toastIsError ? Colors.urgent : Colors.fg
                        wrapMode: Text.WordWrap
                    }
                }

                // Scrollable body
                Flickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: width
                    contentHeight: bodyCol.implicitHeight + 8
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: bodyCol
                        width: parent.width
                        spacing: 10

                        // --- WIDGETS ---
                        SectionHeader { text: "DESKTOP WIDGETS" }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: widgetsCol.implicitHeight + 20
                            radius: 14
                            color: Qt.alpha(Colors.bgAlt, 0.55)
                            border.color: Qt.alpha(Colors.fg, 0.10)
                            border.width: 1

                            ColumnLayout {
                                id: widgetsCol
                                anchors {
                                    fill: parent
                                    margins: 10
                                }
                                spacing: 10

                                ToggleRow {
                                    icon: "\uf108"
                                    label: "System Widget"
                                    subtitle: "CPU, RAM & uptime monitor"
                                    checked: Settings.showDesktopWidget
                                    onToggled: Settings.showDesktopWidget = !Settings.showDesktopWidget
                                }

                                ToggleRow {
                                    icon: "\uf017"
                                    label: "Clock Widget"
                                    subtitle: "Tabular desktop clock & date"
                                    checked: Settings.showClockWidget
                                    onToggled: Settings.showClockWidget = !Settings.showClockWidget
                                }

                                ToggleRow {
                                    icon: "\uf249"
                                    label: "Notes Widget"
                                    subtitle: "Auto-saved quick scratchpad"
                                    checked: Settings.showNotesWidget
                                    onToggled: Settings.showNotesWidget = !Settings.showNotesWidget
                                }

                                Rectangle {
                                    Layout.fillWidth: true
                                    height: 1
                                    color: Qt.alpha(Colors.fg, 0.08)
                                }

                                ToggleRow {
                                    icon: "\uf08d"
                                    label: "Pin Media Popup"
                                    subtitle: "Keep lyrics popup open"
                                    checked: Settings.mediaPopupPinned
                                    onToggled: Settings.mediaPopupPinned = !Settings.mediaPopupPinned
                                }

                                ToggleRow {
                                    icon: "\uf001"
                                    label: "Auto-Show Media Popup"
                                    subtitle: "Open popup on pill hover"
                                    checked: Settings.mediaPopupAutoShow
                                    onToggled: Settings.mediaPopupAutoShow = !Settings.mediaPopupAutoShow
                                }

                                ToggleRow {
                                    icon: "\uf065"
                                    label: "Fullscreen Auto-Hide"
                                    subtitle: "Hide widgets during fullscreen apps"
                                    checked: Settings.fullscreenAutoHide
                                    onToggled: Settings.fullscreenAutoHide = !Settings.fullscreenAutoHide
                                }
                            }
                        }

                        // --- TASKBAR & APPEARANCE ---
                        SectionHeader { text: "TASKBAR & APPEARANCE" }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: barCol.implicitHeight + 20
                            radius: 14
                            color: Qt.alpha(Colors.bgAlt, 0.55)
                            border.color: Qt.alpha(Colors.fg, 0.10)
                            border.width: 1

                            ColumnLayout {
                                id: barCol
                                anchors {
                                    fill: parent
                                    margins: 10
                                }
                                spacing: 10

                                Text {
                                    text: "Taskbar Edge"
                                    font.family: "MesloLGLDZ Nerd Font"
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: Colors.fg
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: [
                                            { key: "top", label: "Top" },
                                            { key: "bottom", label: "Bottom" },
                                            { key: "left", label: "Left" },
                                            { key: "right", label: "Right" }
                                        ]

                                        ChipButton {
                                            Layout.fillWidth: true
                                            label: modelData.label
                                            active: Settings.barEdge === modelData.key
                                            onClicked: Settings.barEdge = modelData.key
                                        }
                                    }
                                }

                                Text {
                                    text: "Bar Opacity / Blur Preset"
                                    font.family: "MesloLGLDZ Nerd Font"
                                    font.pixelSize: 11
                                    font.bold: true
                                    color: Colors.fg
                                    Layout.topMargin: 2
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: [
                                            { key: "frosted", label: "Frosted" },
                                            { key: "balanced", label: "Balanced" },
                                            { key: "solid", label: "Solid" }
                                        ]

                                        ChipButton {
                                            Layout.fillWidth: true
                                            label: modelData.label
                                            active: Settings.barOpacityPreset === modelData.key
                                            onClicked: Settings.barOpacityPreset = modelData.key
                                        }
                                    }
                                }
                            }
                        }

                        // --- DISPLAY ---
                        SectionHeader { text: "DISPLAY (HYPRLAND)" }

                        Rectangle {
                            Layout.fillWidth: true
                            implicitHeight: dispCol.implicitHeight + 20
                            radius: 14
                            color: Qt.alpha(Colors.bgAlt, 0.55)
                            border.color: Qt.alpha(Colors.fg, 0.10)
                            border.width: 1

                            ColumnLayout {
                                id: dispCol
                                anchors {
                                    fill: parent
                                    margins: 10
                                }
                                spacing: 8

                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Text {
                                        Layout.fillWidth: true
                                        text: panel.currentMonitor
                                              ? (panel.currentMonitor.name + " · " + panel.currentMonitor.width + "x" + panel.currentMonitor.height + " @ " + Number(panel.currentMonitor.refreshRate).toFixed(2) + "Hz")
                                              : "No monitor detected"
                                        font.family: "MesloLGLDZ Nerd Font"
                                        font.pixelSize: 11
                                        font.bold: true
                                        color: Colors.fg
                                        elide: Text.ElideRight
                                    }

                                    ChipButton {
                                        label: "\uf021"
                                        implicitWidth: 34
                                        onClicked: panel.refreshMonitors()
                                    }
                                }

                                // Monitor picker (supports single and multi-monitor setups)
                                Flow {
                                    visible: panel.monitors.length > 0
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: panel.monitors
                                        ChipButton {
                                            label: modelData.name
                                            active: panel.selectedMonitorIdx === index
                                            onClicked: {
                                                panel.selectedMonitorIdx = index
                                                panel.useCustomMode = false
                                                panel.rebuildModeOptions(false)
                                            }
                                        }
                                    }
                                }

                                Text {
                                    text: "Resolution"
                                    font.family: "MesloLGLDZ Nerd Font"
                                    font.pixelSize: 10
                                    color: Qt.alpha(Colors.fg, 0.65)
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: panel.resolutionList
                                        ChipButton {
                                            label: modelData
                                            active: panel.selectedResolution === modelData
                                            onClicked: {
                                                panel.selectedResolution = modelData
                                                panel.rebuildRefreshOptions(false)
                                            }
                                        }
                                    }
                                }

                                Text {
                                    text: "Refresh Rate (Hz)"
                                    font.family: "MesloLGLDZ Nerd Font"
                                    font.pixelSize: 10
                                    color: Qt.alpha(Colors.fg, 0.65)
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: panel.refreshList
                                        ChipButton {
                                            label: modelData + " Hz"
                                            active: panel.selectedRefresh === modelData
                                            onClicked: panel.selectedRefresh = modelData
                                        }
                                    }
                                }

                                Text {
                                    text: "Scale"
                                    font.family: "MesloLGLDZ Nerd Font"
                                    font.pixelSize: 10
                                    color: Qt.alpha(Colors.fg, 0.65)
                                }

                                Flow {
                                    Layout.fillWidth: true
                                    spacing: 6

                                    Repeater {
                                        model: panel.scalePresets
                                        ChipButton {
                                            label: modelData + "x"
                                            active: Math.abs(panel.selectedScale - modelData) < 0.01
                                            onClicked: panel.selectedScale = modelData
                                        }
                                    }
                                }

                                // Optional custom mode fallback
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    ChipButton {
                                        label: panel.useCustomMode ? "Use Reported Modes" : "Custom Mode"
                                        active: panel.useCustomMode
                                        onClicked: {
                                            panel.useCustomMode = !panel.useCustomMode
                                            if (panel.useCustomMode && panel.customModeText === "" && panel.selectedResolution !== "") {
                                                panel.customModeText = panel.selectedResolution + "@" + (panel.selectedRefresh || "60.00")
                                            }
                                        }
                                    }

                                    Rectangle {
                                        visible: panel.useCustomMode
                                        Layout.fillWidth: true
                                        implicitHeight: 28
                                        radius: 8
                                        color: Qt.alpha(Colors.bg, 0.72)
                                        border.color: customModeInput.activeFocus
                                                      ? Colors.primary
                                                      : Qt.alpha(Colors.fg, 0.16)
                                        border.width: 1

                                        TextInput {
                                            id: customModeInput
                                            anchors {
                                                fill: parent
                                                leftMargin: 8
                                                rightMargin: 8
                                            }
                                            verticalAlignment: Text.AlignVCenter
                                            text: panel.customModeText
                                            onTextEdited: panel.customModeText = text
                                            color: Colors.fg
                                            font.family: "MesloLGLDZ Nerd Font"
                                            font.pixelSize: 11
                                            selectByMouse: true
                                        }
                                    }
                                }

                                RowLayout {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 4
                                    spacing: 8

                                    ChipButton {
                                        visible: panel.canRevertCurrent
                                        label: "Revert to Previous"
                                        active: false
                                        onClicked: panel.revertMonitorMode()
                                    }

                                    Item { Layout.fillWidth: true }

                                    ChipButton {
                                        label: "Apply Display Mode"
                                        active: true
                                        onClicked: panel.applyMonitorMode()
                                    }
                                }
                            }
                        }

                        // --- ACTIONS ---
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.topMargin: 2
                            spacing: 8

                            ChipButton {
                                Layout.fillWidth: true
                                label: "Reset Widget Positions"
                                onClicked: {
                                    Settings.requestResetWidgets()
                                    panel.showToast("Widget positions reset to defaults", false)
                                }
                            }
                        }
                    }
                }
            }
        }

        // Floating revert prompt if panel was closed during countdown
        Rectangle {
            visible: panel.revertActive && !panel.isOpen
            anchors {
                top: parent.top
                horizontalCenter: parent.horizontalCenter
                topMargin: 52
            }
            width: Math.min(460, parent.width - 32)
            implicitHeight: floatingRevertRow.implicitHeight + 20
            radius: 14
            color: Qt.alpha(Colors.bg, 0.95)
            border.color: Qt.alpha(Colors.primary, 0.55)
            border.width: 1

            RowLayout {
                id: floatingRevertRow
                anchors {
                    fill: parent
                    margins: 10
                }
                spacing: 8

                Text {
                    text: "\uf071"
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: 13
                    color: Colors.primary
                }

                Text {
                    Layout.fillWidth: true
                    text: "Keep display mode? Reverting in " + panel.revertSeconds + "s"
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: 11
                    color: Colors.fg
                }

                ChipButton {
                    label: "Revert"
                    onClicked: panel.revertMonitorMode()
                }

                ChipButton {
                    label: "Keep"
                    active: true
                    onClicked: panel.keepMonitorMode()
                }
            }
        }
    }
}
