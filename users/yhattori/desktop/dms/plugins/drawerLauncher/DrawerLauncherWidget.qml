import QtQuick
import qs.Common
import qs.DCommon.Widgets
import qs.Modules.Plugins
import Quickshell.Io

PluginComponent {
    id: root
    pluginId: "drawerLauncher"

    property string pluginDir: {
        var url = Qt.resolvedUrl(".")
        var path = url.toString()
        if (path.indexOf("file://") === 0) path = path.substring(7)
        return path
    }

    // Override the default left-click (popout) to toggle nwg-drawer instead.
    pillClickAction: function() {
        launch.running = true
    }

    horizontalBarPill: Component {
        StyledRect {
            implicitWidth: icon.implicitWidth + Theme.spacingS * 2
            height: parent.widgetThickness
            radius: Theme.cornerRadius
            color: "transparent"

            DIcon {
                id: icon
                anchors.centerIn: parent
                name: "apps"
                size: root.iconSize
                color: Theme.widgetIconColor
            }
        }
    }

    verticalBarPill: Component {
        StyledRect {
            implicitHeight: icon.implicitHeight + Theme.spacingS * 2
            width: parent.widgetThickness
            radius: Theme.cornerRadius
            color: "transparent"

            DIcon {
                id: icon
                anchors.centerIn: parent
                name: "apps"
                size: root.iconSize
                color: Theme.widgetIconColor
            }
        }
    }

    Process {
        id: launch
        command: ["sh", root.pluginDir + "launch.sh"]
    }
}
