import QtQuick
import Quickshell.Io
import qs.Modules.Plugins

PluginComponent {
    id: root

    property string pluginDir: {
        var url = Qt.resolvedUrl(".")
        var path = url.toString()
        if (path.indexOf("file://") === 0) path = path.substring(7)
        return path
    }

    Timer {
        id: refreshTimer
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
                if (t.length > 0 && pluginService)
                    pluginService.savePluginState("gpuStatus", "gpu", t)
            }
        }
        stderr: SplitParser { onRead: line => {} }
    }
}
