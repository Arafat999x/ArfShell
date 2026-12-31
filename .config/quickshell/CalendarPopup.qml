import Quickshell
import QtQuick
import QtQuick.Layouts

PopupWindow {
    id: popup

    property Item anchorItem: null
    property bool open: false
    property bool pillHovered: false
    property bool cardHovered: false
    property double lastClosedMs: 0

    property date todayDate: new Date()
    property int displayYear: todayDate.getFullYear()
    property int displayMonth: todayDate.getMonth()

    readonly property string monthYearText: Qt.formatDate(new Date(displayYear, displayMonth, 1), "MMMM yyyy")
    readonly property var calendarCells: buildCells(displayYear, displayMonth, todayDate)

    visible: open
    color: "transparent"
    grabFocus: false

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
            if (!popup.pillHovered && !popup.cardHovered) {
                popup.open = false
            }
        }
    }

    anchor.item: anchorItem
    anchor.edges: {
        if (Settings.barEdge === "bottom") return Edges.Top
        if (Settings.barEdge === "left") return Edges.Right
        if (Settings.barEdge === "right") return Edges.Left
        return Edges.Bottom
    }
    anchor.gravity: {
        if (Settings.barEdge === "bottom") return Edges.Top
        if (Settings.barEdge === "left") return Edges.Right
        if (Settings.barEdge === "right") return Edges.Left
        return Edges.Bottom
    }
    anchor.margins {
        top: Settings.barEdge === "top" ? 6 : 0
        bottom: Settings.barEdge === "bottom" ? 6 : 0
        left: Settings.barEdge === "left" ? 6 : 0
        right: Settings.barEdge === "right" ? 6 : 0
    }

    implicitWidth: 256
    implicitHeight: card.implicitHeight

    onClosed: {
        popup.lastClosedMs = Date.now()
        popup.open = false
    }

    onOpenChanged: {
        hideTimer.stop()
        if (open) {
            const now = new Date()
            popup.todayDate = now
            popup.displayYear = now.getFullYear()
            popup.displayMonth = now.getMonth()
            keyScope.forceActiveFocus()
        }
    }

    function prevMonth() {
        if (displayMonth === 0) {
            displayMonth = 11
            displayYear -= 1
        } else {
            displayMonth -= 1
        }
    }

    function nextMonth() {
        if (displayMonth === 11) {
            displayMonth = 0
            displayYear += 1
        } else {
            displayMonth += 1
        }
    }

    function buildCells(year, month, today) {
        const firstDay = new Date(year, month, 1).getDay()
        const daysInMonth = new Date(year, month + 1, 0).getDate()
        const daysInPrev = new Date(year, month, 0).getDate()
        const tYear = today.getFullYear()
        const tMonth = today.getMonth()
        const tDay = today.getDate()

        const cells = []
        for (let i = 0; i < 42; i++) {
            if (i < firstDay) {
                cells.push({
                    day: daysInPrev - firstDay + 1 + i,
                    inCurrentMonth: false,
                    isToday: false
                })
            } else if (i < firstDay + daysInMonth) {
                const d = i - firstDay + 1
                cells.push({
                    day: d,
                    inCurrentMonth: true,
                    isToday: (year === tYear && month === tMonth && d === tDay)
                })
            } else {
                cells.push({
                    day: i - (firstDay + daysInMonth) + 1,
                    inCurrentMonth: false,
                    isToday: false
                })
            }
        }
        return cells
    }

    FocusScope {
        id: keyScope
        anchors.fill: parent
        focus: true

        Keys.onEscapePressed: popup.open = false

        Rectangle {
            id: card
            width: parent.width
            implicitHeight: contentCol.implicitHeight + 24
            radius: 14
            color: Qt.alpha(Colors.bg, 0.90)
            border.color: Qt.alpha(Colors.fg, 0.20)
            border.width: 1
            clip: true

            HoverHandler {
                onHoveredChanged: {
                    popup.cardHovered = hovered
                    popup.syncHoverState()
                }
            }

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 52
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.alpha(Colors.primary, 0.10) }
                    GradientStop { position: 1.0; color: Qt.alpha(Colors.bg, 0.0) }
                }
            }

            ColumnLayout {
                id: contentCol
                readonly property int cellWidth: 31
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: 12
                }
                spacing: 8

                // --- Header: Prev / Month Year / Next ---
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Rectangle {
                        width: 26
                        height: 26
                        radius: 13
                        color: prevMa.containsMouse ? Colors.primaryContainer : Colors.bgAlt
                        border.color: prevMa.containsMouse ? Qt.alpha(Colors.primary, 0.45) : Qt.alpha(Colors.fg, 0.14)
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            anchors.centerIn: parent
                            text: "<"
                            color: prevMa.containsMouse ? Colors.primary : Colors.fg
                            font.pixelSize: 12
                            font.bold: true
                        }

                        MouseArea {
                            id: prevMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: popup.prevMonth()
                        }
                    }

                    Text {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: popup.monthYearText
                        color: Colors.fg
                        font.pixelSize: 12
                        font.bold: true

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const now = new Date()
                                popup.todayDate = now
                                popup.displayYear = now.getFullYear()
                                popup.displayMonth = now.getMonth()
                            }
                        }
                    }

                    Rectangle {
                        width: 26
                        height: 26
                        radius: 13
                        color: nextMa.containsMouse ? Colors.primaryContainer : Colors.bgAlt
                        border.color: nextMa.containsMouse ? Qt.alpha(Colors.primary, 0.45) : Qt.alpha(Colors.fg, 0.14)
                        border.width: 1

                        Behavior on color { ColorAnimation { duration: 120 } }

                        Text {
                            anchors.centerIn: parent
                            text: ">"
                            color: nextMa.containsMouse ? Colors.primary : Colors.fg
                            font.pixelSize: 12
                            font.bold: true
                        }

                        MouseArea {
                            id: nextMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: popup.nextMonth()
                        }
                    }
                }

                Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.alpha(Colors.fg, 0.12)
                }

                // --- Weekday Headers (Sun-Sat) ---
                GridLayout {
                    Layout.alignment: Qt.AlignHCenter
                    columns: 7
                    columnSpacing: 2
                    uniformCellWidths: true

                    Repeater {
                        model: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

                        Text {
                            required property string modelData
                            Layout.preferredWidth: contentCol.cellWidth
                            Layout.minimumWidth: contentCol.cellWidth
                            Layout.maximumWidth: contentCol.cellWidth
                            horizontalAlignment: Text.AlignHCenter
                            text: modelData
                            color: Qt.alpha(Colors.fg, 0.55)
                            font.pixelSize: 10
                            font.bold: true
                        }
                    }
                }

                // --- 7-Column Day Grid ---
                GridLayout {
                    Layout.alignment: Qt.AlignHCenter
                    columns: 7
                    columnSpacing: 2
                    rowSpacing: 2
                    uniformCellWidths: true

                    Repeater {
                        model: popup.calendarCells

                        Rectangle {
                            required property var modelData
                            Layout.preferredWidth: contentCol.cellWidth
                            Layout.minimumWidth: contentCol.cellWidth
                            Layout.maximumWidth: contentCol.cellWidth
                            Layout.preferredHeight: 28
                            height: 28
                            radius: 8
                            color: modelData.isToday
                                   ? Colors.primary
                                   : (dayMa.containsMouse
                                      ? (modelData.inCurrentMonth ? Colors.primaryContainer : Qt.alpha(Colors.bgAlt, 0.75))
                                      : "transparent")

                            Behavior on color { ColorAnimation { duration: 100 } }

                            Text {
                                anchors.fill: parent
                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter
                                text: modelData.day
                                color: modelData.isToday
                                       ? Colors.bg
                                       : (modelData.inCurrentMonth ? Colors.fg : Qt.alpha(Colors.fg, 0.35))
                                font.pixelSize: 11
                                font.bold: modelData.isToday
                            }

                            MouseArea {
                                id: dayMa
                                anchors.fill: parent
                                hoverEnabled: true
                            }
                        }
                    }
                }
            }
        }
    }
}
