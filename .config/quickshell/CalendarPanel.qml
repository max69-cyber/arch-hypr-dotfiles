import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: calendar

    required property int topInset
    required property int rightInset
    required property int cornerRadius
    required property color surfaceColor
    required property color textColor
    required property color accentColor
    required property color onAccentColor
    required property date now
    required property PanelWindow topBar

    readonly property var english: Qt.locale("en_US")
    property date month: new Date(now.getFullYear(), now.getMonth(), 1)
    readonly property int firstColumn: month.getDay()
    readonly property int daysInMonth: new Date(month.getFullYear(), month.getMonth() + 1, 0).getDate()

    property bool expanded: false
    property real revealProgress: 0
    property real contentProgress: 0
    readonly property bool presented: expanded || revealProgress > 0

    function toggle() {
        if (expanded) {
            dismiss()
            return
        }
        closeAnimation.stop()
        if (!presented)
            month = new Date(now.getFullYear(), now.getMonth(), 1)
        expanded = true
        openAnimation.start()
    }

    function dismiss() {
        if (!expanded)
            return
        expanded = false
        openAnimation.stop()
        closeAnimation.start()
    }

    HyprlandFocusGrab {
        id: focusGrab
        windows: [calendar, calendar.topBar]
        active: calendar.expanded
        onCleared: calendar.dismiss()
    }

    SequentialAnimation {
        id: openAnimation
        NumberAnimation {
            target: calendar
            property: "revealProgress"
            to: 1
            duration: 250
            easing.type: Easing.OutCubic
        }
        NumberAnimation {
            target: calendar
            property: "contentProgress"
            to: 1
            duration: 170
            easing.type: Easing.OutQuad
        }
    }

    ParallelAnimation {
        id: closeAnimation
        NumberAnimation {
            target: calendar
            property: "contentProgress"
            to: 0
            duration: 110
            easing.type: Easing.InQuad
        }
        NumberAnimation {
            target: calendar
            property: "revealProgress"
            to: 0
            duration: 200
            easing.type: Easing.InQuad
        }
    }

    function moveMonth(offset) {
        month = new Date(month.getFullYear(), month.getMonth() + offset, 1)
    }

    // Keep the Wayland layer mapped so closing only changes the drawn content.
    anchors { top: true; right: true }
    margins { top: calendar.topInset; right: calendar.rightInset }
    implicitWidth: 280 + cornerRadius
    implicitHeight: body.implicitHeight + 24 + cornerRadius
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    focusable: false
    mask: Region { item: calendar.presented ? reveal : null }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:calendar"

    PanelJoins {
        panelBody: reveal
        fillColor: calendar.surfaceColor
        cornerRadius: calendar.cornerRadius
    }

    Rectangle {
        id: reveal

        anchors.top: parent.top
        anchors.right: parent.right
        width: parent.width - calendar.cornerRadius
        height: (parent.height - calendar.cornerRadius) * calendar.revealProgress
        visible: calendar.presented
        opacity: Math.min(1, height / calendar.cornerRadius)
        clip: true
        color: calendar.surfaceColor
        bottomLeftRadius: Math.min(calendar.cornerRadius, width, height)

        Column {
            id: body

            anchors.top: parent.top
            anchors.topMargin: 8 - 5 * (1 - calendar.contentProgress)
            anchors.right: parent.right
            anchors.rightMargin: 10
            opacity: calendar.contentProgress
            enabled: calendar.expanded && opacity > 0.95
            spacing: 8

            Item {
                width: dates.implicitWidth
                height: 30

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: calendar.month.toLocaleDateString(calendar.english, "MMMM yyyy")
                    color: calendar.accentColor
                    font.family: "Azeret Mono"
                    font.pixelSize: 14
                }

                Row {
                    anchors.right: parent.right

                    Repeater {
                        model: [-1, 1]

                        delegate: Rectangle {
                            id: arrow
                            required property int modelData

                            width: 30
                            height: 30
                            radius: 6
                            color: hover.hovered ? Qt.alpha(calendar.accentColor, 0.15) : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: arrow.modelData < 0 ? "‹" : "›"
                                color: calendar.accentColor
                                font.pixelSize: 20
                            }

                            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
                            TapHandler { onTapped: calendar.moveMonth(arrow.modelData) }
                        }
                    }
                }
            }

            Grid {
                id: dates

                columns: 7
                spacing: 4

                Repeater {
                    model: ["Su", "Mo", "Tu", "We", "Th", "Fr", "Sa"]

                    delegate: Text {
                        required property string modelData
                        width: 32
                        height: 24
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: modelData
                        color: calendar.textColor
                        opacity: 0.7
                        font.family: "Azeret Mono"
                        font.pixelSize: 11
                    }
                }

                Repeater {
                    model: 42

                    delegate: Rectangle {
                        id: cell
                        required property int index
                        readonly property int day: index - calendar.firstColumn + 1
                        readonly property bool inMonth: day >= 1 && day <= calendar.daysInMonth
                        readonly property bool isToday: inMonth && day === calendar.now.getDate()
                            && calendar.month.getMonth() === calendar.now.getMonth()
                            && calendar.month.getFullYear() === calendar.now.getFullYear()

                        width: 32
                        height: 28
                        radius: 7
                        color: isToday ? calendar.accentColor : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: cell.inMonth ? cell.day : ""
                            color: cell.isToday ? calendar.onAccentColor : calendar.textColor
                            font.family: "Azeret Mono"
                            font.pixelSize: 12
                        }
                    }
                }
            }
        }
    }
}
