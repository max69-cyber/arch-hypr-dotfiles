import QtQuick
import QtQuick.Shapes
import QtCore as Core
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

ShellRoot {
    id: shell

    readonly property int edgeSize: 10
    readonly property int topSize: 32
    readonly property int cornerRadius: 14
    readonly property int notificationWidth: 320
    readonly property string primaryScreenName:
        Quickshell.screens.find(screen => screen.name.startsWith("HDMI-"))?.name
        ?? Quickshell.screens.find(screen => screen.name === "eDP-1")?.name
        ?? Quickshell.screens[0]?.name ?? ""
    readonly property real backgroundAlpha: appearance.backgroundOpacity / 100
    readonly property color frameColor: Qt.alpha(palette.surface, backgroundAlpha)
    readonly property color notificationCardColor: Qt.alpha(palette.surface_container, backgroundAlpha)
    readonly property color clockColor: palette.primary
    property bool hasNotifications: false
    signal settingsRequested(string monitorName)
    signal launcherRequested(string monitorName)
    signal dockRequested(string monitorName)
    signal notificationArrived(var entry)
    signal notificationDismissed(string notificationId)

    Core.Settings {
        id: appearance
        location: Qt.resolvedUrl("settings.ini")
        category: "Appearance"
        property int backgroundOpacity: 100
        property bool backgroundBlur: false
    }

    Core.Settings {
        id: launcherPreferences
        location: Qt.resolvedUrl("settings.ini")
        category: "Launcher"
        property string favorites: "[]"
        property string hidden: "[]"
    }

    function setBackgroundBlur(enabled) {
        appearance.backgroundBlur = enabled
        reloadBlurRule.restart()
    }

    Timer {
        id: reloadBlurRule
        interval: 80
        onTriggered: {
            if (hyprlandReload.running)
                restart()
            else {
                // QML settings properties are saved on a delay.
                appearance.setValue("backgroundBlur", appearance.backgroundBlur)
                appearance.sync()
                hyprlandReload.running = true
            }
        }
    }

    Process {
        id: hyprlandReload
        command: ["hyprctl", "reload", "config-only"]
    }

    function dismissNotification(entry) {
        const id = entry.notificationId
        if (typeof id !== "string" || !/^[0-9]+$/.test(id))
            return
        Quickshell.execDetached(["dunstctl", "history-rm", id])
        notificationDismissed(id)
        historyRefreshAfterDismiss.restart()
    }

    IpcHandler {
        target: "appLauncher"

        function toggle(): bool {
            shell.launcherRequested(Hyprland.focusedMonitor?.name ?? shell.primaryScreenName)
            return true
        }
    }

    IpcHandler {
        target: "appDock"

        function toggle(): bool {
            shell.dockRequested(Hyprland.focusedMonitor?.name ?? shell.primaryScreenName)
            return true
        }
    }

    IpcHandler {
        target: "shellSettings"

        function toggle(): void {
            shell.settingsRequested(Hyprland.focusedMonitor?.name ?? shell.primaryScreenName)
        }
    }

    IpcHandler {
        target: "notifications"

        function push(payload: string): void {
            const entry = JSON.parse(payload)
            shell.hasNotifications = true
            shell.notificationArrived(entry)
        }
    }

    Process {
        command: [(Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")
            + "/hypr/scripts/quickshell-notifications.sh", "enable"]
        running: true
    }

    Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: historyCount.running = true
    }

    Timer {
        id: historyRefreshAfterDismiss
        interval: 100
        onTriggered: historyCount.running = true
    }

    Process {
        id: historyCount
        command: ["dunstctl", "count", "history"]
        stdout: StdioCollector {
            onStreamFinished: {
                const count = text.trim()
                if (/^[0-9]+$/.test(count))
                    shell.hasNotifications = Number(count) > 0
            }
        }
    }

    FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/colors.json"
        watchChanges: true
        onFileChanged: reload()

        adapter: JsonAdapter {
            id: palette
            property string surface: "#121508"
            property string surface_container: "#1e2114"
            property string primary: "#ffb95b"
            property string on_primary: "#462a00"
            property string on_surface: "#e3e4cf"
        }
    }

    KeyboardLayout { id: keyboardLayout }

    SystemClock {
        id: clock
        precision: SystemClock.Seconds
    }

    component FrameEdge: PanelWindow {
        id: edge

        required property string side
        property bool dismissMenuOnClick: false
        signal clockTapped()
        signal bellTapped()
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
        color: "transparent"

        WlrLayershell.layer: WlrLayer.Top
        WlrLayershell.namespace: "quickshell:frame:" + side

        Rectangle {
            anchors.fill: parent
            color: shell.frameColor
        }

        MouseArea {
            anchors.fill: parent
            enabled: edge.dismissMenuOnClick
            acceptedButtons: Qt.AllButtons
            onPressed: edge.backgroundTapped()
        }

        Loader {
            active: edge.side === "top"
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter

            sourceComponent: WorkspaceStrip {
                monitorName: edge.screen?.name ?? ""
                onWorkspaceSelected: edge.backgroundTapped()
                accentColor: shell.clockColor
            }
        }

        Loader {
            active: edge.side === "top"
            anchors.right: clockControl.left
            anchors.verticalCenter: parent.verticalCenter

            sourceComponent: KeyboardLayoutBadge {
                code: keyboardLayout.code
                accentColor: shell.clockColor
                onClicked: {
                    edge.backgroundTapped()
                    keyboardLayout.next()
                }
            }
        }

        Loader {
            id: clockControl

            active: edge.side === "top"
            anchors.right: bellControl.left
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

        Loader {
            id: bellControl

            active: edge.side === "top"
            anchors.right: parent.right
            anchors.rightMargin: 8
            anchors.top: parent.top
            anchors.bottom: parent.bottom
            width: 26

            sourceComponent: Item {
                Canvas {
                    id: bellIcon
                    anchors.centerIn: parent
                    width: 18
                    height: 18
                    property color ink: shell.clockColor
                    onInkChanged: requestPaint()
                    onPaint: {
                        const ctx = getContext("2d")
                        ctx.reset()
                        ctx.strokeStyle = ink
                        ctx.lineWidth = 1.35
                        ctx.lineCap = "round"
                        ctx.lineJoin = "round"
                        ctx.beginPath()
                        ctx.moveTo(3, 12.5)
                        ctx.quadraticCurveTo(5, 11, 5, 7.5)
                        ctx.bezierCurveTo(5, 2, 13, 2, 13, 7.5)
                        ctx.quadraticCurveTo(13, 11, 15, 12.5)
                        ctx.closePath()
                        ctx.moveTo(7.4, 15)
                        ctx.quadraticCurveTo(9, 17, 10.6, 15)
                        ctx.stroke()
                    }
                }

                Rectangle {
                    x: bellIcon.x + 12
                    y: bellIcon.y + 1
                    width: 7
                    height: width
                    radius: width / 2
                    color: shell.clockColor
                    border.color: shell.frameColor
                    border.width: 1
                    visible: shell.hasNotifications
                }

                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.AllButtons
                    onClicked: (mouse) => {
                        if (mouse.button === Qt.LeftButton)
                            edge.bellTapped()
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
                dismissMenuOnClick: calendar.expanded || notifications.expanded
                onClockTapped: {
                    notifications.dismiss()
                    dockPanel.dismiss()
                    calendar.toggle()
                }
                onBellTapped: {
                    calendar.dismiss()
                    dockPanel.dismiss()
                    notifications.toggle()
                }
                onBackgroundTapped: {
                    calendar.dismiss()
                    notifications.dismiss()
                    dockPanel.dismiss()
                }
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
            NotificationsPanel {
                id: notifications
                onHistoryCleared: shell.hasNotifications = false
                onSwiped: (entry) => shell.dismissNotification(entry)
                panelWidth: shell.notificationWidth
                cardColor: shell.notificationCardColor

                screen: output.modelData
                topBar: topBar
                topInset: shell.topSize
                rightInset: shell.edgeSize
                cornerRadius: shell.cornerRadius
                surfaceColor: shell.frameColor
                textColor: palette.on_surface
                accentColor: shell.clockColor
            }

            NotificationToast {
                id: toast
                onSwiped: (entry) => shell.dismissNotification(entry)
                panelWidth: shell.notificationWidth

                screen: output.modelData
                topInset: shell.topSize
                rightInset: shell.edgeSize
                cornerRadius: shell.cornerRadius
                surfaceColor: shell.frameColor
                cardColor: shell.notificationCardColor
                textColor: palette.on_surface
                accentColor: shell.clockColor
                menuOpen: calendar.presented || notifications.presented
            }

            AppLauncherPanel {
                id: launcherPanel
                preferences: launcherPreferences

                screen: output.modelData
                bottomInset: shell.edgeSize
                cornerRadius: shell.cornerRadius
                surfaceColor: shell.frameColor
                fieldColor: shell.notificationCardColor
                textColor: palette.on_surface
                accentColor: shell.clockColor
            }

            DockPanel {
                id: dockPanel

                screen: output.modelData
                bottomInset: shell.edgeSize
                cornerRadius: shell.cornerRadius
                surfaceColor: shell.frameColor
                fieldColor: shell.notificationCardColor
                textColor: palette.on_surface
                accentColor: shell.clockColor
            }

            ShellSettingsPanel {
                id: settingsPanel
                backgroundOpacity: appearance.backgroundOpacity
                backgroundBlur: appearance.backgroundBlur
                onBackgroundBlurEdited: (enabled) => shell.setBackgroundBlur(enabled)
                onBackgroundOpacityEdited: (value) => appearance.backgroundOpacity = value

                screen: output.modelData
                bottomInset: shell.edgeSize
                cornerRadius: shell.cornerRadius
                surfaceColor: shell.frameColor
                textColor: palette.on_surface
                accentColor: shell.clockColor
            }

            Connections {
                target: shell

                function onLauncherRequested(monitorName) {
                    if (output.modelData.name === monitorName) {
                        calendar.dismiss()
                        notifications.dismiss()
                        settingsPanel.dismiss()
                        dockPanel.dismiss()
                        launcherPanel.toggle()
                    } else {
                        launcherPanel.dismiss()
                    }
                }

                function onDockRequested(monitorName) {
                    if (output.modelData.name === monitorName) {
                        calendar.dismiss()
                        notifications.dismiss()
                        settingsPanel.dismiss()
                        launcherPanel.dismiss()
                        dockPanel.toggle()
                    } else {
                        dockPanel.dismiss()
                    }
                }

                function onSettingsRequested(monitorName) {
                    if (output.modelData.name === monitorName) {
                        calendar.dismiss()
                        notifications.dismiss()
                        launcherPanel.dismiss()
                        dockPanel.dismiss()
                        settingsPanel.toggle()
                    } else {
                        settingsPanel.dismiss()
                    }
                }

                function onNotificationDismissed(notificationId) {
                    notifications.removeNotification(notificationId)
                    toast.removeNotification(notificationId)
                }

                function onNotificationArrived(entry) {
                    notifications.receiveNotification(entry)
                    if (output.modelData.name === shell.primaryScreenName)
                        toast.enqueue(entry)
                }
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
