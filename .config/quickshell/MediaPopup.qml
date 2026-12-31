import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Io

PanelWindow {
    id: popup

    property MprisPlayer player: null
    property bool open: false
    property bool hovered: false

    // Lyrics state
    property var lyrics: []          // [{ time: seconds, text: "..." }]
    property string lastTrackKey: ""
    property string statusText: "No lyrics loaded"

    readonly property string trackTitle: player?.trackTitle ?? ""
    readonly property string trackArtist: player?.trackArtist ?? ""
    readonly property string trackKey: trackArtist + " - " + trackTitle
    readonly property real positionSec: player ? player.position : 0

    // Find the currently active lyric line
    readonly property int currentLineIndex: {
        let idx = -1
        for (let i = 0; i < lyrics.length; i++) {
            if (positionSec >= lyrics[i].time) idx = i
            else break
        }
        return idx
    }

    onTrackKeyChanged: {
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

    // Smoothly poll position while open & playing so lyrics stay synced
    Timer {
        interval: 250
        running: popup.open && popup.player !== null && popup.player.isPlaying
        repeat: true
        onTriggered: popup.player.positionChanged()
    }

    function fetchLyrics(artist, title) {
        lyrics = []
        statusText = "Fetching lyrics..."
        const q = encodeURIComponent((artist + " " + title).trim())
        lyricsProc.command = [
            "sh", "-c",
            "curl -s \"https://lrclib.net/api/search?q=" + q + "\""
        ]
        lyricsProc.running = false
        lyricsProc.running = true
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

    Process {
        id: lyricsProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const data = JSON.parse(text)
                    if (Array.isArray(data) && data.length > 0) {
                        const synced = data.find(d => d.syncedLyrics)
                        if (synced) {
                            popup.lyrics = popup.parseLrc(synced.syncedLyrics)
                            popup.statusText = ""
                            return
                        }
                        if (data[0].plainLyrics) {
                            const plain = data[0].plainLyrics.split("\n")
                                .filter(l => l.trim().length > 0)
                                .map((l, i) => ({ time: 99999 + i, text: l }))
                            popup.lyrics = plain
                            popup.statusText = "Unsynced lyrics"
                            return
                        }
                    }
                    popup.statusText = "No lyrics found"
                } catch (e) {
                    popup.statusText = "Lyrics unavailable"
                }
            }
        }
    }

    visible: open && player !== null
    color: "transparent"
    exclusiveZone: 0

    anchors {
        top: true
        left: true
    }
    margins {
        top: 38
        left: 12
    }

    implicitWidth: 320
    implicitHeight: card.implicitHeight

    Rectangle {
        id: card
        width: parent.width
        implicitHeight: contentCol.implicitHeight + 28
        radius: 18
        color: "#e616141a"
        border.color: "#44e07a5f"
        border.width: 1

        HoverHandler {
            onHoveredChanged: popup.hovered = hovered
        }

        ColumnLayout {
            id: contentCol
            anchors {
                fill: parent
                margins: 14
            }
            spacing: 12

            // Header: Album Art + Track Info
            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Rectangle {
                    Layout.preferredWidth: 56
                    Layout.preferredHeight: 56
                    radius: 12
                    color: "#22cdd6f4"
                    clip: true

                    Image {
                        anchors.fill: parent
                        source: popup.player?.trackArtUrl ?? ""
                        fillMode: Image.PreserveAspectCrop
                        visible: source !== ""
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: !(popup.player?.trackArtUrl)
                        text: "\uf001"
                        font.family: "MesloLGLDZ Nerd Font"
                        font.pixelSize: 20
                        color: "#e07a5f"
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2

                    Text {
                        Layout.fillWidth: true
                        text: popup.trackTitle || "Nothing Playing"
                        color: "#f5e0dc"
                        font.pixelSize: 13
                        font.bold: true
                        elide: Text.ElideRight
                    }

                    Text {
                        Layout.fillWidth: true
                        text: popup.trackArtist || "Unknown Artist"
                        color: "#a6adc8"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    // Controls Row
                    Row {
                        spacing: 16
                        Layout.topMargin: 4

                        Text {
                            text: "\uf048"
                            font.family: "MesloLGLDZ Nerd Font"
                            font.pixelSize: 13
                            color: "#cdd6f4"
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (popup.player?.canGoPrevious) popup.player.previous()
                            }
                        }

                        Text {
                            text: (popup.player && popup.player.isPlaying) ? "\uf04c" : "\uf04b"
                            font.family: "MesloLGLDZ Nerd Font"
                            font.pixelSize: 13
                            color: "#e07a5f"
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (popup.player?.canTogglePlaying) popup.player.togglePlaying()
                            }
                        }

                        Text {
                            text: "\uf051"
                            font.family: "MesloLGLDZ Nerd Font"
                            font.pixelSize: 13
                            color: "#cdd6f4"
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: if (popup.player?.canGoNext) popup.player.next()
                            }
                        }
                    }
                }
            }

            // Divider
            Rectangle {
                Layout.fillWidth: true
                height: 1
                color: "#22cdd6f4"
            }

            // Live Synced Lyrics Box
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 110
                radius: 12
                color: "#18cdd6f4"
                clip: true

                Text {
                    anchors.centerIn: parent
                    visible: popup.lyrics.length === 0
                    text: popup.statusText
                    color: "#7f849c"
                    font.pixelSize: 11
                }

                ListView {
                    id: lyricsList
                    anchors {
                        fill: parent
                        margins: 10
                    }
                    visible: popup.lyrics.length > 0
                    model: popup.lyrics
                    spacing: 6
                    interactive: true
                    clip: true
                    currentIndex: Math.max(0, popup.currentLineIndex)
                    highlightRangeMode: ListView.StrictlyEnforceRange
                    preferredHighlightBegin: height / 2 - 12
                    preferredHighlightEnd: height / 2 + 12
                    highlightMoveDuration: 250

                    delegate: Text {
                        width: lyricsList.width
                        text: modelData.text
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        font.pixelSize: index === popup.currentLineIndex ? 12 : 11
                        font.bold: index === popup.currentLineIndex
                        color: index === popup.currentLineIndex ? "#e07a5f" : "#9399b2"

                        Behavior on color { ColorAnimation { duration: 150 } }
                    }
                }
            }
        }
    }
}
