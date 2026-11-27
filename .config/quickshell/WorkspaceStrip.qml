import QtQuick
import Quickshell.Hyprland
import Quickshell.Io

Item {
    id: strip

    required property string monitorName
    required property color accentColor
    signal workspaceSelected()

    readonly property var monitor: Hyprland.monitors.values.find(item => item.name === monitorName)
    property bool specialOpen: false
    property bool receivedSpecialEvent: false
    readonly property bool specialActive: specialOpen && Hyprland.focusedMonitor?.name === monitorName
    readonly property int fadeDuration: 150
    readonly property var workspaceIds: {
        const ids = Hyprland.workspaces.values
            .filter(workspace => workspace.id > 0 && workspace.monitor?.name === monitorName)
            .map(workspace => workspace.id)
        return specialActive ? [...ids, 0] : ids
    }
    readonly property int activeWorkspaceId: specialActive ? 0 : monitor?.activeWorkspace?.id ?? -1
    readonly property var activeSlot: workspaceRow.children.find(
        item => item.workspaceId === activeWorkspaceId && item.present
    ) ?? null
    implicitWidth: workspaceRow.implicitWidth
    implicitHeight: workspaceRow.implicitHeight

    onActiveSlotChanged: {
        if (activeSlot && !ring.positioned)
            Qt.callLater(() => { ring.positioned = true })
    }

    function syncSlots() {
        for (let index = 0; index < slots.count; index++) {
            const slot = slots.get(index)
            slots.setProperty(index, "present", workspaceIds.includes(slot.workspaceId))
        }

        for (const workspaceId of workspaceIds) {
            let index = 0
            while (index < slots.count && slots.get(index).workspaceId !== 0
                    && (workspaceId === 0 || slots.get(index).workspaceId < workspaceId))
                index++
            if (index === slots.count || slots.get(index).workspaceId !== workspaceId)
                slots.insert(index, { workspaceId, present: true })
        }
    }

    function removeSlot(workspaceId) {
        for (let index = 0; index < slots.count; index++) {
            const slot = slots.get(index)
            if (slot.workspaceId === workspaceId && !slot.present) {
                slots.remove(index)
                return
            }
        }
    }

    function selectWorkspace(workspaceId) {
        workspaceSelected()
        if (workspaceId === 0)
            return

        const workspace = Hyprland.workspaces.values.find(item => item.id === workspaceId)
        if (!workspace)
            return
        if (specialActive)
            Hyprland.dispatch('hl.dsp.workspace.toggle_special("magic")')
        workspace.activate()
    }

    ListModel { id: slots }

    Component.onCompleted: syncSlots()
    onWorkspaceIdsChanged: syncSlots()

    Process {
        command: ["hyprctl", "monitors", "-j"]
        running: true
        stdout: StdioCollector {
            onStreamFinished: {
                if (strip.receivedSpecialEvent || !text)
                    return

                const output = JSON.parse(text).find(monitor => monitor.name === strip.monitorName)
                strip.specialOpen = output?.specialWorkspace?.name === "special:magic"
            }
        }
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            if (event.name !== "activespecial")
                return

            const [name, output] = event.data.split(",")
            if (output === strip.monitorName) {
                strip.receivedSpecialEvent = true
                strip.specialOpen = name === "special:magic"
            }
        }
    }

    Rectangle {
        id: ring

        property bool positioned: false
        width: 24
        height: width
        radius: width / 2
        color: "transparent"
        border.color: strip.accentColor
        border.width: 1
        visible: strip.activeSlot !== null

        Behavior on x {
            enabled: ring.positioned
            NumberAnimation { duration: 180; easing.type: Easing.InOutQuad }
        }

        Binding {
            target: ring
            property: "x"
            value: strip.activeSlot?.x ?? 0
            when: strip.activeSlot !== null
            restoreMode: Binding.RestoreNone
        }
    }

    Row {
        id: workspaceRow
        spacing: 4

        Repeater {
            model: slots

            delegate: Rectangle {
                id: indicator

                required property int workspaceId
                required property bool present
                property bool ready: false
                Component.onCompleted: ready = true
                width: 24
                height: width
                radius: width / 2
                color: "transparent"
                opacity: ready && present ? 1 : 0

                Behavior on opacity {
                    NumberAnimation { duration: strip.fadeDuration; easing.type: Easing.InOutQuad }
                }

                Timer {
                    interval: strip.fadeDuration + 20
                    running: !indicator.present
                    onTriggered: strip.removeSlot(indicator.workspaceId)
                }

                Text {
                    anchors.centerIn: parent
                    text: indicator.workspaceId === 0 ? "S" : String(indicator.workspaceId)
                    color: strip.accentColor
                    font.family: "Azeret Mono"
                    font.pixelSize: 13
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: indicator.present
                    cursorShape: Qt.PointingHandCursor
                    onClicked: strip.selectWorkspace(indicator.workspaceId)
                }
            }
        }
    }
}
