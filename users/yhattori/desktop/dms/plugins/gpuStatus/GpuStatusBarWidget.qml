import QtQuick
import qs.Common
import qs.Widgets
import qs.Modules.Plugins
import Quickshell.Io

PluginComponent {
    id: root
    pluginId: "gpuStatus"

    // Override the default left-click (popout) to re-enable the internal panel
    // (eDP-1) before undocking the eGPU, so the desktop has a fallback display
    // when the external monitors drop with the cable. This replaces the old
    // Mod+Shift+D keybind. Idempotent — harmless if already undocked.
    pillClickAction: function() {
        undockPrep.running = true
    }

    property string gpu: "…"

    function loadGpu() {
        if (!pluginService) return
        var v = pluginService.loadPluginState("gpuStatus", "gpu", "unknown")
        root.gpu = v
    }

    Component.onCompleted: root.loadGpu()

    Timer {
        interval: 5000
        running: true
        repeat: true
        onTriggered: root.loadGpu()
    }

    horizontalBarPill: Component {
        StyledRect {
            implicitWidth: row.implicitWidth + Theme.spacingS * 2
            height: parent.widgetThickness
            radius: Theme.cornerRadius
            color: Theme.surfaceContainerHigh

            Row {
                id: row
                anchors.centerIn: parent
                spacing: Theme.spacingXS

                StyledText {
                    text: root.gpu
                    color: root.gpu === "eGPU" ? Theme.primary : Theme.widgetTextColor
                    font.pixelSize: Theme.fontSizeMedium
                    font.bold: true
                }
            }
        }
    }

    verticalBarPill: Component {
        StyledRect {
            implicitHeight: row.implicitHeight + Theme.spacingS * 2
            width: parent.widgetThickness
            radius: Theme.cornerRadius
            color: Theme.surfaceContainerHigh

            Column {
                id: row
                anchors.centerIn: parent
                spacing: Theme.spacingXS

                StyledText {
                    text: root.gpu
                    color: root.gpu === "eGPU" ? Theme.primary : Theme.widgetTextColor
                    font.pixelSize: Theme.fontSizeMedium
                    font.bold: true
                }
            }
        }
    }

    Process {
        id: undockPrep
        command: ["niri", "msg", "output", "eDP-1", "on"]
    }
}
