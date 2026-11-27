import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

PanelWindow {
    id: panel

    required property PanelWindow topBar
    required property int panelWidth
    required property int topInset
    required property int rightInset
    required property int cornerRadius
    required property color surfaceColor
    required property color cardColor
    required property color textColor
    required property color accentColor

    signal swiped(var entry)
    signal historyCleared()

    property var entries: []
    property var liveIds: []
    property real lastArrival: 0
    property string historySnapshot: ""
    property bool historyAvailable: true

    property bool expanded: false
    property bool closingAfterClear: false
    property real revealProgress: 0
    property real contentProgress: 0
    readonly property bool presented: expanded || revealProgress > 0
    readonly property real openHeight: Math.min(implicitHeight - cornerRadius,
        heading.y + heading.height + 20 + Math.max(48, historyList.viewportHeight))

    function toggle() {
        if (expanded) {
            dismiss()
            return
        }
        closeAnimation.stop()
        closingAfterClear = false
        expanded = true
        liveIds = []
        historySnapshot = ""
        historyList.contentY = historyList.originY
        historyRequest.running = true
        openAnimation.start()
    }

    function dismiss() {
        if (!expanded)
            return
        expanded = false
        openAnimation.stop()
        closeAnimation.start()
    }

    SequentialAnimation {
        id: openAnimation

        NumberAnimation {
            target: panel
            property: "revealProgress"
            to: 1
            duration: 250
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: panel
            property: "contentProgress"
            to: 1
            duration: 170
            easing.type: Easing.OutQuad
        }
    }

    ParallelAnimation {
        id: closeAnimation

        NumberAnimation {
            target: panel
            property: "contentProgress"
            to: 0
            duration: 110
            easing.type: Easing.InQuad
        }
        NumberAnimation {
            target: panel
            property: "revealProgress"
            to: 0
            duration: 200
            easing.type: Easing.InQuad
        }
    }

    function receiveNotification(entry) {
        const id = entry.notificationId
        if (!expanded || historyList.clearing || !id)
            return

        if (!liveIds.includes(id))
            liveIds = [...liveIds, id]
        lastArrival = Date.now()

        const updated = entries.filter(item => item.notificationId !== id)
        updated.splice(liveIds.indexOf(id), 0, entry)
        entries = updated
    }

    function mergeHistory(history) {
        const byId = new Map(history.map(entry => [entry.notificationId, entry]))
        const awaitingHistory = Date.now() - lastArrival < 500
        const live = liveIds.map(id => byId.get(id)
            ?? (awaitingHistory ? entries.find(entry => entry.notificationId === id) : null))
            .filter(entry => entry != null)

        liveIds = live.map(entry => entry.notificationId)
        entries = [...live, ...history.filter(entry => !liveIds.includes(entry.notificationId))]
    }

    function removeNotification(id) {
        liveIds = liveIds.filter(value => value !== id)
        entries = entries.filter(entry => entry.notificationId !== id)
    }

    anchors { top: true; right: true }
    margins { top: panel.topInset; right: panel.rightInset }
    implicitWidth: panelWidth + cornerRadius
    implicitHeight: Math.min(600, Math.max(1, (screen?.height ?? 600) - topInset - rightInset))
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    focusable: false
    mask: Region { item: panel.presented ? reveal : null }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:notifications"

    HyprlandFocusGrab {
        windows: [panel, panel.topBar]
        active: panel.expanded
        onCleared: panel.dismiss()
    }

    Process {
        id: historyRequest
        command: ["dunstctl", "history"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (historyList.clearing)
                    return
                try {
                    if (panel.historyAvailable && panel.liveIds.length === 0 && text === panel.historySnapshot)
                        return
                    panel.mergeHistory(JSON.parse(text).data[0].map(entry => ({
                        notificationId: String(entry.id?.data ?? ""),
                        app: entry.appname?.data ?? "",
                        title: entry.summary?.data ?? "",
                        body: entry.body?.data ?? "",
                        icon: entry.icon_path?.data ?? ""
                    })))
                    panel.historySnapshot = text
                    panel.historyAvailable = true
                } catch (error) {
                    panel.entries = []
                    panel.historyAvailable = false
                }
            }
        }
    }

    Process {
        id: clearHistory
        command: ["dunstctl", "history-clear"]

        onExited: (exitCode) => {
            if (exitCode === 0) {
                panel.entries = []
                panel.historySnapshot = ""
                panel.liveIds = []
                panel.closingAfterClear = true
                panel.historyCleared()
                panel.dismiss()
            }
            historyList.finishClear(exitCode === 0)
            if (panel.expanded)
                historyRequest.running = true
        }
    }

    Timer {
        interval: 1500
        repeat: true
        running: panel.expanded && !historyList.clearing
        onTriggered: historyRequest.running = true
    }

    PanelJoins {
        panelBody: reveal
        fillColor: panel.surfaceColor
        cornerRadius: panel.cornerRadius
    }

    Rectangle {
        id: reveal

        anchors.top: parent.top
        anchors.right: parent.right
        width: parent.width - panel.cornerRadius
        height: panel.openHeight * panel.revealProgress
        visible: panel.presented
        opacity: Math.min(1, height / panel.cornerRadius)
        clip: true
        color: panel.surfaceColor
        bottomLeftRadius: Math.min(panel.cornerRadius, height)

        Item {
            y: -5 * (1 - panel.contentProgress)
            width: parent.width
            height: panel.openHeight
            opacity: panel.contentProgress
            visible: !panel.closingAfterClear && !(historyList.clearing && historyList.count === 0)
            enabled: panel.expanded && opacity > 0.95

            Text {
                id: heading

                anchors.top: parent.top
                anchors.left: parent.left
                anchors.topMargin: 12
                anchors.leftMargin: 16
                text: "Notifications"
                color: panel.accentColor
                font.family: "Azeret Mono"
                font.pixelSize: 14
            }

            MouseArea {
                id: clearButton

                anchors.right: parent.right
                anchors.verticalCenter: heading.verticalCenter
                width: 28
                height: 28
                enabled: historyList.count > 0 && !historyList.clearing && !clearHistory.running
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: historyList.animateClear()

                Accessible.role: Accessible.Button
                Accessible.name: "Clear all"
                Accessible.onPressAction: {
                    if (enabled)
                        historyList.animateClear()
                }

                Rectangle {
                    anchors.fill: parent
                    radius: 6
                    color: clearButton.containsMouse ? panel.cardColor : "transparent"
                }

                Canvas {
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    opacity: clearButton.enabled ? 1 : 0.35
                    property color ink: panel.accentColor
                    onInkChanged: requestPaint()

                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        ctx.strokeStyle = ink
                        ctx.lineWidth = 1.35
                        ctx.lineCap = "round"
                        ctx.lineJoin = "round"
                        ctx.beginPath()
                        ctx.moveTo(2, 5)
                        ctx.lineTo(16, 5)
                        ctx.moveTo(6.5, 5)
                        ctx.lineTo(6.5, 2.5)
                        ctx.lineTo(11.5, 2.5)
                        ctx.lineTo(11.5, 5)
                        ctx.moveTo(4, 5)
                        ctx.lineTo(5, 15)
                        ctx.lineTo(13, 15)
                        ctx.lineTo(14, 5)
                        ctx.moveTo(7.5, 8)
                        ctx.lineTo(7.5, 12)
                        ctx.moveTo(10.5, 8)
                        ctx.lineTo(10.5, 12)
                        ctx.stroke()
                    }
                }
            }

            NotificationStack {
                id: historyList
                onClearAnimationFinished: clearHistory.running = true

                anchors.top: heading.bottom
                anchors.topMargin: 10
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 10
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.right: parent.right

                entries: panel.entries
                onSwiped: (entry) => panel.swiped(entry)
                cardColor: panel.cardColor
                textColor: panel.textColor
                accentColor: panel.accentColor
            }

            Text {
                anchors.centerIn: historyList
                visible: panel.expanded && !historyList.clearing && historyList.count === 0
                text: panel.historyAvailable ? "No notifications" : "History unavailable"
                color: panel.textColor
                opacity: 0.7
                font.family: "Azeret Mono"
                font.pixelSize: 12
            }
        }
    }
}
