import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris

Rectangle {
    id: root

    // Grab the first active MPRIS player (or null if nothing is playing)
    readonly property MprisPlayer player: Mpris.players.values.length > 0
        ? Mpris.players.values[0]
        : null

    visible: player !== null
    implicitHeight: 28
    implicitWidth: row.implicitWidth + 20
    radius: height / 2
    color: Qt.rgba(0.12, 0.12, 0.16, 0.65)
    border.color: Qt.rgba(1, 1, 1, 0.12)
    border.width: 1

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 8

        // Previous button
        Text {
            text: "󰒮" // Nerd Font skip-previous
            color: "#cdd6f4"
            font.family: "FantasqueSansM Nerd Font"
            font.pixelSize: 13
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.player && root.player.canGoPrevious) root.player.previous()
            }
        }

        // Play / Pause button
        Text {
            text: (root.player && root.player.isPlaying) ? "󰏤" : "󰐊"
            color: "#89b4fa"
            font.family: "FantasqueSansM Nerd Font"
            font.pixelSize: 14
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.player && root.player.canTogglePlaying) root.player.togglePlaying()
            }
        }

        // Next button
        Text {
            text: "󰒭" // Nerd Font skip-next
            color: "#cdd6f4"
            font.family: "FantasqueSansM Nerd Font"
            font.pixelSize: 13
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (root.player && root.player.canGoNext) root.player.next()
            }
        }

        // Track Title
        Text {
            text: root.player
                ? (root.player.trackTitle || "Unknown Title")
                : ""
            color: "#cdd6f4"
            font.family: "FantasqueSansM Nerd Font"
            font.pixelSize: 12
            elide: Text.ElideRight
            Layout.maximumWidth: 160
        }
    }
}
