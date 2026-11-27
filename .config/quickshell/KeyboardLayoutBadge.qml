import QtQuick

Item {
    id: badge

    required property string code
    required property color accentColor
    signal clicked()

    property string shownCode: ""
    property string previousCode: ""
    property real blend: 1

    implicitWidth: 36
    implicitHeight: 24

    onCodeChanged: {
        if (code === shownCode)
            return

        crossfade.stop()
        previousCode = shownCode
        shownCode = code
        blend = 0
        crossfade.start()
    }

    NumberAnimation {
        id: crossfade
        target: badge
        property: "blend"
        to: 1
        duration: 110
        easing.type: Easing.InOutQuad
    }

    Rectangle {
        anchors.centerIn: parent
        width: 26
        height: 18
        radius: 4
        color: "transparent"
        border.color: badge.accentColor
        border.width: 1
        visible: badge.code !== ""
    }

    component CodeText: Text {
        anchors.centerIn: parent
        color: badge.accentColor
        font.family: "Azeret Mono"
        font.pixelSize: 13
    }

    CodeText { text: badge.previousCode; opacity: 1 - badge.blend }
    CodeText { text: badge.shownCode; opacity: badge.blend }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: badge.clicked()
    }
}
