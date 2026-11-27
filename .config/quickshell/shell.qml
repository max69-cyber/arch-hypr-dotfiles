import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: shell

    readonly property int edgeSize: 10
    readonly property int topSize: 32
    readonly property int cornerRadius: 14
    readonly property color frameColor: palette.surface
    readonly property color clockColor: palette.primary
    FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/colors.json"
        watchChanges: true
        onFileChanged: reload()

        adapter: JsonAdapter {
            id: palette
            property string surface: "#121508"
            property string primary: "#ffb95b"
            property string on_primary: "#462a00"
            property string on_surface: "#e3e4cf"
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    component FrameEdge: PanelWindow {
        id: edge

        required property string side
        property bool dismissMenuOnClick: false
        signal clockTapped()
        signal backgroundTapped()
        readonly property bool horizontal: side === "top" || side === "bottom"
        readonly property int thickness: side === "top" ? shell.topSize : shell.edgeSize

        anchors {
            top: edge.side !== "bottom"
            bottom: edge.side !== "top"
            left: edge.side !== "right"
            right: edge.side !== "left"
        }

        implicitWidth: horizontal ? 1 : thickness
        implicitHeight: horizontal ? thickness : 1
        exclusiveZone: thickness
        focusable: false
        color: shell.frameColor

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:frame:" + side

        MouseArea {
            anchors.fill: parent
            enabled: edge.dismissMenuOnClick
            acceptedButtons: Qt.AllButtons
            onPressed: edge.backgroundTapped()
        }

        Loader {
            active: edge.side === "top"
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.top: parent.top
            anchors.bottom: parent.bottom

            sourceComponent: Text {
                text: clock.date.toLocaleString(Qt.locale("en_US"), "d MMM h:mm:ss AP")
                color: shell.clockColor
                font.family: "Azeret Mono"
                font.variableAxes: ({ "wght": 400 })
                font.pixelSize: 14
                verticalAlignment: Text.AlignVCenter
                leftPadding: 8
                rightPadding: 8

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.AllButtons
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.LeftButton)
                            edge.clockTapped()
                        else
                            edge.backgroundTapped()
                    }
                }
            }
        }

    }

    component FrameCorner: PanelWindow {
        id: corner

        required property bool right
        required property bool bottom

        anchors {
            top: !corner.bottom
            bottom: corner.bottom
            left: !corner.right
            right: corner.right
        }

        margins {
            top: shell.topSize
            bottom: shell.edgeSize
            left: shell.edgeSize
            right: shell.edgeSize
        }

        implicitWidth: shell.cornerRadius
        implicitHeight: shell.cornerRadius
        exclusionMode: ExclusionMode.Ignore
        focusable: false
        color: "transparent"
        mask: Region {}

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:frame:corner"

        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer

            transform: Scale {
                origin.x: shell.cornerRadius / 2
                origin.y: shell.cornerRadius / 2
                xScale: corner.right ? -1 : 1
                yScale: corner.bottom ? -1 : 1
            }

            ShapePath {
                strokeWidth: -1
                fillColor: shell.frameColor
                startX: 0
                startY: 0
                PathLine { x: shell.cornerRadius; y: 0 }
                PathArc {
                    x: 0
                    y: shell.cornerRadius
                    radiusX: shell.cornerRadius
                    radiusY: shell.cornerRadius
                    direction: PathArc.Counterclockwise
                }
                PathLine { x: 0; y: 0 }
            }
        }
    }

    Variants {
        model: Quickshell.screens

        delegate: Scope {
            id: output
            required property var modelData

            FrameEdge {
                id: topBar

                screen: output.modelData
                side: "top"
                dismissMenuOnClick: calendar.expanded
                onClockTapped: calendar.toggle()
                onBackgroundTapped: calendar.dismiss()
            }

            CalendarPanel {
                id: calendar
                topBar: topBar

                screen: output.modelData
                topInset: shell.topSize
                rightInset: shell.edgeSize
                cornerRadius: shell.cornerRadius
                surfaceColor: shell.frameColor
                textColor: palette.on_surface
                accentColor: shell.clockColor
                onAccentColor: palette.on_primary
                now: clock.date
            }
            FrameEdge { screen: output.modelData; side: "bottom" }
            FrameEdge { screen: output.modelData; side: "left" }
            FrameEdge { screen: output.modelData; side: "right" }

            FrameCorner { screen: output.modelData; right: false; bottom: false }
            FrameCorner { screen: output.modelData; right: true; bottom: false }
            FrameCorner { screen: output.modelData; right: false; bottom: true }
            FrameCorner { screen: output.modelData; right: true; bottom: true }
        }
    }
}
