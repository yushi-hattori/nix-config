import QtQuick
import Quickshell
import Quickshell.Io
import qs.Common
import qs.Modules.Plugins

DesktopPluginComponent {
    id: root

    minWidth: 120
    minHeight: 60
    property real defaultWidth: 150
    property real defaultHeight: 70

    property string gpu: "…"

    property string pluginDir: {
        var url = Qt.resolvedUrl(".")
        var path = url.toString()
        if (path.indexOf("file://") === 0) path = path.substring(7)
        return path
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: detectProcess.running = true
    }

    Process {
        id: detectProcess
        command: ["sh", root.pluginDir + "gpu-status.sh"]
        stdout: SplitParser {
            onRead: line => {
                var t = line.trim()
                if (t.length > 0) root.gpu = t
            }
        }
        stderr: SplitParser { onRead: line => {} }
    }

    Rectangle {
        anchors.fill: parent
        radius: Theme.cornerRadius
        color: Theme.withAlpha(Theme.surfaceContainer, 0.85)
        border.color: root.editMode ? Theme.primary : "transparent"
        border.width: root.editMode ? 2 : 0

        Column {
            anchors.centerIn: parent
            spacing: 2

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: "GPU"
                color: Theme.onSurfaceVariant
                font.pixelSize: Theme.fontSizeSmall
            }

            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.gpu
                color: root.gpu === "eGPU" ? Theme.primary : Theme.surfaceText
                font.pixelSize: Theme.fontSizeLarge
                font.bold: true
            }
        }
    }
}
