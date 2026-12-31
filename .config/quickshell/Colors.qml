pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: colors

    property color bg: "#0f1416"
    property color bgAlt: "#1b2022"
    property color fg: "#dee3e6"
    property color primary: "#85d2e8"
    property color primaryContainer: "#004e5d"
    property color urgent: "#ffb4ab"

    readonly property string colorsPath: (Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")) + "/arfshell/colors.json"

    function applyColors(raw) {
        if (!raw || raw.trim() === "") return
        try {
            const data = JSON.parse(raw)
            if (typeof data.bg === "string") colors.bg = data.bg
            if (typeof data.bgAlt === "string") colors.bgAlt = data.bgAlt
            if (typeof data.fg === "string") colors.fg = data.fg
            if (typeof data.primary === "string") colors.primary = data.primary
            if (typeof data.primaryContainer === "string") colors.primaryContainer = data.primaryContainer
            if (typeof data.urgent === "string") colors.urgent = data.urgent
        } catch (e) {
            // Keep current colors if file is temporarily empty or invalid
        }
    }

    function refreshFromDisk() {
        colorsFile.reload()
        readProc.running = false
        readProc.running = true
    }

    property FileView colorsFile: FileView {
        path: colors.colorsPath
        watchChanges: true
        preload: true
        blockLoading: true
        printErrors: false
        onFileChanged: colorsFile.reload()
        onLoaded: colors.applyColors(text())
    }

    property Process readProc: Process {
        command: ["cat", colors.colorsPath]
        stdout: StdioCollector {
            onStreamFinished: colors.applyColors(text)
        }
    }

    Component.onCompleted: colors.refreshFromDisk()
}
