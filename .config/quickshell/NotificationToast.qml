import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: toast

    required property int panelWidth
    required property int topInset
    required property int rightInset
    required property int cornerRadius
    required property color surfaceColor
    required property color cardColor
    required property color textColor
    required property color accentColor
    required property bool menuOpen

    signal swiped(var entry)

    property var entries: []
    property real elapsed: 0
    property real progress: 0
    property real contentProgress: 0

    function enqueue(entry) {
        if (menuOpen)
            return

        if (exit.running) {
            exit.stop()
            entries = []
        }
        const next = Object.assign({}, entry, { expiresAt: elapsed + 8000 })
        const index = entry.notificationId
            ? entries.findIndex(item => item.notificationId === entry.notificationId) : -1
        entries = index < 0 ? [...entries, next]
            : entries.map((item, position) => position === index ? next : item)
        if (!enter.running && (progress < 1 || contentProgress < 1))
            enter.start()
    }

    function removeNotification(id) {
        const remaining = entries.filter(entry => entry.notificationId !== id)
        if (remaining.length === entries.length)
            return
        if (remaining.length === 0) {
            enter.stop()
            exit.start()
        } else {
            entries = remaining
        }
    }

    onMenuOpenChanged: {
        if (menuOpen && entries.length > 0) {
            enter.stop()
            exit.start()
        }
    }

    SequentialAnimation {
        id: enter

        NumberAnimation {
            target: toast
            property: "progress"
            to: 1
            duration: 250
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: toast
            property: "contentProgress"
            to: 1
            duration: 170
            easing.type: Easing.OutQuad
        }
    }

    Timer {
        id: expiration
        interval: 100
        repeat: true
        running: toast.entries.length > 0 && !exit.running && !hover.hovered
        onTriggered: {
            toast.elapsed += interval
            const remaining = toast.entries.filter(entry => entry.expiresAt > toast.elapsed)
            if (remaining.length === 0) {
                enter.stop()
                exit.start()
            } else if (remaining.length !== toast.entries.length) {
                toast.entries = remaining
            }
        }
    }

    ParallelAnimation {
        id: exit

        NumberAnimation {
            target: toast
            property: "contentProgress"
            to: 0
            duration: 110
            easing.type: Easing.InQuad
        }
        NumberAnimation {
            target: toast
            property: "progress"
            to: 0
            duration: 200
            easing.type: Easing.InQuad
        }
        onFinished: {
            toast.entries = []
            toast.elapsed = 0
        }
    }

    // Keep the layer mapped while the visible panel shrinks to nothing.
    anchors { top: true; right: true }
    margins { top: toast.topInset; right: toast.rightInset }
    implicitWidth: panelWidth + cornerRadius
    // Keep the layer surface stable while the content animates.
    implicitHeight: Math.min(600, Math.max(1, (screen?.height ?? 600) - topInset - rightInset))
    exclusionMode: ExclusionMode.Ignore
    focusable: false
    mask: Region { item: reveal.visible ? reveal : null }
    color: "transparent"

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:notification-toast"

    PanelJoins {
        panelBody: reveal
        fillColor: toast.surfaceColor
        cornerRadius: toast.cornerRadius
    }

    Rectangle {
        id: reveal

        anchors.top: parent.top
        anchors.right: parent.right
        width: parent.width - toast.cornerRadius
        height: (stack.height + 20) * toast.progress
        visible: height > 0
        opacity: Math.min(1, height / toast.cornerRadius)
        clip: true
        color: toast.surfaceColor
        bottomLeftRadius: Math.min(toast.cornerRadius, height)

        HoverHandler { id: hover }

        NotificationStack {
            id: stack

            anchors.top: parent.top
            anchors.topMargin: 10
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.right: parent.right
            anchors.rightMargin: 0
            height: Math.min(viewportHeight, toast.implicitHeight - 20 - toast.cornerRadius)
            entries: toast.entries
            onSwiped: (entry) => toast.swiped(entry)
            cardColor: toast.cardColor
            textColor: toast.textColor
            accentColor: toast.accentColor
            opacity: toast.contentProgress
        }
    }
}
