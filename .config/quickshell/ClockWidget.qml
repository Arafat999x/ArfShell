import QtQuick
import QtQuick.Layouts

DesktopWidgetFrame {
    id: clock

    property string timeMain: "--:--"
    property string timeSeconds: "00"
    property string timePeriod: "AM"
    property string dateLine: ""

    stateFileName: "clock-widget-state.json"
    layerNamespace: "quickshell-clock-widget"
    widgetVisible: Settings.showClockWidget
    showHeader: false
    dragHeaderOnly: false
    keyboardFocusActive: false

    defaultAnchor: "top-right"
    defaultOffsetX: 16
    defaultOffsetY: 50
    defaultWidth: 276
    defaultHeight: 122
    minWidth: 210
    maxWidth: 480
    minHeight: 96
    maxHeight: 240

    function updateClock() {
        const now = new Date()
        const h24 = now.getHours()
        const h12 = h24 % 12 || 12
        clock.timeMain = String(h12).padStart(2, "0") + ":" + String(now.getMinutes()).padStart(2, "0")
        clock.timeSeconds = String(now.getSeconds()).padStart(2, "0")
        clock.timePeriod = h24 >= 12 ? "PM" : "AM"
        clock.dateLine = Qt.formatDateTime(now, "ddd, d MMM yyyy")
    }

    Component.onCompleted: updateClock()

    Timer {
        interval: 1000
        running: clock.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: clock.updateClock()
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.leftMargin: 6
        anchors.rightMargin: 24
        spacing: 6

        Item {
            Layout.fillHeight: true
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
                text: clock.timeMain
                font.family: "MesloLGLDZ Nerd Font"
                font.pixelSize: Math.max(28, Math.min(54, Math.round(clock.cardHeight * 0.34)))
                font.bold: true
                font.features: ({ "tnum": 1 })
                color: Colors.fg
                Layout.alignment: Qt.AlignBaseline
            }

            ColumnLayout {
                Layout.alignment: Qt.AlignBaseline
                spacing: 0

                Text {
                    text: clock.timeSeconds
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: Math.max(12, Math.min(20, Math.round(clock.cardHeight * 0.13)))
                    font.bold: true
                    font.features: ({ "tnum": 1 })
                    color: Colors.primary
                }

                Text {
                    text: clock.timePeriod
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: Math.max(9, Math.min(13, Math.round(clock.cardHeight * 0.085)))
                    font.bold: true
                    color: Qt.alpha(Colors.primary, 0.78)
                }
            }

            Item {
                Layout.fillWidth: true
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.maximumWidth: 180
            height: 2
            radius: 1
            color: Colors.primary
            opacity: 0.78
        }

        Text {
            text: clock.dateLine
            font.family: "MesloLGLDZ Nerd Font"
            font.pixelSize: Math.max(10, Math.min(14, Math.round(clock.cardHeight * 0.095)))
            color: Qt.alpha(Colors.fg, 0.76)
            elide: Text.ElideRight
            Layout.fillWidth: true
        }

        Item {
            Layout.fillHeight: true
        }
    }
}
