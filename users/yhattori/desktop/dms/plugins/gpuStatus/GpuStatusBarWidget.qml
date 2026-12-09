import QtQuick
import qs.Common
import qs.Widgets
import qs.Modules.Plugins

PluginComponent {
    id: root
    pluginId: "gpuStatus"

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
}
