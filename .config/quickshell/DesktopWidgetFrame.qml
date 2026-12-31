import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

PanelWindow {
    id: frame

    property string stateFileName: ""
    property string layerNamespace: "quickshell-desktop-widget"
    property bool widgetVisible: true
    property bool showHeader: true
    property string widgetTitle: ""
    property string widgetIcon: ""
    property bool dragHeaderOnly: false
    property bool keyboardFocusActive: false
    property real headerDragHeight: 40

    property string defaultAnchor: "bottom-right"
    property real defaultOffsetX: 16
    property real defaultOffsetY: 16
    property real defaultWidth: 264
    property real defaultHeight: 152
    property int minWidth: 200
    property int maxWidth: 540
    property int minHeight: 110
    property int maxHeight: 480

    property bool locked: false
    property real posX: 0
    property real posY: 0
    property real cardWidth: defaultWidth
    property real cardHeight: defaultHeight
    property bool hasSavedPos: false
    property bool positionInitialized: false

    readonly property bool gestureActive: rootInput.pressed && rootInput.activeMode !== ""
    readonly property bool isInteracting: gestureActive

    default property alias bodyData: bodySlot.data
    property alias headerExtraData: headerExtraSlot.data

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }

    color: "transparent"
    exclusiveZone: 0
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: (!frame.locked && frame.keyboardFocusActive)
                                 ? WlrKeyboardFocus.OnDemand
                                 : WlrKeyboardFocus.None
    WlrLayershell.namespace: frame.layerNamespace

    mask: Region {
        item: frame.gestureActive ? rootItem : (frame.locked ? lockBtn : card)
    }

    visible: frame.widgetVisible && (!Settings.fullscreenAutoHide || !(Hyprland.focusedWorkspace && Hyprland.focusedWorkspace.hasFullscreen))

    function clampWidth(wVal) {
        const availW = rootItem.width > 0 ? Math.max(frame.minWidth, rootItem.width - 16) : frame.maxWidth
        return Math.max(frame.minWidth, Math.min(Math.min(frame.maxWidth, availW), wVal))
    }

    function clampHeight(hVal) {
        const availH = rootItem.height > 0 ? Math.max(frame.minHeight, rootItem.height - 16) : frame.maxHeight
        return Math.max(frame.minHeight, Math.min(Math.min(frame.maxHeight, availH), hVal))
    }

    function clampX(xVal) {
        const maxX = Math.max(8, rootItem.width - frame.cardWidth - 8)
        return Math.max(8, Math.min(maxX, xVal))
    }

    function clampY(yVal) {
        const maxY = Math.max(8, rootItem.height - frame.cardHeight - 8)
        return Math.max(8, Math.min(maxY, yVal))
    }

    function applyDefaultPosition() {
        frame.cardWidth = frame.clampWidth(frame.defaultWidth)
        frame.cardHeight = frame.clampHeight(frame.defaultHeight)
        let defX = frame.defaultOffsetX
        let defY = frame.defaultOffsetY
        if (frame.defaultAnchor.indexOf("right") !== -1) {
            defX = rootItem.width - frame.cardWidth - frame.defaultOffsetX
        } else if (frame.defaultAnchor.indexOf("center-x") !== -1) {
            defX = (rootItem.width - frame.cardWidth) / 2
        }
        if (frame.defaultAnchor.indexOf("bottom") !== -1) {
            defY = rootItem.height - frame.cardHeight - frame.defaultOffsetY
        } else if (frame.defaultAnchor.indexOf("center-y") !== -1) {
            defY = (rootItem.height - frame.cardHeight) / 2
        }
        frame.posX = frame.clampX(defX)
        frame.posY = frame.clampY(defY)
        frame.positionInitialized = true
    }

    function resetPosition() {
        frame.hasSavedPos = false
        frame.positionInitialized = false
        frame.locked = false
        if (rootItem.width > 0 && rootItem.height > 0) {
            frame.applyDefaultPosition()
        } else {
            frame.cardWidth = frame.defaultWidth
            frame.cardHeight = frame.defaultHeight
        }
        frame.saveState()
    }

    function syncBounds() {
        if (rootItem.width <= 0 || rootItem.height <= 0) return

        frame.cardWidth = frame.clampWidth(frame.cardWidth)
        frame.cardHeight = frame.clampHeight(frame.cardHeight)

        if (!frame.positionInitialized) {
            if (frame.hasSavedPos) {
                frame.posX = frame.clampX(frame.posX)
                frame.posY = frame.clampY(frame.posY)
                frame.positionInitialized = true
            } else {
                frame.applyDefaultPosition()
            }
        } else {
            frame.posX = frame.clampX(frame.posX)
            frame.posY = frame.clampY(frame.posY)
        }
    }

    function loadState() {
        if (frame.stateFileName === "") return
        const raw = stateFile.text()
        if (!raw || raw.trim() === "") return
        try {
            const data = JSON.parse(raw)
            if (typeof data.width === "number" && isFinite(data.width)) {
                frame.cardWidth = Math.max(frame.minWidth, Math.min(frame.maxWidth, data.width))
            }
            if (typeof data.height === "number" && isFinite(data.height)) {
                frame.cardHeight = Math.max(frame.minHeight, Math.min(frame.maxHeight, data.height))
            }
            if (typeof data.x === "number" && isFinite(data.x) && typeof data.y === "number" && isFinite(data.y)) {
                frame.posX = data.x
                frame.posY = data.y
                frame.hasSavedPos = true
                frame.positionInitialized = false
            }
            if (typeof data.locked === "boolean") {
                frame.locked = data.locked
            }
        } catch (e) {
            // Ignore malformed state file and fall back to defaults
        }
    }

    function saveState() {
        saveDebounceTimer.stop()
        if (frame.stateFileName === "") return
        const payload = {
            x: Math.round(frame.posX),
            y: Math.round(frame.posY),
            width: Math.round(frame.cardWidth),
            height: Math.round(frame.cardHeight),
            locked: frame.locked
        }
        stateFile.setText(JSON.stringify(payload, null, 2) + "\n")
    }

    function scheduleSaveState() {
        if (frame.stateFileName === "") return
        saveDebounceTimer.restart()
    }

    Component.onCompleted: {
        loadState()
        syncBounds()
    }

    Connections {
        target: Settings
        function onResetWidgetsTriggerChanged() {
            frame.resetPosition()
        }
    }

    Timer {
        id: saveDebounceTimer
        interval: 250
        repeat: false
        onTriggered: frame.saveState()
    }

    FileView {
        id: stateFile
        path: frame.stateFileName !== "" ? (Quickshell.shellDir + "/" + frame.stateFileName) : ""
        preload: true
        blockLoading: true
        printErrors: false
        atomicWrites: true
        onLoaded: {
            frame.loadState()
            frame.syncBounds()
        }
    }

    Item {
        id: rootItem
        anchors.fill: parent
        onWidthChanged: frame.syncBounds()
        onHeightChanged: frame.syncBounds()

        // Stationary screen-space pointer handler:
        // captures press-time anchor state, applies deltas on move, and expands
        // the input mask across rootItem while pressed so fast flicks never lose grab.
        MouseArea {
            id: rootInput
            anchors.fill: parent
            z: 0
            enabled: !frame.locked
            hoverEnabled: true
            preventStealing: true

            property string activeMode: ""
            property string hoverMode: ""
            property real startMouseX: 0
            property real startMouseY: 0
            property real startCardX: 0
            property real startCardY: 0
            property real startW: 0
            property real startH: 0

            function hitMode(mx, my) {
                const insideCard = mx >= card.x && mx <= card.x + card.width
                                   && my >= card.y && my <= card.y + card.height
                if (!insideCard) return ""

                const edge = 10
                const nearLeft = mx <= card.x + edge
                const nearRight = mx >= card.x + card.width - edge
                const nearTop = my <= card.y + edge
                const nearBottom = my >= card.y + card.height - edge

                if (nearLeft && nearTop) return "resize-nw"
                if (nearRight && nearTop) return "resize-ne"
                if (nearLeft && nearBottom) return "resize-sw"
                if (nearRight && nearBottom) return "resize-se"
                if (nearLeft) return "resize-w"
                if (nearRight) return "resize-e"
                if (nearTop) return "resize-n"
                if (nearBottom) return "resize-s"

                if (!frame.dragHeaderOnly || my <= card.y + frame.headerDragHeight) return "drag"
                return ""
            }

            cursorShape: {
                const mode = pressed ? activeMode : hoverMode
                if (mode === "resize-nw" || mode === "resize-se") return Qt.SizeFDiagCursor
                if (mode === "resize-ne" || mode === "resize-sw") return Qt.SizeBDiagCursor
                if (mode === "resize-w" || mode === "resize-e") return Qt.SizeHorCursor
                if (mode === "resize-n" || mode === "resize-s") return Qt.SizeVerCursor
                if (mode === "drag") return pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                return Qt.ArrowCursor
            }

            onPressed: mouse => {
                const mode = hitMode(mouse.x, mouse.y)
                if (mode === "") {
                    activeMode = ""
                    mouse.accepted = false
                    return
                }
                activeMode = mode
                startMouseX = mouse.x
                startMouseY = mouse.y
                startCardX = frame.posX
                startCardY = frame.posY
                startW = frame.cardWidth
                startH = frame.cardHeight
            }

            onPositionChanged: mouse => {
                if (!pressed) {
                    hoverMode = hitMode(mouse.x, mouse.y)
                    return
                }
                if (activeMode === "") return

                const dx = mouse.x - startMouseX
                const dy = mouse.y - startMouseY

                if (activeMode === "drag") {
                    frame.posX = frame.clampX(startCardX + dx)
                    frame.posY = frame.clampY(startCardY + dy)
                } else {
                    const rightEdge = startCardX + startW
                    const bottomEdge = startCardY + startH

                    if (activeMode === "resize-e" || activeMode === "resize-ne" || activeMode === "resize-se") {
                        const maxW = Math.min(frame.maxWidth, Math.max(frame.minWidth, rootItem.width - startCardX - 8))
                        frame.cardWidth = Math.max(frame.minWidth, Math.min(maxW, startW + dx))
                    }
                    if (activeMode === "resize-w" || activeMode === "resize-nw" || activeMode === "resize-sw") {
                        const maxW = Math.min(frame.maxWidth, Math.max(frame.minWidth, rightEdge - 8))
                        const newW = Math.max(frame.minWidth, Math.min(maxW, startW - dx))
                        frame.cardWidth = newW
                        frame.posX = frame.clampX(rightEdge - newW)
                    }
                    if (activeMode === "resize-s" || activeMode === "resize-sw" || activeMode === "resize-se") {
                        const maxH = Math.min(frame.maxHeight, Math.max(frame.minHeight, rootItem.height - startCardY - 8))
                        frame.cardHeight = Math.max(frame.minHeight, Math.min(maxH, startH + dy))
                    }
                    if (activeMode === "resize-n" || activeMode === "resize-nw" || activeMode === "resize-ne") {
                        const maxH = Math.min(frame.maxHeight, Math.max(frame.minHeight, bottomEdge - 8))
                        const newH = Math.max(frame.minHeight, Math.min(maxH, startH - dy))
                        frame.cardHeight = newH
                        frame.posY = frame.clampY(bottomEdge - newH)
                    }
                }
                frame.scheduleSaveState()
            }

            onExited: {
                if (!pressed) hoverMode = ""
            }

            onReleased: {
                if (activeMode !== "") {
                    activeMode = ""
                    frame.saveState()
                }
            }

            onCanceled: {
                if (activeMode !== "") {
                    activeMode = ""
                    frame.saveState()
                }
            }
        }

        Rectangle {
            id: card
            z: 1
            x: frame.posX
            y: frame.posY
            width: frame.cardWidth
            height: frame.cardHeight
            radius: 18
            color: Qt.alpha(Colors.bg, Settings.cardBgAlpha)
            border.color: frame.isInteracting
                          ? Qt.alpha(Colors.primary, 0.58)
                          : Qt.alpha(Colors.primary, 0.24)
            border.width: 1
            clip: true

            Rectangle {
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                height: 48
                gradient: Gradient {
                    GradientStop { position: 0.0; color: Qt.alpha(Colors.primary, 0.10) }
                    GradientStop { position: 1.0; color: Qt.alpha(Colors.bg, 0.0) }
                }
            }

            ColumnLayout {
                anchors {
                    fill: parent
                    margins: 12
                }
                spacing: 8

                RowLayout {
                    id: headerRow
                    visible: frame.showHeader
                    Layout.fillWidth: true
                    Layout.rightMargin: 26
                    spacing: 8

                    Text {
                        visible: frame.widgetIcon !== ""
                        text: frame.widgetIcon
                        font.family: "MesloLGLDZ Nerd Font"
                        font.pixelSize: 13
                        color: Colors.primary
                    }

                    Text {
                        visible: frame.widgetTitle !== ""
                        text: frame.widgetTitle
                        font.family: "MesloLGLDZ Nerd Font"
                        font.pixelSize: 12
                        font.bold: true
                        color: Colors.fg
                        elide: Text.ElideRight
                        Layout.fillWidth: true
                    }

                    Item {
                        id: headerExtraSlot
                        Layout.preferredWidth: childrenRect.width
                        Layout.preferredHeight: 20
                        visible: children.length > 0
                    }
                }

                Rectangle {
                    visible: frame.showHeader
                    Layout.fillWidth: true
                    height: 1
                    color: Qt.alpha(Colors.fg, 0.12)
                }

                Item {
                    id: bodySlot
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                }
            }

            Rectangle {
                id: lockBtn
                z: 5
                anchors {
                    top: parent.top
                    right: parent.right
                    topMargin: 12
                    rightMargin: 12
                }
                width: 20
                height: 20
                radius: 6
                color: frame.locked
                       ? Qt.alpha(Colors.bgAlt, 0.85)
                       : (lockMa.containsMouse ? Qt.alpha(Colors.primary, 0.24) : Qt.alpha(Colors.primary, 0.14))
                border.color: frame.locked
                              ? Qt.alpha(Colors.fg, 0.14)
                              : Qt.alpha(Colors.primary, 0.35)
                border.width: 1

                Text {
                    anchors.centerIn: parent
                    text: frame.locked ? "\uf023" : "\uf09c"
                    font.family: "MesloLGLDZ Nerd Font"
                    font.pixelSize: 10
                    color: frame.locked
                           ? (lockMa.containsMouse ? Colors.fg : Qt.alpha(Colors.fg, 0.65))
                           : Colors.primary
                }

                MouseArea {
                    id: lockMa
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        frame.locked = !frame.locked
                        frame.saveState()
                    }
                }
            }

            Item {
                id: resizeIndicator
                z: 4
                visible: !frame.locked
                anchors {
                    right: parent.right
                    bottom: parent.bottom
                    margins: 4
                }
                width: 12
                height: 12

                Rectangle {
                    width: 8
                    height: 1.5
                    radius: 1
                    rotation: -45
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: 1
                    anchors.verticalCenterOffset: 1
                    color: rootInput.activeMode.indexOf("resize") === 0 || rootInput.hoverMode.indexOf("resize") === 0
                           ? Colors.primary
                           : Qt.alpha(Colors.fg, 0.38)
                }

                Rectangle {
                    width: 4
                    height: 1.5
                    radius: 1
                    rotation: -45
                    anchors.centerIn: parent
                    anchors.horizontalCenterOffset: 3
                    anchors.verticalCenterOffset: 3
                    color: rootInput.activeMode.indexOf("resize") === 0 || rootInput.hoverMode.indexOf("resize") === 0
                           ? Colors.primary
                           : Qt.alpha(Colors.fg, 0.38)
                }
            }
        }
    }
}
