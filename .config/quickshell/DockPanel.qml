import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: dock

    required property int bottomInset
    required property int cornerRadius
    required property color surfaceColor
    required property color fieldColor
    required property color textColor
    required property color accentColor

    readonly property int iconSize: 50
    readonly property int itemSpacing: 6
    readonly property int groupSpacing: 6
    readonly property int separatorWidth: 1
    readonly property int horizontalPadding: 12
    readonly property int verticalPadding: 8
    readonly property int bottomPadding: 0
    readonly property int labelHeight: 12
    readonly property int labelGap: 3
    readonly property int joinRadius: 8
    readonly property int bodyHeight: iconSize + labelGap + labelHeight + verticalPadding + bottomPadding
    readonly property string monitorName: screen?.name ?? ""
    readonly property real maxBodyWidth: Math.max(1, (screen?.width ?? 1000) - 24 - 2 * cornerRadius)
    property int refreshTick: 0

    readonly property var workspaceGroups: {
        refreshTick
        const groups = []
        for (const workspace of Hyprland.workspaces.values) {
            if (workspace.monitor?.name !== monitorName)
                continue
            const special = workspace.type === "special" || workspace.name.startsWith("special:")
            if (!special && !(workspace.id > 0))
                continue
            const windows = workspace.toplevels?.values ?? []
            if (windows.length === 0)
                continue
            groups.push({
                workspaceId: workspace.id,
                workspaceName: workspace.name,
                special: special,
                windows: windows
            })
        }
        groups.sort((left, right) => {
            if (left.special !== right.special)
                return left.special ? 1 : -1
            if (left.special)
                return left.workspaceName.localeCompare(right.workspaceName)
            return left.workspaceId - right.workspaceId
        })
        return groups
    }

    readonly property real contentWidth: {
        let width = 0
        for (let index = 0; index < workspaceGroups.length; index++) {
            const windows = workspaceGroups[index].windows
            width += windows.length * iconSize + Math.max(0, windows.length - 1) * itemSpacing
            if (index > 0)
                width += separatorWidth + itemSpacing
        }
        width += Math.max(0, workspaceGroups.length - 1) * groupSpacing
        return width
    }

    readonly property real bodyWidth: Math.max(1, Math.min(maxBodyWidth, contentWidth + 2 * horizontalPadding))

    property bool expanded: false
    property real revealProgress: expanded ? 1 : 0

    function toggle() {
        if (workspaceGroups.length === 0)
            return
        expanded = !expanded
    }

    function dismiss() {
        expanded = false
    }

    function focusWindow(toplevel) {
        if (!toplevel)
            return
        pendingWindow = toplevel
        dismiss()
        focusDispatch.restart()
    }

    property var pendingWindow: null

    Timer {
        id: focusDispatch
        interval: 100
        onTriggered: {
            const toplevel = dock.pendingWindow
            dock.pendingWindow = null
            if (!toplevel)
                return
            Hyprland.dispatch('hl.dsp.focus({ window = "address:0x' + toplevel.address + '" })')
        }
    }

    Behavior on revealProgress {
        NumberAnimation { duration: 270; easing.type: Easing.InOutCubic }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name === "openwindow" || event.name === "closewindow" || event.name === "movewindow"
                    || event.name === "workspace" || event.name === "activespecial")
                dock.refreshTick++
        }
    }

    anchors.bottom: true
    margins.bottom: bottomInset
    implicitWidth: bodyWidth + 2 * joinRadius
    implicitHeight: bodyHeight
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    focusable: false
    mask: Region { item: reveal.visible ? reveal : null }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:dock"

    HyprlandFocusGrab {
        windows: [dock]
        active: dock.expanded && dock.revealProgress >= 0.98
        onCleared: dock.dismiss()
    }

    PanelJoins {
        panelBody: reveal
        fillColor: dock.surfaceColor
        cornerRadius: dock.joinRadius
        bottomCentered: true
    }

    Rectangle {
        id: reveal

        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: dock.bodyWidth
        height: parent.height * dock.revealProgress
        visible: height > 0
        opacity: Math.min(1, height / dock.cornerRadius)
        clip: true
        color: dock.surfaceColor
        topLeftRadius: Math.min(dock.cornerRadius, height)
        topRightRadius: topLeftRadius

        Item {
            id: content

            anchors.bottom: parent.bottom
            width: parent.width
            height: dock.bodyHeight
            opacity: Math.max(0, (dock.revealProgress - 0.6) / 0.4)
            enabled: dock.expanded

            Row {
                id: groupsRow

                anchors.left: parent.left
                anchors.top: parent.top
                anchors.leftMargin: dock.horizontalPadding
                anchors.topMargin: dock.verticalPadding
                spacing: dock.groupSpacing

                Repeater {
                    model: dock.workspaceGroups

                    delegate: Item {
                        id: group

                        required property var modelData
                        required property int index
                        width: groupRow.implicitWidth
                        height: dock.iconSize + dock.labelGap + dock.labelHeight

                        Row {
                            id: groupRow
                            spacing: dock.itemSpacing

                            Item {
                                visible: group.index > 0
                                width: dock.separatorWidth
                                height: dock.iconSize

                                Rectangle {
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: parent.width
                                    height: 26
                                    radius: width / 2
                                    color: dock.accentColor
                                    opacity: 0.22
                                }
                            }

                            Row {
                                id: iconsRow
                                spacing: dock.itemSpacing

                                Repeater {
                                    model: group.modelData.windows

                                    delegate: Item {
                                        id: appTile

                                        required property var modelData
                                        width: dock.iconSize
                                        height: dock.iconSize

                                        readonly property var desktopEntry: DesktopEntries.byId(modelData.wayland?.appId ?? "")
                                            ?? DesktopEntries.heuristicLookup(modelData.wayland?.appId ?? "")

                                        Rectangle {
                                            anchors.fill: parent
                                            radius: 10
                                            color: hover.containsMouse ? Qt.alpha(dock.accentColor, 0.14) : "transparent"

                                            Behavior on color {
                                                ColorAnimation { duration: 110; easing.type: Easing.InOutQuad }
                                            }
                                        }

                                        Image {
                                            anchors.centerIn: parent
                                            width: dock.iconSize
                                            height: dock.iconSize
                                            source: Quickshell.iconPath(appTile.desktopEntry?.icon ?? "application-x-executable",
                                                                        "application-x-executable")
                                            sourceSize.width: width
                                            sourceSize.height: height
                                            fillMode: Image.PreserveAspectFit
                                            asynchronous: true
                                        }

                                        MouseArea {
                                            id: hover

                                            anchors.fill: parent
                                            hoverEnabled: true
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: dock.focusWindow(appTile.modelData)
                                            Accessible.role: Accessible.Button
                                            Accessible.name: appTile.modelData.title ?? ""
                                        }
                                    }
                                }
                            }
                        }

                        Text {
                            anchors.top: groupRow.bottom
                            anchors.topMargin: dock.labelGap
                            x: groupRow.x + iconsRow.x
                            width: iconsRow.width
                            height: dock.labelHeight
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: group.modelData.special ? "S" : String(group.modelData.workspaceId)
                            color: dock.accentColor
                            opacity: 0.6
                            font.family: "Azeret Mono"
                            font.pixelSize: 9
                        }
                    }
                }
            }
        }
    }
}

