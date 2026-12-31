import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Notifications
import QtQuick
import QtQuick.Layouts

PanelWindow {
    id: panel

    property bool open: false
    property bool pillHovered: false
    property bool cardHovered: false
    property bool dnd: false
    readonly property int maxHistory: 30
    property var historyList: []
    readonly property int count: historyList.length
    property var toastList: []

    onDndChanged: {
        if (dnd) toastList = []
    }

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
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    function resolveIconSource(candidate) {
        const icon = (candidate || "").trim()
        if (icon === "") return ""
        if (icon.startsWith("image://") || icon.startsWith("qrc:/") || icon.startsWith("file://"))
            return icon
        if (icon.startsWith("/"))
            return "file://" + icon
        const resolved = Quickshell.iconPath(icon, true)
        return resolved !== "" ? resolved : ""
    }

    function resolveDesktopIcon(idOrName) {
        const key = (idOrName || "").trim()
        if (key === "") return ""
        const entry = DesktopEntries.byId(key)
                   || DesktopEntries.byId(key.toLowerCase())
                   || DesktopEntries.heuristicLookup(key)
        if (entry && entry.icon) {
            return panel.resolveIconSource(entry.icon)
        }
        return ""
    }

    function resolveNotificationIcon(appIcon, desktopEntry, appName, notifImage) {
        let src = panel.resolveIconSource(appIcon)
        if (src !== "") return src

        src = panel.resolveDesktopIcon(desktopEntry)
        if (src !== "") return src

        src = panel.resolveDesktopIcon(appName)
        if (src !== "") return src

        const name = (appName || "").trim()
        if (name !== "") {
            src = panel.resolveIconSource(name)
            if (src !== "") return src

            const slug = name.toLowerCase().replace(/\s+/g, "-")
            src = panel.resolveIconSource(slug)
            if (src !== "") return src
        }

        return panel.resolveIconSource(notifImage)
    }

    function pushHistory(notification) {
        const entryId = String(notification.id || "") + "-" + Date.now() + "-" + Math.floor(Math.random() * 10000)
        const now = new Date()
        const timeStr = Qt.formatDateTime(now, "hh:mm")
        const iconSrc = panel.resolveNotificationIcon(
            notification.appIcon,
            notification.desktopEntry,
            notification.appName,
            notification.image
        )
        const entry = {
            entryId: entryId,
            notifId: notification.id,
            appName: notification.appName || "Notification",
            appIcon: notification.appIcon || "",
            iconSource: iconSrc,
            summary: notification.summary || "",
            body: notification.body || "",
            urgency: notification.urgency,
            time: timeStr,
            notifRef: notification
        }
        panel.historyList = [entry].concat(panel.historyList).slice(0, panel.maxHistory)
    }

    function dismissEntry(entryId) {
        const target = panel.historyList.find(n => n.entryId === entryId)
        if (target && target.notifRef) {
            try {
                target.notifRef.dismiss()
            } catch (e) {
                // Notification object may already be closed
            }
        }
        panel.historyList = panel.historyList.filter(n => n.entryId !== entryId)
    }

    function pushToast(notification) {
        if (panel.dnd) return
        const id = Date.now() + Math.random()
        const entry = {
            toastId: id,
            appName: notification.appName || "Notification",
            appIcon: notification.appIcon || "",
            iconSource: panel.resolveNotificationIcon(
                notification.appIcon,
                notification.desktopEntry,
                notification.appName,
                notification.image
            ),
            summary: notification.summary || "",
            body: notification.body || "",
            urgency: notification.urgency
        }
        panel.toastList = [entry].concat(panel.toastList).slice(0, 4)

        const timer = Qt.createQmlObject(
            'import QtQuick; Timer { interval: 4500; running: true; repeat: false }',
            panel
        )
        timer.triggered.connect(() => {
            panel.toastList = panel.toastList.filter(t => t.toastId !== id)
            timer.destroy()
        })
    }

    NotificationServer {
        id: server
        keepOnReload: false
        bodySupported: true
        bodyMarkupSupported: false
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true

        onNotification: notification => {
            notification.tracked = true
            panel.pushHistory(notification)
            panel.pushToast(notification)
        }
    }

    // Floating Toast Popup Window
    PanelWindow {
        id: toastWindow
        visible: panel.toastList.length > 0 && !panel.open && !panel.dnd
        anchors {
            top: true
            right: true
        }
        margins {
            top: 48
            right: 12
        }
        implicitWidth: 344
        implicitHeight: toastCol.implicitHeight + 12
        color: "transparent"
        exclusiveZone: 0
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        Column {
            id: toastCol
            width: parent.width
            spacing: 8

            Repeater {
                model: panel.toastList

                Rectangle {
                    required property var modelData
                    readonly property color accent: panel.urgencyColor(modelData.urgency)

                    width: toastCol.width
                    implicitHeight: toastInner.implicitHeight + 20
                    radius: 18
                    color: Qt.alpha(Colors.bg, 0.90)
                    border.width: 1
                    border.color: modelData.urgency === NotificationUrgency.Critical
                                  ? Qt.alpha(Colors.urgent, 0.60)
                                  : Qt.alpha(Colors.primary, 0.35)

                    ColumnLayout {
                        id: toastInner
                        anchors {
                            top: parent.top
                            left: parent.left
                            right: parent.right
                            margins: 10
                        }
                        spacing: 4

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 8

                            Rectangle {
                                width: 20
                                height: 20
                                radius: 10
                                color: Qt.rgba(accent.r, accent.g, accent.b, 0.22)

                                Image {
                                    id: toastIconImg
                                    visible: source !== "" && status === Image.Ready && implicitWidth > 0
                                    anchors.centerIn: parent
                                    width: 13
                                    height: 13
                                    source: modelData.iconSource || ""
                                    fillMode: Image.PreserveAspectFit
                                    asynchronous: true
                                    smooth: true
                                }

                                Text {
                                    visible: !toastIconImg.visible
                                    anchors.centerIn: parent
                                    text: "\uf0f3"
                                    font.family: "MesloLGLDZ Nerd Font"
                                    color: accent
                                    font.pixelSize: 10
                                }
                            }

                            Text {
                                text: modelData.appName
                                color: modelData.urgency === NotificationUrgency.Critical
                                       ? Colors.urgent
                                       : Colors.primary
                                font.bold: true
                                font.pixelSize: 10
                                elide: Text.ElideRight
                                Layout.fillWidth: true
                            }
                        }

                        Text {
                            visible: modelData.summary !== ""
                            text: modelData.summary
                            color: Colors.fg
                            font.bold: true
                            font.pixelSize: 12
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }

                        Text {
                            visible: modelData.body !== ""
                            text: modelData.body
                            color: Qt.alpha(Colors.fg, 0.78)
                            font.pixelSize: 10
                            wrapMode: Text.Wrap
                            maximumLineCount: 3
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                    }

                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            panel.toastList = panel.toastList.filter(t => t.toastId !== modelData.toastId)
                        }
                    }
                }
            }
        }
    }

    function dismissAll() {
        const list = panel.historyList.slice()
        for (let i = 0; i < list.length; i++) {
            if (list[i] && list[i].notifRef) {
                try {
                    list[i].notifRef.dismiss()
                } catch (e) {
                    // Notification object may already be closed
                }
            }
        }
        panel.historyList = []
    }

    function urgencyColor(urgency) {
        if (urgency === NotificationUrgency.Critical) return Colors.urgent
        if (urgency === NotificationUrgency.Low) return Colors.primary
        return Colors.primary
    }

    function urgencyLabel(urgency) {
        if (urgency === NotificationUrgency.Critical) return "URGENT"
        if (urgency === NotificationUrgency.Low) return "LOW"
        return ""
    }

    PanelWindow {
        id: backdrop
        visible: panel.open
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        margins.top: 36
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

    onOpenChanged: {
        if (!open) hideTimer.stop()
    }

    Rectangle {
        id: card
        x: 8
        y: panel.open ? 6 : -6
        width: parent.width - 16
        implicitHeight: layout.implicitHeight + 36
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
                        text: panel.count > 0 ? "\uf0f3" : "\uf1f6"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: Colors.primary
                        font.pixelSize: 14
                    }
                }

                ColumnLayout {
                    spacing: 1
                    Layout.fillWidth: true

                    Text {
                        text: "Notifications"
                        color: Colors.fg
                        font.pixelSize: 14
                        font.bold: true
                    }

                    Text {
                        text: panel.count === 0
                              ? "All caught up"
                              : (panel.count + (panel.count === 1 ? " notification" : " notifications"))
                        color: panel.count > 0 ? Colors.primary : Qt.alpha(Colors.fg, 0.65)
                        font.pixelSize: 10
                    }
                }

                // Clear All button
                Rectangle {
                    visible: panel.count > 0
                    height: 26
                    implicitWidth: clearRow.implicitWidth + 16
                    radius: 13
                    color: clearMa.containsMouse ? Qt.alpha(Colors.urgent, 0.20) : Colors.bgAlt
                    border.color: clearMa.containsMouse ? Qt.alpha(Colors.urgent, 0.40) : Qt.alpha(Colors.fg, 0.14)
                    border.width: 1

                    Behavior on color { ColorAnimation { duration: 130 } }

                    Row {
                        id: clearRow
                        anchors.centerIn: parent
                        spacing: 5

                        Text {
                            text: "\uf1f8"
                            font.family: "MesloLGLDZ Nerd Font"
                            color: clearMa.containsMouse ? Colors.urgent : Qt.alpha(Colors.fg, 0.85)
                            font.pixelSize: 10
                            anchors.verticalCenter: parent.verticalCenter
                        }

                        Text {
                            text: "Clear All"
                            color: clearMa.containsMouse ? Colors.urgent : Qt.alpha(Colors.fg, 0.85)
                            font.pixelSize: 10
                            font.bold: true
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }

                    MouseArea {
                        id: clearMa
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: panel.dismissAll()
                    }
                }

                // Close button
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

            // --- Empty State ---
            Rectangle {
                visible: panel.count === 0
                Layout.fillWidth: true
                height: 110
                radius: 18
                color: Colors.bgAlt
                border.color: Qt.alpha(Colors.fg, 0.11)
                border.width: 1

                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "\uf1f6"
                        font.family: "MesloLGLDZ Nerd Font"
                        color: Qt.alpha(Colors.fg, 0.35)
                        font.pixelSize: 24
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "No notifications"
                        color: Qt.alpha(Colors.fg, 0.85)
                        font.pixelSize: 12
                        font.bold: true
                    }

                    Text {
                        Layout.alignment: Qt.AlignHCenter
                        text: "New alerts will appear here"
                        color: Qt.alpha(Colors.fg, 0.55)
                        font.pixelSize: 10
                    }
                }
            }

            // --- Scrollable Notifications List ---
            Flickable {
                visible: panel.count > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(notifList.implicitHeight, 380)
                contentHeight: notifList.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: notifList
                    width: parent.width
                    spacing: 8

                    Repeater {
                        id: notifRepeater
                        model: panel.historyList

                        Rectangle {
                            id: notifCard
                            required property var modelData
                            readonly property var notif: modelData.notifRef
                            readonly property color accent: panel.urgencyColor(modelData.urgency)
                            readonly property string urgTag: panel.urgencyLabel(modelData.urgency)

                            Layout.fillWidth: true
                            implicitHeight: notifCol.implicitHeight + 22
                            radius: 16
                            color: notifMa.containsMouse ? Qt.alpha(Colors.bgAlt, 0.95) : Colors.bgAlt
                            border.color: modelData.urgency === NotificationUrgency.Critical
                                          ? Qt.alpha(Colors.urgent, 0.47)
                                          : (notifMa.containsMouse
                                             ? Qt.rgba(accent.r, accent.g, accent.b, 0.45)
                                             : Qt.alpha(Colors.fg, 0.12))
                            border.width: 1

                            Behavior on color { ColorAnimation { duration: 130 } }
                            Behavior on border.color { ColorAnimation { duration: 130 } }

                            MouseArea {
                                id: notifMa
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.NoButton
                            }

                            ColumnLayout {
                                id: notifCol
                                anchors {
                                    top: parent.top
                                    left: parent.left
                                    right: parent.right
                                    margins: 11
                                }
                                spacing: 5

                                // App row + dismiss button
                                RowLayout {
                                    Layout.fillWidth: true
                                    spacing: 8

                                    Rectangle {
                                        width: 22
                                        height: 22
                                        radius: 11
                                        color: Qt.rgba(notifCard.accent.r, notifCard.accent.g, notifCard.accent.b, 0.22)

                                        Image {
                                            id: notifIconImg
                                            visible: source !== "" && status === Image.Ready && implicitWidth > 0
                                            anchors.centerIn: parent
                                            width: 14
                                            height: 14
                                            source: notifCard.modelData.iconSource || ""
                                            fillMode: Image.PreserveAspectFit
                                            asynchronous: true
                                            smooth: true
                                        }

                                        Text {
                                            visible: !notifIconImg.visible
                                            anchors.centerIn: parent
                                            text: "\uf0f3"
                                            font.family: "MesloLGLDZ Nerd Font"
                                            color: notifCard.accent
                                            font.pixelSize: 10
                                        }
                                    }

                                    Text {
                                        text: notifCard.modelData.appName || "Notification"
                                        color: Qt.alpha(Colors.fg, 0.65)
                                        font.pixelSize: 10
                                        font.bold: true
                                        elide: Text.ElideRight
                                        Layout.fillWidth: true
                                    }

                                    Text {
                                        visible: (notifCard.modelData.time || "") !== ""
                                        text: notifCard.modelData.time || ""
                                        color: Qt.alpha(Colors.fg, 0.50)
                                        font.pixelSize: 9
                                    }

                                    Rectangle {
                                        visible: notifCard.urgTag !== ""
                                        height: 16
                                        implicitWidth: urgTxt.implicitWidth + 10
                                        radius: 8
                                        color: Qt.rgba(notifCard.accent.r, notifCard.accent.g, notifCard.accent.b, 0.24)

                                        Text {
                                            id: urgTxt
                                            anchors.centerIn: parent
                                            text: notifCard.urgTag
                                            color: notifCard.accent
                                            font.pixelSize: 8
                                            font.bold: true
                                        }
                                    }

                                    Rectangle {
                                        width: 22
                                        height: 22
                                        radius: 11
                                        color: dismissMa.containsMouse ? Qt.alpha(Colors.urgent, 0.22) : Qt.alpha(Colors.fg, 0.10)

                                        Behavior on color { ColorAnimation { duration: 120 } }

                                        Text {
                                            anchors.centerIn: parent
                                            text: "\uf00d"
                                            font.family: "MesloLGLDZ Nerd Font"
                                            color: dismissMa.containsMouse ? Colors.urgent : Qt.alpha(Colors.fg, 0.78)
                                            font.pixelSize: 9
                                        }

                                        MouseArea {
                                            id: dismissMa
                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: panel.dismissEntry(notifCard.modelData.entryId)
                                        }
                                    }
                                }

                                // Summary
                                Text {
                                    visible: notifCard.modelData.summary !== ""
                                    text: notifCard.modelData.summary
                                    color: Colors.fg
                                    font.pixelSize: 12
                                    font.bold: true
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 2
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                // Body
                                Text {
                                    visible: notifCard.modelData.body !== ""
                                    text: notifCard.modelData.body
                                    color: Qt.alpha(Colors.fg, 0.78)
                                    font.pixelSize: 10
                                    wrapMode: Text.Wrap
                                    maximumLineCount: 4
                                    elide: Text.ElideRight
                                    Layout.fillWidth: true
                                }

                                // Optional Actions (only while underlying notification object is still active)
                                RowLayout {
                                    visible: notifCard.notif && notifCard.notif.actions && notifCard.notif.actions.length > 0
                                    Layout.fillWidth: true
                                    Layout.topMargin: 3
                                    spacing: 6

                                    Repeater {
                                        model: notifCard.notif ? notifCard.notif.actions : []

                                        Rectangle {
                                            required property var modelData
                                            height: 24
                                            implicitWidth: actLabel.implicitWidth + 16
                                            radius: 10
                                            color: nActMa.containsMouse
                                                   ? Qt.rgba(notifCard.accent.r, notifCard.accent.g, notifCard.accent.b, 0.30)
                                                   : Qt.alpha(Colors.fg, 0.11)
                                            border.color: Qt.rgba(notifCard.accent.r, notifCard.accent.g, notifCard.accent.b, 0.45)
                                            border.width: 1

                                            Text {
                                                id: actLabel
                                                anchors.centerIn: parent
                                                text: modelData.text
                                                color: Colors.fg
                                                font.pixelSize: 10
                                                font.bold: true
                                            }

                                            MouseArea {
                                                id: nActMa
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: modelData.invoke()
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
