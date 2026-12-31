pragma Singleton
import QtQuick

QtObject {
    readonly property color bg: "{{colors.surface.default.hex}}"
    readonly property color bgAlt: "{{colors.surface_container.default.hex}}"
    readonly property color fg: "{{colors.on_surface.default.hex}}"
    readonly property color primary: "{{colors.primary.default.hex}}"
    readonly property color primaryContainer: "{{colors.primary_container.default.hex}}"
    readonly property color urgent: "{{colors.error.default.hex}}"
}
