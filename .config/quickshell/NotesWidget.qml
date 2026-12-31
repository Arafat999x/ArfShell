import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts

DesktopWidgetFrame {
    id: notes

    property string saveStatus: ""
    property bool loadingNotes: false

    stateFileName: "notes-widget-state.json"
    layerNamespace: "quickshell-notes-widget"
    widgetVisible: Settings.showNotesWidget
    showHeader: true
    widgetTitle: "Notes"
    widgetIcon: "\uf249"
    dragHeaderOnly: true
    headerDragHeight: 40
    keyboardFocusActive: noteEdit.activeFocus

    defaultAnchor: "bottom-left"
    defaultOffsetX: 16
    defaultOffsetY: 16
    defaultWidth: 280
    defaultHeight: 204
    minWidth: 200
    maxWidth: 540
    minHeight: 140
    maxHeight: 460

    onLockedChanged: {
        if (locked && noteEdit.activeFocus) {
            noteEdit.focus = false
        }
    }

    function loadNotes() {
        notes.loadingNotes = true
        const raw = notesFile.text()
        if (typeof raw === "string") {
            noteEdit.text = raw
        }
        notes.loadingNotes = false
    }

    function saveNotesNow() {
        saveNotesTimer.stop()
        notesFile.setText(noteEdit.text)
        notes.saveStatus = "Saved"
        clearStatusTimer.restart()
    }

    Component.onCompleted: loadNotes()

    FileView {
        id: notesFile
        path: Quickshell.shellDir + "/desktop-notes.txt"
        preload: true
        blockLoading: true
        printErrors: false
        atomicWrites: true
        onLoaded: {
            if (!noteEdit.activeFocus) {
                notes.loadNotes()
            }
        }
    }

    Timer {
        id: saveNotesTimer
        interval: 400
        repeat: false
        onTriggered: notes.saveNotesNow()
    }

    Timer {
        id: clearStatusTimer
        interval: 1500
        repeat: false
        onTriggered: notes.saveStatus = ""
    }

    headerExtraData: Text {
        visible: notes.saveStatus !== ""
        text: notes.saveStatus
        font.family: "MesloLGLDZ Nerd Font"
        font.pixelSize: 9
        color: notes.saveStatus === "Saved"
               ? Qt.alpha(Colors.primary, 0.85)
               : Qt.alpha(Colors.fg, 0.55)
        anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    }

    Rectangle {
        anchors.fill: parent
        radius: 10
        color: noteEdit.activeFocus
               ? Qt.alpha(Colors.bgAlt, 0.92)
               : Qt.alpha(Colors.bgAlt, 0.62)
        border.color: noteEdit.activeFocus
                      ? Qt.alpha(Colors.primary, 0.45)
                      : Qt.alpha(Colors.fg, 0.10)
        border.width: 1
        clip: true

        Flickable {
            id: noteFlick
            anchors {
                fill: parent
                margins: 10
            }
            contentWidth: width
            contentHeight: Math.max(height, noteEdit.paintedHeight + 6)
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            TextEdit {
                id: noteEdit
                width: noteFlick.width
                height: Math.max(noteFlick.height, paintedHeight)
                enabled: !notes.locked
                readOnly: notes.locked
                wrapMode: TextEdit.Wrap
                selectByMouse: true
                color: Colors.fg
                selectionColor: Qt.alpha(Colors.primary, 0.35)
                selectedTextColor: Colors.fg
                font.family: "MesloLGLDZ Nerd Font"
                font.pixelSize: 12
                cursorVisible: activeFocus

                onTextChanged: {
                    if (notes.loadingNotes) return
                    notes.saveStatus = "Saving..."
                    saveNotesTimer.restart()
                }

                Keys.onEscapePressed: {
                    focus = false
                    notes.saveNotesNow()
                }
            }

            Text {
                anchors.top: parent.top
                anchors.left: parent.left
                visible: noteEdit.text.length === 0 && !noteEdit.activeFocus
                text: notes.locked ? "Locked" : "Click to jot a note..."
                font.family: "MesloLGLDZ Nerd Font"
                font.pixelSize: 11
                color: Qt.alpha(Colors.fg, 0.40)
            }
        }
    }
}
