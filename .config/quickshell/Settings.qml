pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: settings

    property bool showDesktopWidget: true
    property bool showClockWidget: true
    property bool showNotesWidget: true
    property bool mediaPopupPinned: false
    property bool mediaPopupAutoShow: true
    property string barEdge: "top"          // "top", "bottom", "left", "right"
    property string barOpacityPreset: "balanced" // "frosted", "balanced", "solid"
    property bool fullscreenAutoHide: true
    property var lastGoodMonitorModes: ({})

    // Live UI state (not persisted)
    property bool settingsOpen: false
    property int resetWidgetsTrigger: 0
    property bool loaded: false

    readonly property bool barIsVertical: barEdge === "left" || barEdge === "right"
    readonly property real barBgAlpha: {
        if (barOpacityPreset === "frosted") return 0.62
        if (barOpacityPreset === "solid") return 0.96
        return 0.85
    }
    readonly property real cardBgAlpha: {
        if (barOpacityPreset === "frosted") return 0.68
        if (barOpacityPreset === "solid") return 0.94
        return 0.80
    }
    readonly property real barBorderAlpha: {
        if (barOpacityPreset === "frosted") return 0.28
        if (barOpacityPreset === "solid") return 0.16
        return 0.20
    }

    function requestResetWidgets() {
        resetWidgetsTrigger += 1
    }

    function normalizeEdge(edge) {
        if (edge === "top" || edge === "bottom" || edge === "left" || edge === "right")
            return edge
        return "top"
    }

    function setLastGoodMonitorMode(outputName, modeInfo) {
        if (!outputName || !modeInfo) return
        const next = Object.assign({}, lastGoodMonitorModes || {})
        next[String(outputName)] = modeInfo
        lastGoodMonitorModes = next
        scheduleSave()
    }

    function normalizeOpacityPreset(preset) {
        if (preset === "frosted" || preset === "balanced" || preset === "solid")
            return preset
        return "balanced"
    }

    function load() {
        const raw = settingsFile.text()
        if (!raw || raw.trim() === "") {
            loaded = true
            return
        }
        try {
            const data = JSON.parse(raw)
            if (typeof data.showDesktopWidget === "boolean") showDesktopWidget = data.showDesktopWidget
            if (typeof data.showClockWidget === "boolean") showClockWidget = data.showClockWidget
            if (typeof data.showNotesWidget === "boolean") showNotesWidget = data.showNotesWidget
            if (typeof data.mediaPopupPinned === "boolean") mediaPopupPinned = data.mediaPopupPinned
            if (typeof data.mediaPopupAutoShow === "boolean") mediaPopupAutoShow = data.mediaPopupAutoShow
            if (typeof data.barEdge === "string") barEdge = normalizeEdge(data.barEdge)
            if (typeof data.barOpacityPreset === "string") barOpacityPreset = normalizeOpacityPreset(data.barOpacityPreset)
            if (typeof data.fullscreenAutoHide === "boolean") fullscreenAutoHide = data.fullscreenAutoHide
            if (data.lastGoodMonitorModes && typeof data.lastGoodMonitorModes === "object" && !Array.isArray(data.lastGoodMonitorModes)) {
                lastGoodMonitorModes = data.lastGoodMonitorModes
            }
        } catch (e) {
            // Ignore malformed settings.json and keep defaults
        }
        loaded = true
    }

    function saveNow() {
        if (!loaded) return
        const payload = {
            showDesktopWidget: showDesktopWidget,
            showClockWidget: showClockWidget,
            showNotesWidget: showNotesWidget,
            mediaPopupPinned: mediaPopupPinned,
            mediaPopupAutoShow: mediaPopupAutoShow,
            barEdge: normalizeEdge(barEdge),
            barOpacityPreset: normalizeOpacityPreset(barOpacityPreset),
            fullscreenAutoHide: fullscreenAutoHide,
            lastGoodMonitorModes: lastGoodMonitorModes || ({})
        }
        settingsFile.setText(JSON.stringify(payload, null, 2) + "\n")
    }

    function scheduleSave() {
        if (!loaded) return
        saveTimer.restart()
    }

    onShowDesktopWidgetChanged: scheduleSave()
    onShowClockWidgetChanged: scheduleSave()
    onShowNotesWidgetChanged: scheduleSave()
    onMediaPopupPinnedChanged: scheduleSave()
    onMediaPopupAutoShowChanged: scheduleSave()
    onBarEdgeChanged: scheduleSave()
    onBarOpacityPresetChanged: scheduleSave()
    onFullscreenAutoHideChanged: scheduleSave()

    property Timer saveTimer: Timer {
        interval: 150
        repeat: false
        onTriggered: settings.saveNow()
    }

    property FileView settingsFile: FileView {
        path: Quickshell.shellDir + "/settings.json"
        preload: true
        blockLoading: true
        printErrors: false
        atomicWrites: true
        onLoaded: settings.load()
    }

    Component.onCompleted: load()
}
