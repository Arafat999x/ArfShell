import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import Quickshell.Services.Mpris
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

Scope {
    id: barScope

    property bool dnd: false

    Loader {
        id: barLoader
        active: true
        sourceComponent: barWindowComponent
    }

    Connections {
        target: Settings
        function onBarEdgeChanged() {
            // Recreate the layer-shell PanelWindow cleanly so Wayland/Hyprland
            // drops all old anchors, margins, and cached layout geometry.
            barLoader.active = false
            reloadBarTimer.restart()
        }
    }

    Timer {
        id: reloadBarTimer
        interval: 30
        repeat: false
        onTriggered: barLoader.active = true
    }

    Component {
        id: barWindowComponent

        PanelWindow {
            id: root

            property bool muted: false
            property int volumePercent: 50
            property string clockText: ""
            property bool dnd: barScope.dnd
            onDndChanged: barScope.dnd = dnd

    readonly property MprisPlayer activePlayer: {
        const players = Mpris.players.values
        if (!players || players.length === 0) return null

        let best = players[0]
        let bestScore = -1
        for (let i = 0; i < players.length; i++) {
            const p = players[i]
            if (!p) continue
            let score = 0
            if (p.isPlaying) score += 100
            if ((p.trackArtUrl || "") !== "") score += 20
            if ((p.trackArtist || "").trim() !== "") score += 10
            if ((p.trackTitle || "").trim() !== "") score += 5
            if (score > bestScore) {
                bestScore = score
                best = p
            }
        }
        return best
    }

    readonly property bool isVertical: Settings.barIsVertical
    readonly property string barEdge: Settings.barEdge

    anchors {
        top: root.barEdge !== "bottom"
        bottom: root.barEdge !== "top"
        left: root.barEdge !== "right"
        right: root.barEdge !== "left"
    }

    margins {
        top: 0
        bottom: 0
        left: 0
        right: 0
    }

    implicitWidth: root.isVertical ? 40 : (root.screen ? root.screen.width : 0)
    implicitHeight: root.isVertical ? (root.screen ? root.screen.height : 0) : 40
    color: "transparent"
    exclusiveZone: 40
    WlrLayershell.keyboardFocus: calendarPopup.open ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onBarEdgeChanged: {
        anchors.top = false
        anchors.bottom = false
        anchors.left = false
        anchors.right = false
        anchors.top = (barEdge !== "bottom")
        anchors.bottom = (barEdge !== "top")
        anchors.left = (barEdge !== "right")
        anchors.right = (barEdge !== "left")
        margins.top = 0
        margins.bottom = 0
        margins.left = 0
        margins.right = 0
        exclusiveZone = 40
    }

    function closeOtherPopups(except) {
        if (except !== "media" && !mediaPopup.pinned) mediaPopup.open = false
        if (except !== "calendar") calendarPopup.open = false
        if (except !== "notifications") notificationPanel.open = false
        if (except !== "control") controlCenter.open = false
        if (except !== "power") powerMenu.open = false
        if (except !== "settings") Settings.settingsOpen = false
    }

    ControlCenter {
        id: controlCenter
        dnd: root.dnd
        onDndToggled: root.dnd = !root.dnd
        onOpenChanged: if (open) root.closeOtherPopups("control")
    }

    PowerMenu {
        id: powerMenu
        onOpenChanged: if (open) root.closeOtherPopups("power")
    }

    NotificationPanel {
        id: notificationPanel
        dnd: root.dnd
        onOpenChanged: if (open) root.closeOtherPopups("notifications")
    }

    CalendarPopup {
        id: calendarPopup
        anchorItem: clockPill
        onOpenChanged: if (open) root.closeOtherPopups("calendar")
    }

    // --- Hover Music & Low-Latency Synced Lyrics Popup ---
    PanelWindow {
        id: mediaPopup

        property bool open: false
        property bool pinned: Settings.mediaPopupPinned
        property bool pillHovered: false
        property bool cardHovered: false

        Connections {
            target: Settings
            function onMediaPopupPinnedChanged() {
                if (mediaPopup.pinned !== Settings.mediaPopupPinned) {
                    mediaPopup.pinned = Settings.mediaPopupPinned
                }
                if (Settings.mediaPopupPinned && mediaPopup.player !== null) {
                    mediaPopup.open = true
                }
            }
            function onMediaPopupAutoShowChanged() {
                mediaPopup.syncHoverState()
            }
        }

        onPinnedChanged: {
            if (Settings.mediaPopupPinned !== pinned) {
                Settings.mediaPopupPinned = pinned
            }
            if (pinned) {
                closeMediaTimer.stop()
                if (player !== null) open = true
            } else {
                syncHoverState()
            }
        }

        onOpenChanged: {
            if (open) {
                closeMediaTimer.stop()
                root.closeOtherPopups("media")
            } else {
                closeMediaTimer.stop()
            }
        }

        property var lyrics: []
        property string lastTrackKey: ""
        property string statusText: "No lyrics loaded"
        property real lyricOffset: 0.35   // increase if late, decrease if early
        property real smoothPos: 0

        readonly property MprisPlayer player: root.activePlayer
        readonly property string rawTrackTitle: player ? (player.trackTitle || "") : ""
        readonly property string rawTrackArtist: player ? (player.trackArtist || "") : ""
        readonly property var parsedMetadata: {
            const title = rawTrackTitle.trim()
            const artist = rawTrackArtist.trim()
            if ((artist === "" || artist === "Unknown Artist") && title !== "") {
                const sep = title.indexOf(" • ") !== -1
                    ? " • "
                    : (title.indexOf(" - ") !== -1 ? " - " : "")
                if (sep !== "") {
                    const idx = title.indexOf(sep)
                    const parsedTitle = title.slice(0, idx).trim()
                    const parsedArtist = title.slice(idx + sep.length).trim()
                    if (parsedTitle !== "" && parsedArtist !== "") {
                        return { title: parsedTitle, artist: parsedArtist }
                    }
                }
            }
            return { title: rawTrackTitle, artist: rawTrackArtist }
        }
        readonly property string trackTitle: parsedMetadata.title
        readonly property string trackArtist: parsedMetadata.artist
        readonly property string trackArtUrl: player ? (player.trackArtUrl || "") : ""
        readonly property string trackKey: trackArtist + " - " + trackTitle
        readonly property real positionSec: player ? player.position : 0

        readonly property int currentLineIndex: {
            let idx = -1
            const t = smoothPos + lyricOffset
            for (let i = 0; i < lyrics.length; i++) {
                if (t >= lyrics[i].time) idx = i
                else break
            }
            return idx
        }

        function syncHoverState() {
            if (pinned || (Settings.mediaPopupAutoShow && (pillHovered || cardHovered))) {
                closeMediaTimer.stop()
                open = true
            } else if (!pinned) {
                closeMediaTimer.restart()
            }
        }

        function parseLrc(lrcText) {
            const lines = lrcText.split("\n")
            const out = []
            for (let i = 0; i < lines.length; i++) {
                const m = lines[i].match(/^\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)$/)
                if (m) {
                    const sec = parseInt(m[1], 10) * 60 + parseFloat(m[2])
                    const text = m[3].trim()
                    if (text.length > 0) out.push({ time: sec, text: text })
                }
            }
            return out
        }

        function fetchLyrics(artist, title) {
            lyrics = []
            statusText = "Fetching lyrics..."
            const q = encodeURIComponent((artist + " " + title).trim())
            lyricsProc.running = false
            lyricsProc.command = [
                "sh", "-c",
                "curl -fsSL \"https://lrclib.net/api/search?q=" + q + "\""
            ]
            lyricsProc.running = true
        }

        onTrackKeyChanged: {
            smoothPos = 0
            if (trackTitle === "") {
                lyrics = []
                lastTrackKey = ""
                statusText = "Nothing playing"
                return
            }
            if (trackKey !== lastTrackKey) {
                lastTrackKey = trackKey
                fetchLyrics(trackArtist, trackTitle)
            }
        }

        Timer {
            interval: 80
            running: mediaPopup.open && mediaPopup.player !== null && mediaPopup.player.isPlaying
            repeat: true
            onTriggered: {
                mediaPopup.player.positionChanged()
                const p = mediaPopup.player.position
                if (Math.abs(p - mediaPopup.smoothPos) > 0.6) {
                    mediaPopup.smoothPos = p
                } else {
                    mediaPopup.smoothPos = Math.max(p, mediaPopup.smoothPos + 0.08)
                }
            }
        }

        Process {
            id: lyricsProc
            stdout: StdioCollector {
                onStreamFinished: {
                    try {
                        const data = JSON.parse(text)
                        if (Array.isArray(data) && data.length > 0) {
                            const synced = data.find(d => d.syncedLyrics)
                            if (synced) {
                                mediaPopup.lyrics = mediaPopup.parseLrc(synced.syncedLyrics)
                                mediaPopup.statusText = ""
                                return
                            }
                            if (data[0].plainLyrics) {
                                mediaPopup.lyrics = data[0].plainLyrics
                                    .split("\n")
                                    .filter(l => l.trim().length > 0)
                                    .map((l, i) => ({ time: 99999 + i, text: l }))
                                mediaPopup.statusText = "Unsynced lyrics"
                                return
                            }
                        }
                        mediaPopup.statusText = "No lyrics found"
                    } catch (e) {
                        mediaPopup.statusText = "Lyrics unavailable"
                    }
                }
            }
        }

        visible: open && player !== null
        color: "transparent"
        exclusiveZone: 0

        anchors {
            top: root.barEdge !== "bottom"
            bottom: root.barEdge === "bottom"
            left: root.barEdge !== "right"
            right: root.barEdge === "right"
        }
        margins {
            top: root.barEdge === "top" ? 38 : 12
            bottom: root.barEdge === "bottom" ? 38 : 12
            left: root.barEdge === "left" ? 44 : 12
            right: root.barEdge === "right" ? 44 : 12
        }

        implicitWidth: 320
        implicitHeight: mediaCard.implicitHeight

        Rectangle {
            id: mediaCard
            width: parent.width
            implicitHeight: mediaContent.implicitHeight + 28
            radius: 18
            color: Qt.alpha(Colors.bg, 0.90)
            border.color: Qt.alpha(Colors.primary, 0.27)
            border.width: 1

            HoverHandler {
                onHoveredChanged: {
                    mediaPopup.cardHovered = hovered
                    mediaPopup.syncHoverState()
                }
            }

            ColumnLayout {
                id: mediaContent
                anchors {
                    fill: parent
                    margins: 14
                }
                spacing: 12

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12

                    Rectangle {
                        Layout.preferredWidth: 56
                        Layout.preferredHeight: 56
                        radius: 12
                        color: Qt.alpha(Colors.bgAlt, 0.85)
                        clip: true

                        Image {
                            id: coverImage
                            anchors.fill: parent
                            source: mediaPopup.trackArtUrl
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            cache: false
                            visible: status === Image.Ready
                        }

                        Text {
                            anchors.centerIn: parent
                            visible: coverImage.status !== Image.Ready
                            text: "\uf001"
                            font.family: "MesloLGLDZ Nerd Font"
                            font.pixelSize: 20
                            color: Colors.primary
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 6

                            Text {
                                Layout.fillWidth: true
                                text: mediaPopup.trackTitle || "Nothing Playing"
                                color: Colors.fg
                                font.pixelSize: 13
                                font.bold: true
                                elide: Text.ElideRight
                            }

                            Rectangle {
                                id: pinBtn
                                Layout.preferredWidth: 20
                                Layout.preferredHeight: 20
                                Layout.alignment: Qt.AlignTop
                                radius: 6
                                color: mediaPopup.pinned
                                       ? Qt.alpha(Colors.primary, 0.18)
                                       : (pinMa.containsMouse ? Qt.alpha(Colors.fg, 0.10) : "transparent")

                                Text {
                                    anchors.centerIn: parent
                                    text: "\uf08d"
                                    font.family: "MesloLGLDZ Nerd Font"
                                    font.pixelSize: 11
                                    color: mediaPopup.pinned
                                           ? Colors.primary
                                           : (pinMa.containsMouse ? Qt.alpha(Colors.fg, 0.85) : Qt.alpha(Colors.fg, 0.45))
                                }

                                MouseArea {
                                    id: pinMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: mediaPopup.pinned = !mediaPopup.pinned
                                }
                            }
                        }

                        Text {
                            Layout.fillWidth: true
                            text: mediaPopup.trackArtist || "Unknown Artist"
                            color: Qt.alpha(Colors.fg, 0.68)
                            font.pixelSize: 11
                            elide: Text.ElideRight
                        }

                        Row {
                            spacing: 16
                            Layout.topMargin: 4

                            Text {
                                text: "\uf048"
                                font.family: "MesloLGLDZ Nerd Font"
                                font.pixelSize: 13
                                color: Qt.alpha(Colors.fg, 0.85)
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (mediaPopup.player && mediaPopup.player.canGoPrevious)
                                            mediaPopup.player.previous()
                                    }
                                }
                            }

                            Text {
                                text: (mediaPopup.player && mediaPopup.player.isPlaying) ? "\uf04c" : "\uf04b"
                                font.family: "MesloLGLDZ Nerd Font"
                                font.pixelSize: 13
                                color: Colors.primary
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (mediaPopup.player && mediaPopup.player.canTogglePlaying)
                                            mediaPopup.player.togglePlaying()
                                    }
                                }
                            }

                            Text {
                                text: "\uf051"
                                font.family: "MesloLGLDZ Nerd Font"
                                font.pixelSize: 13
                                color: Qt.alpha(Colors.fg, 0.85)
                                MouseArea {
                                    anchors.fill: parent
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        if (mediaPopup.player && mediaPopup.player.canGoNext)
                                            mediaPopup.player.next()
                                    }
                                }
                            }
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.alpha(Colors.fg, 0.14)
                }

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 116
                    radius: 12
                    color: Qt.alpha(Colors.bgAlt, 0.70)
                    clip: true

                    Text {
                        anchors.centerIn: parent
                        visible: mediaPopup.lyrics.length === 0
                        text: mediaPopup.statusText
                        color: Qt.alpha(Colors.fg, 0.55)
                        font.pixelSize: 11
                    }

                    ListView {
                        id: lyricsList
                        anchors {
                            fill: parent
                            margins: 10
                        }
                        visible: mediaPopup.lyrics.length > 0
                        model: mediaPopup.lyrics
                        spacing: 6
                        interactive: true
                        clip: true
                        currentIndex: Math.max(0, mediaPopup.currentLineIndex)
                        highlightRangeMode: ListView.StrictlyEnforceRange
                        preferredHighlightBegin: height / 2 - 12
                        preferredHighlightEnd: height / 2 + 12
                        highlightMoveDuration: 90

                        delegate: Text {
                            width: lyricsList.width
                            text: modelData.text
                            horizontalAlignment: Text.AlignHCenter
                            wrapMode: Text.WordWrap
                            font.pixelSize: index === mediaPopup.currentLineIndex ? 12 : 11
                            font.bold: index === mediaPopup.currentLineIndex
                            color: index === mediaPopup.currentLineIndex ? Colors.primary : Qt.alpha(Colors.fg, 0.62)

                            Behavior on color { ColorAnimation { duration: 150 } }
                        }
                    }
                }
            }
        }
    }

    Timer {
        id: closeMediaTimer
        interval: 250
        onTriggered: {
            if (!mediaPopup.pinned && !mediaPopup.pillHovered && !mediaPopup.cardHovered) {
                mediaPopup.open = false
            }
        }
    }

    Timer {
        interval: 1000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            const now = new Date()
            root.clockText = Qt.formatDateTime(now, "hh:mm AP")
        }
    }

    Process {
        id: volProc
        running: true
        command: [
            "sh", "-c",
            "vol=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null); " +
            "mute=0; echo \"$vol\" | grep -q MUTED && mute=1; " +
            "pct=$(echo \"$vol\" | awk '{printf \"%d\", $2 * 100}'); " +
            "printf '%s|%s\\n' \"${pct:-50}\" \"$mute\""
        ]
        stdout: SplitParser {
            onRead: line => {
                const p = line.trim().split("|")
                if (p.length >= 2) {
                    root.volumePercent = Math.max(0, Math.min(100, Number(p[0]) || 0))
                    root.muted = p[1] === "1"
                }
            }
        }
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        onTriggered: {
            if (!volProc.running) volProc.running = true
        }
    }

    Item {
        id: barContent
        anchors {
            fill: parent
            leftMargin: root.isVertical ? 0 : 12
            rightMargin: root.isVertical ? 0 : 16
            topMargin: root.isVertical ? 12 : 6
            bottomMargin: root.isVertical ? 12 : 6
        }
        focus: calendarPopup.open
        Keys.onEscapePressed: if (calendarPopup.open) calendarPopup.open = false

        // --- LEFT / TOP: Workspaces + Music Player Pill ---
        GridLayout {
            flow: root.isVertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
            anchors.left: root.isVertical ? undefined : parent.left
            anchors.verticalCenter: root.isVertical ? undefined : parent.verticalCenter
            anchors.top: root.isVertical ? parent.top : undefined
            anchors.horizontalCenter: root.isVertical ? parent.horizontalCenter : undefined
            columnSpacing: 8
            rowSpacing: 8

            Rectangle {
                id: wsCard
                z: 2
                readonly property int activeWsId: Math.max(1, (Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.id) ? Hyprland.focusedWorkspace.id : 1)
                readonly property int pageStart: Math.floor((activeWsId - 1) / 5) * 5 + 1
                readonly property int activeIndex: Math.max(0, Math.min(4, activeWsId - pageStart))

                function validColor(c, fallback) {
                    return (c !== undefined && c !== null && !isNaN(c.r) && c.a > 0) ? c : fallback
                }

                readonly property color safeBg: validColor(Colors.bg, "#131318")
                readonly property color safeBgAlt: validColor(Colors.bgAlt, "#1f1f25")
                readonly property color safeFg: validColor(Colors.fg, "#e4e1e9")
                readonly property color safePrimary: validColor(Colors.primary, "#bfc1ff")
                readonly property color safePrimaryContainer: validColor(Colors.primaryContainer, "#3f4178")
                readonly property color safeActiveText: {
                    const c = safePrimary
                    const lum = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
                    return lum > 0.5 ? safeBg : safeFg
                }

                readonly property real contentW: root.isVertical ? wsColumn.implicitWidth : wsRow.implicitWidth
                readonly property real contentH: root.isVertical ? wsColumn.implicitHeight : wsRow.implicitHeight

                Layout.alignment: Qt.AlignCenter
                implicitWidth: root.isVertical ? 28 : (contentW + 18)
                implicitHeight: root.isVertical ? (contentH + 16) : 28
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                radius: 14
                color: Qt.alpha(wsCard.safeBg, Settings.barBgAlpha)
                border.color: Qt.alpha(wsCard.safeFg, Settings.barBorderAlpha)
                border.width: 1

                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        if (event.angleDelta.y === 0) return
                        const target = event.angleDelta.y > 0
                                       ? Math.max(1, wsCard.activeWsId - 1)
                                       : wsCard.activeWsId + 1
                        if (target === wsCard.activeWsId) return
                        Quickshell.execDetached([
                            "hyprctl", "dispatch",
                            "hl.dsp.focus({ workspace = " + target + " })"
                        ])
                    }
                }

                Item {
                    id: wsContainer
                    anchors.centerIn: parent
                    width: wsCard.contentW
                    height: wsCard.contentH

                    Rectangle {
                        id: activeIndicator
                        property int layoutTick: 0
                        readonly property Repeater activeRepeater: root.isVertical ? wsColRepeater : wsRowRepeater
                        readonly property Item targetPill: (layoutTick >= 0 && activeRepeater.count > wsCard.activeIndex)
                                                           ? activeRepeater.itemAt(wsCard.activeIndex)
                                                           : null

                        x: targetPill ? targetPill.x : (root.isVertical ? 0 : wsCard.activeIndex * 28)
                        y: targetPill ? targetPill.y : (root.isVertical ? wsCard.activeIndex * 24 : 0)
                        width: (targetPill && targetPill.width > 0) ? targetPill.width : (root.isVertical ? 18 : 22)
                        height: (targetPill && targetPill.height > 0) ? targetPill.height : 18
                        radius: 9
                        color: wsCard.safePrimary
                        visible: true

                        Component.onCompleted: Qt.callLater(() => { layoutTick += 1 })

                        Behavior on x {
                            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                        }
                        Behavior on y {
                            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                        }
                        Behavior on width {
                            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
                        }
                    }

                    Component {
                        id: wsPillDelegate

                        Rectangle {
                            id: wsPill
                            required property int index
                            readonly property int wsId: wsCard.pageStart + index
                            readonly property bool active: wsCard.activeWsId === wsId

                            width: root.isVertical ? 18 : 22
                            height: 18
                            radius: 9
                            color: active
                                   ? (activeIndicator.visible && activeIndicator.width > 0 ? "transparent" : wsCard.safePrimary)
                                   : (wsMa.containsMouse ? Qt.alpha(wsCard.safePrimaryContainer, 0.85) : Qt.alpha(wsCard.safeBgAlt, 0.85))

                            Text {
                                anchors.centerIn: parent
                                text: wsPill.wsId
                                color: wsPill.active ? wsCard.safeActiveText : Qt.alpha(wsCard.safeFg, 0.88)
                                font.pixelSize: 10
                                font.bold: true
                            }

                            MouseArea {
                                id: wsMa
                                anchors.fill: parent
                                z: 10
                                hoverEnabled: true
                                enabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    const targetWs = wsPill.wsId
                                    Quickshell.execDetached([
                                        "hyprctl", "dispatch",
                                        "hl.dsp.focus({ workspace = " + targetWs + " })"
                                    ])
                                }
                            }
                        }
                    }

                    Row {
                        id: wsRow
                        visible: !root.isVertical
                        anchors.centerIn: parent
                        spacing: 6

                        Repeater {
                            id: wsRowRepeater
                            model: 5
                            delegate: wsPillDelegate
                        }
                    }

                    Column {
                        id: wsColumn
                        visible: root.isVertical
                        anchors.centerIn: parent
                        spacing: 6

                        Repeater {
                            id: wsColRepeater
                            model: 5
                            delegate: wsPillDelegate
                        }
                    }
                }
            }

            // Music Player Pill (hover to open lyrics popup)
            Rectangle {
                id: mediaPill
                visible: root.activePlayer !== null
                Layout.alignment: Qt.AlignCenter
                implicitHeight: root.isVertical ? (mediaRow.implicitHeight + 16) : 28
                implicitWidth: root.isVertical ? 28 : Math.min(240, mediaRow.implicitWidth + 20)
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                radius: 14
                color: mediaPopup.open ? Colors.primaryContainer : Qt.alpha(Colors.bg, Settings.barBgAlpha)
                border.color: (mediaPopup.open || (root.activePlayer && root.activePlayer.isPlaying))
                              ? Qt.alpha(Colors.primary, 0.45)
                              : Qt.alpha(Colors.fg, Settings.barBorderAlpha)
                border.width: 1

                readonly property bool anyHovered: mediaPillMa.containsMouse || prevMa.containsMouse || playMa.containsMouse || nextMa.containsMouse

                onAnyHoveredChanged: {
                    mediaPopup.pillHovered = anyHovered
                    mediaPopup.syncHoverState()
                }

                Behavior on border.color {
                    ColorAnimation { duration: 160 }
                }

                MouseArea {
                    id: mediaPillMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (mediaPopup.open) {
                            closeMediaTimer.stop()
                            mediaPopup.open = false
                        } else {
                            root.closeOtherPopups("media")
                            closeMediaTimer.stop()
                            mediaPopup.open = true
                        }
                    }
                }

                GridLayout {
                    id: mediaRow
                    flow: root.isVertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
                    anchors.centerIn: parent
                    columnSpacing: 7
                    rowSpacing: 7

                    Text {
                        text: "\uf048"
                        font.family: "MesloLGLDZ Nerd Font"
                        font.pixelSize: 11
                        color: prevMa.containsMouse ? Colors.fg : Qt.alpha(Colors.fg, 0.85)
                        Layout.alignment: Qt.AlignCenter
                        MouseArea {
                            id: prevMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.activePlayer && root.activePlayer.canGoPrevious)
                                root.activePlayer.previous()
                        }
                    }

                    Text {
                        text: (root.activePlayer && root.activePlayer.isPlaying) ? "\uf04c" : "\uf04b"
                        font.family: "MesloLGLDZ Nerd Font"
                        font.pixelSize: 11
                        color: Colors.primary
                        Layout.alignment: Qt.AlignCenter
                        MouseArea {
                            id: playMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.activePlayer && root.activePlayer.canTogglePlaying)
                                root.activePlayer.togglePlaying()
                        }
                    }

                    Text {
                        text: "\uf051"
                        font.family: "MesloLGLDZ Nerd Font"
                        font.pixelSize: 11
                        color: nextMa.containsMouse ? Colors.fg : Qt.alpha(Colors.fg, 0.85)
                        Layout.alignment: Qt.AlignCenter
                        MouseArea {
                            id: nextMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: if (root.activePlayer && root.activePlayer.canGoNext)
                                root.activePlayer.next()
                        }
                    }

                    Text {
                        visible: !root.isVertical
                        text: root.activePlayer
                            ? (root.activePlayer.trackTitle || "Playing")
                            : ""
                        color: Colors.fg
                        font.pixelSize: 11
                        font.bold: true
                        elide: Text.ElideRight
                        Layout.maximumWidth: 140
                    }
                }
            }
        }

        // --- CENTER: Clock Pill ---
        Rectangle {
            id: clockPill
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            height: root.isVertical ? (clockVerticalLbl.implicitHeight + 16) : 28
            implicitWidth: root.isVertical ? 28 : (clockLbl.implicitWidth + 24)
            radius: 14
            color: calendarPopup.open ? Colors.primaryContainer : Qt.alpha(Colors.bg, Settings.barBgAlpha)
            border.color: calendarPopup.open ? Colors.primary : Qt.alpha(Colors.fg, Settings.barBorderAlpha)
            border.width: 1

            Text {
                id: clockLbl
                visible: !root.isVertical
                anchors.centerIn: parent
                text: root.clockText
                color: Colors.fg
                font.pixelSize: 11
                font.bold: true
            }

            Column {
                id: clockVerticalLbl
                visible: root.isVertical
                anchors.centerIn: parent
                spacing: 1

                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.clockText.split(" ")[0].split(":")[0] || ""
                    color: Colors.fg
                    font.pixelSize: 10
                    font.bold: true
                }
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: root.clockText.split(" ")[0].split(":")[1] || ""
                    color: Colors.primary
                    font.pixelSize: 10
                    font.bold: true
                }
            }

            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: {
                    if (Settings.settingsOpen) return
                    calendarPopup.pillHovered = true
                    calendarPopup.syncHoverState()
                }
                onExited: {
                    calendarPopup.pillHovered = false
                    calendarPopup.syncHoverState()
                }
                onClicked: {
                    if (Date.now() - calendarPopup.lastClosedMs < 200)
                        return
                    if (calendarPopup.open) {
                        calendarPopup.open = false
                    } else {
                        root.closeOtherPopups("calendar")
                        calendarPopup.open = true
                    }
                }
            }
        }

        // --- RIGHT / BOTTOM: System Tray, Settings, Notifications, Control Center & Power Pills ---
        GridLayout {
            flow: root.isVertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
            anchors.right: root.isVertical ? undefined : parent.right
            anchors.verticalCenter: root.isVertical ? undefined : parent.verticalCenter
            anchors.bottom: root.isVertical ? parent.bottom : undefined
            anchors.horizontalCenter: root.isVertical ? parent.horizontalCenter : undefined
            columnSpacing: 8
            rowSpacing: 8

            // System Tray Pill (KDE-style)
            Rectangle {
                visible: trayRepeater.count > 0
                Layout.alignment: Qt.AlignCenter
                implicitHeight: root.isVertical ? (trayRow.implicitHeight + 14) : 28
                implicitWidth: root.isVertical ? 28 : (trayRow.implicitWidth + 16)
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                radius: 14
                color: Qt.alpha(Colors.bg, Settings.barBgAlpha)
                border.color: Qt.alpha(Colors.fg, Settings.barBorderAlpha)
                border.width: 1

                GridLayout {
                    id: trayRow
                    flow: root.isVertical ? GridLayout.TopToBottom : GridLayout.LeftToRight
                    anchors.centerIn: parent
                    columnSpacing: 4
                    rowSpacing: 4

                    Repeater {
                        id: trayRepeater
                        model: SystemTray.items

                        Rectangle {
                            id: trayItem
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            radius: 11
                            color: trayMa.containsMouse ? Colors.bgAlt : "transparent"

                            Behavior on color { ColorAnimation { duration: 120 } }

                            Image {
                                anchors.centerIn: parent
                                width: 16
                                height: 16
                                source: modelData.icon
                                sourceSize.width: 16
                                sourceSize.height: 16
                                fillMode: Image.PreserveAspectFit
                                asynchronous: true
                                smooth: true
                            }

                            MouseArea {
                                id: trayMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        if (modelData.hasMenu) {
                                            const pos = trayItem.mapToItem(root.contentItem, mouse.x, mouse.y)
                                            modelData.display(root, pos.x, pos.y)
                                        }
                                    } else if (mouse.button === Qt.MiddleButton) {
                                        modelData.secondaryActivate()
                                    } else {
                                        if (modelData.onlyMenu && modelData.hasMenu) {
                                            const pos = trayItem.mapToItem(root.contentItem, mouse.x, mouse.y)
                                            modelData.display(root, pos.x, pos.y)
                                        } else {
                                            modelData.activate()
                                        }
                                    }
                                }
                                onWheel: wheel => {
                                    modelData.scroll(wheel.angleDelta.y, false)
                                }
                            }
                        }
                    }
                }
            }

           
            // Notification Center Bell Pill
            Rectangle {
                Layout.alignment: Qt.AlignCenter
                implicitHeight: 28
                implicitWidth: root.isVertical ? 28 : (bellRow.implicitWidth + 18)
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                radius: 14
                color: notificationPanel.open ? Colors.primaryContainer : Qt.alpha(Colors.bg, Settings.barBgAlpha)
                border.color: notificationPanel.open
                              ? Colors.primary
                              : (notificationPanel.count > 0 ? Qt.alpha(Colors.primary, 0.45) : Qt.alpha(Colors.fg, Settings.barBorderAlpha))
                border.width: 1

                Row {
                    id: bellRow
                    anchors.centerIn: parent
                    spacing: root.isVertical ? 0 : 5

                    Text {
                        text: notificationPanel.count > 0 ? "\uf0f3" : "\uf0a2"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: (notificationPanel.open || notificationPanel.count > 0) ? Colors.primary : Colors.fg
                        font.pixelSize: 12
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Rectangle {
                        visible: notificationPanel.count > 0 && !root.isVertical
                        height: 15
                        implicitWidth: Math.max(15, notifBadgeTxt.implicitWidth + 7)
                        radius: 7.5
                        color: Colors.primary
                        anchors.verticalCenter: parent.verticalCenter

                        Text {
                            id: notifBadgeTxt
                            anchors.centerIn: parent
                            text: notificationPanel.count > 99 ? "99+" : notificationPanel.count
                            color: Colors.bg
                            font.pixelSize: 9
                            font.bold: true
                        }
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: {
                        if (Settings.settingsOpen) return
                        notificationPanel.pillHovered = true
                        notificationPanel.syncHoverState()
                    }
                    onExited: {
                        notificationPanel.pillHovered = false
                        notificationPanel.syncHoverState()
                    }
                    onClicked: {
                        if (notificationPanel.open) {
                            notificationPanel.open = false
                        } else {
                            root.closeOtherPopups("notifications")
                            notificationPanel.open = true
                        }
                    }
                }
            }
// Settings Gear Pill
            Rectangle {
                Layout.alignment: Qt.AlignCenter
                implicitWidth: 28
                implicitHeight: 28
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: 14
                color: Settings.settingsOpen ? Colors.primaryContainer : Qt.alpha(Colors.bg, Settings.barBgAlpha)
                border.color: Settings.settingsOpen ? Colors.primary : Qt.alpha(Colors.fg, Settings.barBorderAlpha)
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: "\uf013"
                    font.family: "MesloLGLDZ Nerd Font"
                    color: Settings.settingsOpen ? Colors.primary : Colors.fg
                    font.pixelSize: 12
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        if (Settings.settingsOpen) {
                            Settings.settingsOpen = false
                        } else {
                            root.closeOtherPopups("settings")
                            Settings.settingsOpen = true
                        }
                    }
                }
            }
            
            // Control Center Pill
            Rectangle {
                Layout.alignment: Qt.AlignCenter
                implicitHeight: 28
                implicitWidth: root.isVertical ? 28 : (ctrlRow.implicitWidth + 22)
                Layout.preferredWidth: implicitWidth
                Layout.preferredHeight: implicitHeight
                radius: 14
                color: controlCenter.open ? Colors.primaryContainer : Qt.alpha(Colors.bg, Settings.barBgAlpha)
                border.color: controlCenter.open ? Colors.primary : Qt.alpha(Colors.fg, Settings.barBorderAlpha)
                border.width: 1

                Row {
                    id: ctrlRow
                    anchors.centerIn: parent
                    spacing: root.isVertical ? 0 : 6

                    Text {
                        text: "\uf1de"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: controlCenter.open ? Colors.primary : (root.muted ? Colors.urgent : Colors.fg)
                        font.pixelSize: 13
                        anchors.verticalCenter: parent.verticalCenter
                    }

                    Text {
                        visible: !root.isVertical && root.muted
                        text: root.muted ? "MUTE" : ""
                        color: controlCenter.open ? Colors.fg : (root.muted ? Colors.urgent : Qt.alpha(Colors.fg, 0.85))
                        font.pixelSize: 11
                        font.bold: true
                        anchors.verticalCenter: parent.verticalCenter
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: {
                        if (Settings.settingsOpen) return
                        controlCenter.pillHovered = true
                        controlCenter.syncHoverState()
                    }
                    onExited: {
                        controlCenter.pillHovered = false
                        controlCenter.syncHoverState()
                    }
                    onClicked: {
                        if (controlCenter.open) {
                            controlCenter.open = false
                        } else {
                            root.closeOtherPopups("control")
                            controlCenter.open = true
                        }
                    }
                }
            }

            // Power Menu Pill
            Rectangle {
                Layout.alignment: Qt.AlignCenter
                implicitWidth: 28
                implicitHeight: 28
                Layout.preferredWidth: 28
                Layout.preferredHeight: 28
                radius: 14
                color: powerMenu.open ? Qt.alpha(Colors.urgent, 0.22) : Qt.alpha(Colors.bg, Settings.barBgAlpha)
                border.color: powerMenu.open ? Colors.urgent : Qt.alpha(Colors.fg, Settings.barBorderAlpha)
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: "\uf011"
                    font.family: "MesloLGLDZ Nerd Font"
                    color: powerMenu.open ? Colors.urgent : Colors.fg
                    font.pixelSize: 12
                }

                MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onEntered: {
                        if (Settings.settingsOpen) return
                        powerMenu.pillHovered = true
                        powerMenu.syncHoverState()
                    }
                    onExited: {
                        powerMenu.pillHovered = false
                        powerMenu.syncHoverState()
                    }
                    onClicked: {
                        if (powerMenu.open) {
                            powerMenu.open = false
                        } else {
                            root.closeOtherPopups("power")
                            powerMenu.open = true
                        }
                    }
                }
            }
        }
    }
        }
    }
}
