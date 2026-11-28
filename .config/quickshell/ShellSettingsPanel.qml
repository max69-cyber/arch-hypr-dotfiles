import QtQuick
import QtQuick.Controls as Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: settings

    required property int bottomInset
    required property int cornerRadius
    required property color surfaceColor
    required property color textColor
    required property color accentColor
    required property int backgroundOpacity
    signal backgroundOpacityEdited(int value)
    required property bool backgroundBlur
    signal backgroundBlurEdited(bool enabled)

    property bool expanded: false
    property real revealProgress: expanded ? 1 : 0

    function toggle() { expanded = !expanded }
    function dismiss() { expanded = false }

    Behavior on revealProgress {
        NumberAnimation { duration: 270; easing.type: Easing.InOutCubic }
    }

    anchors.bottom: true
    margins.bottom: bottomInset
    readonly property real bodyWidth: Math.min(760,
        Math.max(1, (screen?.width ?? 760) - 24 - 2 * cornerRadius))
    implicitWidth: bodyWidth + 2 * cornerRadius
    implicitHeight: Math.min(500, Math.max(1, (screen?.height ?? 500) - 64))
    exclusionMode: ExclusionMode.Ignore
    focusable: false
    color: "transparent"
    mask: Region { item: reveal.visible ? reveal : null }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:settings"

    HyprlandFocusGrab {
        windows: [settings]
        active: settings.expanded
        onCleared: settings.dismiss()
    }

    PanelJoins {
        panelBody: reveal
        fillColor: settings.surfaceColor
        cornerRadius: settings.cornerRadius
        bottomCentered: true
    }

    Rectangle {
        id: reveal

        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: settings.bodyWidth
        height: parent.height * settings.revealProgress
        visible: height > 0
        opacity: Math.min(1, height / settings.cornerRadius)
        clip: true
        color: settings.surfaceColor
        topLeftRadius: Math.min(settings.cornerRadius, height)
        topRightRadius: topLeftRadius

        Item {
            anchors.fill: parent
            opacity: Math.max(0, (settings.revealProgress - 0.65) / 0.35)
            enabled: settings.expanded && opacity > 0.95

            Text {
                id: heading

                anchors.top: parent.top
                anchors.left: parent.left
                anchors.margins: 20
                text: "Shell settings"
                color: settings.textColor
                font.family: "Azeret Mono"
                font.pixelSize: 16
            }

            Column {
                anchors.top: heading.bottom
                anchors.topMargin: 28
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: 24
                anchors.rightMargin: 24
                spacing: 6

                Item {
                    width: parent.width
                    height: label.implicitHeight

                    Text {
                        id: label
                        text: "Background opacity"
                        color: settings.textColor
                        font.family: "Azeret Mono"
                        font.pixelSize: 14
                    }

                    Text {
                        anchors.right: parent.right
                        text: settings.backgroundOpacity + "%"
                        color: settings.accentColor
                        font.family: "Azeret Mono"
                        font.pixelSize: 14
                    }
                }

                Controls.Slider {
                    id: slider
                    height: 28
                    stepSize: 1

                    width: parent.width
                    from: 0
                    to: 100
                    value: settings.backgroundOpacity
                    onMoved: settings.backgroundOpacityEdited(Math.round(value))
                    Accessible.name: label.text

                    background: Rectangle {
                        x: slider.leftPadding
                        y: (slider.height - height) / 2
                        width: slider.availableWidth
                        height: 4
                        radius: 2
                        color: Qt.alpha(settings.accentColor, 0.25)

                        Rectangle {
                            width: slider.visualPosition * parent.width
                            height: parent.height
                            radius: parent.radius
                            color: settings.accentColor
                        }
                    }

                    handle: Rectangle {
                        x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
                        y: (slider.height - height) / 2
                        implicitWidth: 14
                        implicitHeight: 14
                        radius: 7
                        color: settings.accentColor
                    }
                }

                Item {
                    width: parent.width
                    height: Math.max(blurCopy.implicitHeight, blurSwitch.height) + 20

                    Column {
                        id: blurCopy

                        anchors.left: parent.left
                        anchors.right: blurSwitch.left
                        anchors.rightMargin: 16
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 4

                        Text {
                            id: blurLabel
                            text: "Background blur"
                            color: settings.textColor
                            font.family: "Azeret Mono"
                            font.pixelSize: 14
                        }

                        Text {
                            width: parent.width
                            text: "Blur strength is shared with windows and configured in hyprland.lua."
                            color: settings.textColor
                            opacity: 0.7
                            wrapMode: Text.WordWrap
                            font.family: "Azeret Mono"
                            font.pixelSize: 11
                        }
                    }

                    MouseArea {
                        id: blurSwitch

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        width: 40
                        height: 28
                        cursorShape: Qt.PointingHandCursor
                        onClicked: settings.backgroundBlurEdited(!settings.backgroundBlur)
                        Accessible.role: Accessible.CheckBox
                        Accessible.name: blurLabel.text
                        Accessible.checkable: true
                        Accessible.checked: settings.backgroundBlur
                        Accessible.onPressAction: settings.backgroundBlurEdited(!settings.backgroundBlur)

                        Rectangle {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            width: 36
                            height: 18
                            radius: 9
                            color: Qt.alpha(settings.accentColor, settings.backgroundBlur ? 0.45 : 0.15)

                            Rectangle {
                                x: settings.backgroundBlur ? parent.width - width - 3 : 3
                                y: 3
                                width: 12
                                height: 12
                                radius: 6
                                color: settings.backgroundBlur ? settings.accentColor : settings.textColor

                                Behavior on x {
                                    NumberAnimation { duration: 110; easing.type: Easing.InOutQuad }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle {
                anchors.top: parent.top
                anchors.right: parent.right
                anchors.margins: 14
                width: 30
                height: 30
                radius: 7
                color: closeButton.containsMouse ? Qt.alpha(settings.accentColor, 0.14) : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: "×"
                    color: settings.accentColor
                    font.pixelSize: 22
                }

                MouseArea {
                    id: closeButton
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: settings.dismiss()
                    Accessible.role: Accessible.Button
                    Accessible.name: "Close shell settings"
                    Accessible.onPressAction: settings.dismiss()
                }
            }
        }
    }
}
