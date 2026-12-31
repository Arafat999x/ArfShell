import Quickshell
import Quickshell.Io

Scope {
    Bar {}
    DesktopWidget {}
    ClockWidget {}
    NotesWidget {}
    SettingsPanel {}

    IpcHandler {
        target: "settings"
        function toggle(): void { Settings.settingsOpen = !Settings.settingsOpen }
        function open(): void { Settings.settingsOpen = true }
        function close(): void { Settings.settingsOpen = false }
    }
}
