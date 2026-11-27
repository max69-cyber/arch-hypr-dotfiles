import QtQuick
import QtQuick.Shapes

Item {
    id: joins

    required property Item panelBody
    required property color fillColor
    required property real cornerRadius

    anchors.fill: parent
    visible: panelBody.visible
    opacity: panelBody.opacity
    readonly property real size: Math.min(cornerRadius, panelBody.height)

    component Join: Shape {
        width: joins.size
        height: width
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            strokeWidth: -1
            fillColor: joins.fillColor
            startX: joins.size
            startY: 0
            PathLine { x: 0; y: 0 }
            PathArc {
                x: joins.size
                y: joins.size
                radiusX: joins.size
                radiusY: joins.size
                direction: PathArc.Clockwise
            }
            PathLine { x: joins.size; y: 0 }
        }
    }

    Join {
        x: joins.panelBody.x - width
        y: joins.panelBody.y
    }

    Join {
        x: joins.panelBody.x + joins.panelBody.width - width
        y: joins.panelBody.y + joins.panelBody.height
    }
}
