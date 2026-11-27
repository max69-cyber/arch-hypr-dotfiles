import QtQuick
import QtQuick.Shapes

Item {
    id: joins

    required property Item panelBody
    required property color fillColor
    required property real cornerRadius
    property bool bottomCentered: false

    anchors.fill: parent
    visible: panelBody.visible
    opacity: panelBody.opacity
    readonly property real size: Math.min(cornerRadius, panelBody.height)

    component Join: Shape {
        id: join
        property bool mirrored: false

        transform: Scale {
            origin.x: join.width / 2
            origin.y: join.height / 2
            xScale: join.mirrored ? -1 : 1
            yScale: joins.bottomCentered ? -1 : 1
        }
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
        y: joins.panelBody.y + (joins.bottomCentered ? joins.panelBody.height - height : 0)
    }

    Join {
        mirrored: joins.bottomCentered
        x: joins.panelBody.x + joins.panelBody.width - (joins.bottomCentered ? 0 : width)
        y: joins.panelBody.y + joins.panelBody.height - (joins.bottomCentered ? height : 0)
    }
}
