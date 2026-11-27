import QtQuick

Item {
    id: card

    required property var entry
    required property color textColor
    required property color accentColor

    required property color cardColor

    signal swiped(bool bulk)
    property bool swipeEnabled: true
    property bool bulkSwipe: false

    function swipeForClear() {
        settle.stop()
        bulkSwipe = true
        dismissing = true
        settle.to = width
        settle.start()
    }

    property bool dismissing: false
    property real arrivalProgress: 0

    NumberAnimation on arrivalProgress {
        from: 0
        to: 1
        duration: 270
        easing.type: Easing.InOutQuad
        running: true
    }

    implicitHeight: Math.max(applicationIcon.height, copy.implicitHeight) + 20
    height: implicitHeight

    DragHandler {
        enabled: card.swipeEnabled && !card.dismissing
        target: surface
        yAxis.enabled: false

        onActiveChanged: {
            if (active) {
                settle.stop()
            } else if (surface.x !== 0 && !card.dismissing) {
                card.dismissing = Math.abs(surface.x) >= card.width * 0.25
                settle.to = card.dismissing ? Math.sign(surface.x) * card.width : 0
                settle.start()
            }
        }
    }

    NumberAnimation {
        id: settle
        target: surface
        property: "x"
        duration: card.bulkSwipe ? 240 : 140
        easing.type: Easing.OutCubic
        onFinished: {
            if (card.dismissing)
                card.swiped(card.bulkSwipe)
        }
    }

    Rectangle {
        id: surface
        width: parent.width
        height: parent.height
        radius: 10
        color: card.cardColor
        opacity: card.arrivalProgress

        Item {
            id: applicationIcon

            readonly property string iconPath: card.entry?.icon ?? ""
            anchors.left: parent.left
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            width: 36
            height: 36

            Image {
                id: icon

                anchors.fill: parent
                source: applicationIcon.iconPath.startsWith("/")
                    ? "file://" + applicationIcon.iconPath : applicationIcon.iconPath
                fillMode: Image.PreserveAspectFit
                sourceSize.width: width
                sourceSize.height: height
            }

            Text {
                visible: icon.status !== Image.Ready
                anchors.centerIn: parent
                text: (card.entry?.app ?? "").charAt(0).toUpperCase() || "N"
                color: card.accentColor
                font.family: "Azeret Mono"
                font.pixelSize: 22
            }
        }

        Column {
            id: copy

            anchors.left: applicationIcon.right
            anchors.leftMargin: 14
            anchors.right: parent.right
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3

            Text {
                width: parent.width
                text: card.entry?.app ?? ""
                textFormat: Text.PlainText
                visible: text.length > 0
                elide: Text.ElideRight
                color: card.accentColor
                font.family: "Azeret Mono"
                font.pixelSize: 10
            }

            Text {
                width: parent.width
                text: (card.entry?.title ?? "").replace(/[\r\n]+/g, " ")
                textFormat: Text.PlainText
                maximumLineCount: 1
                elide: Text.ElideRight
                color: card.textColor
                font.family: "Azeret Mono"
                font.weight: Font.Medium
                font.pixelSize: 13
            }

            Text {
                width: parent.width
                text: card.entry?.body ?? ""
                textFormat: Text.PlainText
                visible: text.length > 0
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                color: card.textColor
                opacity: 0.78
                font.family: "Azeret Mono"
                font.pixelSize: 11
            }
        }
    }
}
