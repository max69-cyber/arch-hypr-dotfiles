import QtQuick
import QtQuick.Controls as Controls
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland

PanelWindow {
    id: launcher

    required property int bottomInset
    required property int cornerRadius
    required property color surfaceColor
    required property color fieldColor
    required property color textColor
    required property color accentColor
    required property var preferences

    readonly property int columns: 6
    readonly property real bodyWidth: Math.min(816, Math.max(1, (screen?.width ?? 816) - 24 - 2 * cornerRadius))
    readonly property var applications: [...DesktopEntries.applications.values]
        .sort((left, right) => left.name.localeCompare(right.name))
    readonly property var matches: {
        const query = search.text.trim().toLowerCase()
        return query ? applications.filter(app => app.name.toLowerCase().includes(query)
            || app.id.toLowerCase().includes(query)
            || app.genericName.toLowerCase().includes(query)) : applications
    }

    readonly property var favoriteIds: readIds(preferences.favorites)
    readonly property var hiddenIds: readIds(preferences.hidden)
    readonly property var favorites: matches.filter(app => favoriteIds.includes(app.id))
    readonly property var regular: matches.filter(app => !favoriteIds.includes(app.id) && !hiddenIds.includes(app.id))
    readonly property var hidden: matches.filter(app => hiddenIds.includes(app.id))
    readonly property var visibleRows: [
        ...(favoriteSection.collapsed ? [] : splitRows(favorites)),
        ...(regularSection.collapsed ? [] : splitRows(regular)),
        ...(hiddenSection.collapsed ? [] : splitRows(hidden))
    ]
    readonly property var visibleApps: visibleRows.reduce((apps, row) => apps.concat(row), [])
    property string selectedId: ""
    property bool keyboardNavigation: false
    property var animatedSection: null
    property bool scrollToSelection: false
    property var menuApp: null

    function splitRows(apps) {
        const result = []
        for (let start = 0; start < apps.length; start += columns)
            result.push(apps.slice(start, start + columns))
        return result
    }

    function sectionFor(id) {
        if (!id)
            return null
        if (favoriteIds.includes(id))
            return favoriteSection
        if (hiddenIds.includes(id))
            return hiddenSection
        return regularSection
    }

    function selectWithKeyboard(app, slide) {
        if (!app)
            return
        const targetSection = sectionFor(app.id)
        animatedSection = slide && sectionFor(selectedId) === targetSection ? targetSection : null
        scrollToSelection = true
        selectedId = app.id
        scrollToSelection = false
    }

    function readIds(value) {
        try {
            const result = JSON.parse(value)
            return Array.isArray(result) ? result : []
        } catch (_) {
            return []
        }
    }

    function classify(app, destination) {
        if (!app)
            return
        const nextFavorites = favoriteIds.filter(id => id !== app.id)
        const nextHidden = hiddenIds.filter(id => id !== app.id)
        if (destination === "favorite")
            nextFavorites.push(app.id)
        else if (destination === "hidden")
            nextHidden.push(app.id)
        preferences.favorites = JSON.stringify(nextFavorites)
        preferences.hidden = JSON.stringify(nextHidden)
        preferences.setValue("favorites", preferences.favorites)
        preferences.setValue("hidden", preferences.hidden)
        preferences.sync()
        if (!visibleApps.some(item => item.id === selectedId))
            selectedId = ""
    }

    property bool expanded: false
    property real revealProgress: expanded ? 1 : 0

    function toggle() {
        if (expanded) {
            dismiss()
            return
        }

        search.clear()
        selectedId = ""
        keyboardNavigation = false
        animatedSection = null
        appList.contentY = 0
        expanded = true
        search.forceActiveFocus()
    }

    function dismiss() {
        appMenu.close()
        expanded = false
    }

    function launch(app) {
        if (!app)
            return
        dismiss()
        app.execute()
    }

    function moveSelection(horizontal, vertical) {
        if (visibleRows.length === 0)
            return
        keyboardNavigation = true
        const row = visibleRows.findIndex(items => items.some(app => app.id === selectedId))
        if (row < 0) {
            selectWithKeyboard(visibleRows[0][0])
            return
        }

        const column = visibleRows[row].findIndex(app => app.id === selectedId)
        const destination = visibleRows[Math.max(0, Math.min(visibleRows.length - 1, row + vertical))]
        const nextColumn = Math.max(0, Math.min(destination.length - 1, column + horizontal))
        selectWithKeyboard(destination[nextColumn], true)
    }

    Behavior on revealProgress {
        NumberAnimation { duration: 270; easing.type: Easing.InOutCubic }
    }

    anchors.bottom: true
    margins.bottom: bottomInset
    implicitWidth: bodyWidth + 2 * cornerRadius
    implicitHeight: Math.min(540, Math.max(1, (screen?.height ?? 540) - 64))
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region { item: reveal.visible ? reveal : null }

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:launcher"
    WlrLayershell.keyboardFocus: expanded ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    HyprlandFocusGrab {
        windows: [launcher]
        active: launcher.expanded && launcher.revealProgress >= 0.98
        onCleared: launcher.dismiss()
    }

    PanelJoins {
        panelBody: reveal
        fillColor: launcher.surfaceColor
        cornerRadius: launcher.cornerRadius
        bottomCentered: true
    }

    component AppSection: Column {
        id: section

        required property string title
        required property var entries
        property bool collapsed: false
        readonly property var selectedTile: tiles.children.find(
            child => child.modelData?.id === launcher.selectedId) ?? null
        property real sectionProgress: collapsed ? 0 : 1

        Behavior on sectionProgress {
            NumberAnimation { duration: 270; easing.type: Easing.InOutCubic }
        }

        Item {
            width: parent.width
            height: 32

            Text {
                anchors.left: parent.left
                anchors.leftMargin: 6
                anchors.verticalCenter: parent.verticalCenter
                text: section.title
                color: launcher.accentColor
                font.family: "Azeret Mono"
                font.pixelSize: 14
            }

            Item {
                id: chevron

                anchors.right: parent.right
                anchors.rightMargin: 5
                anchors.verticalCenter: parent.verticalCenter
                width: 10
                height: 8
                rotation: section.collapsed ? -90 : 0

                Behavior on rotation {
                    NumberAnimation { duration: 180; easing.type: Easing.InOutCubic }
                }

                Shape {
                    anchors.fill: parent
                    antialiasing: true
                    preferredRendererType: Shape.CurveRenderer

                    ShapePath {
                        fillColor: "transparent"
                        strokeColor: launcher.accentColor
                        strokeWidth: 2
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        startX: 2
                        startY: 2
                        PathLine { x: 5; y: 5 }
                        PathLine { x: 8; y: 2 }
                    }
                }
            }

            MouseArea {
                id: headerMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    launcher.animatedSection = null
                    section.collapsed = !section.collapsed
                    if (!launcher.visibleApps.some(item => item.id === launcher.selectedId))
                        launcher.selectedId = ""
                }
                Accessible.role: Accessible.Button
                Accessible.name: section.title
            }
        }

        Item {
            width: parent.width
            height: tiles.implicitHeight * section.sectionProgress
            visible: height > 0
            enabled: !section.collapsed && tiles.opacity > 0.95
            clip: true

            Rectangle {
                id: outline

                x: (section.selectedTile?.x ?? 0) + 3
                y: (section.selectedTile?.y ?? 0) + 3
                width: Math.max(0, (section.selectedTile?.width ?? 0) - 6)
                height: Math.max(0, (section.selectedTile?.height ?? 0) - 6)
                visible: section.selectedTile !== null
                opacity: tiles.opacity
                z: 1
                radius: 8
                color: "transparent"
                border.color: launcher.accentColor
                border.width: 1

                Behavior on x {
                    enabled: launcher.animatedSection === section
                    NumberAnimation { duration: 180; easing.type: Easing.InOutQuad }
                }

                Behavior on y {
                    enabled: launcher.animatedSection === section
                    NumberAnimation { duration: 180; easing.type: Easing.InOutQuad }
                }
            }

            Grid {
                id: tiles
                width: parent.width
                columns: launcher.columns
                opacity: Math.max(0, (section.sectionProgress - 0.7) / 0.3)

                Repeater {
                    model: section.entries

                    delegate: Item {
                        id: tile

                        required property var modelData
                        readonly property bool selected: modelData.id === launcher.selectedId
                        width: Math.floor(section.width / launcher.columns)
                        height: 99

                        onSelectedChanged: {
                            if (!selected || !launcher.scrollToSelection)
                                return
                            const top = mapToItem(appList.contentItem, 0, 0).y
                            if (top < appList.contentY)
                                appList.contentY = top
                            else if (top + height > appList.contentY + appList.height)
                                appList.contentY = top + height - appList.height
                        }

                        Image {
                            id: icon
                            anchors.top: parent.top
                            anchors.topMargin: 9
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: Math.max(1, Math.min(50, parent.width - 12))
                            height: 50
                            source: Quickshell.iconPath(tile.modelData.icon, "application-x-executable")
                            sourceSize.width: width
                            sourceSize.height: height
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true
                        }

                        Text {
                            anchors.top: icon.bottom
                            anchors.topMargin: 6
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.leftMargin: 6
                            anchors.rightMargin: 6
                            text: tile.modelData.name
                            horizontalAlignment: Text.AlignHCenter
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            maximumLineCount: 2
                            elide: Text.ElideRight
                            color: launcher.textColor
                            font.family: "Azeret Mono"
                            font.pixelSize: 11
                        }

                        MouseArea {
                            id: hitArea
                            anchors.fill: parent
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: (mouse) => {
                                if (mouse.button === Qt.LeftButton) {
                                    launcher.launch(tile.modelData)
                                } else {
                                    launcher.menuApp = tile.modelData
                                    const at = mapToItem(content, mouse.x, mouse.y)
                                    appMenu.popup(at.x, at.y)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    component LauncherMenuItem: Controls.MenuItem {
        id: menuItem

        implicitWidth: 214
        implicitHeight: 34
        leftPadding: 12
        rightPadding: 12
        font.family: "Azeret Mono"
        font.pixelSize: 12

        contentItem: Text {
            text: menuItem.text
            color: launcher.textColor
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            font: menuItem.font
        }

        background: Rectangle {
            x: 1
            y: 1
            width: menuItem.width - 2
            height: menuItem.height - 2
            radius: 7
            color: menuItem.highlighted || menuItem.down
                ? Qt.alpha(launcher.accentColor, menuItem.down ? 0.22 : 0.16)
                : "transparent"

            Behavior on color {
                ColorAnimation { duration: 110; easing.type: Easing.InOutQuad }
            }
        }
    }

    Rectangle {
        id: reveal

        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: launcher.bodyWidth
        height: parent.height * launcher.revealProgress
        visible: height > 0
        opacity: Math.min(1, height / launcher.cornerRadius)
        clip: true
        color: launcher.surfaceColor
        topLeftRadius: Math.min(launcher.cornerRadius, height)
        topRightRadius: topLeftRadius

        Item {
            id: content

            anchors.bottom: parent.bottom
            width: parent.width
            height: launcher.implicitHeight
            opacity: Math.max(0, (launcher.revealProgress - 0.6) / 0.4)
            enabled: launcher.expanded

            Rectangle {
                id: searchField

                anchors.top: parent.top
                anchors.topMargin: 18
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(350, parent.width - 32)
                height: 34
                radius: 9
                color: launcher.fieldColor
                border.width: 1
                border.color: Qt.alpha(launcher.accentColor, 0.35)

                Text {
                    anchors.fill: search
                    text: "Search applications"
                    color: launcher.textColor
                    opacity: 0.56
                    visible: search.text.length === 0
                    verticalAlignment: Text.AlignVCenter
                    font.family: "Azeret Mono"
                    font.pixelSize: 14
                }

                TextInput {
                    id: search

                    anchors.fill: parent
                    anchors.leftMargin: 14
                    anchors.rightMargin: 14
                    color: launcher.textColor
                    selectionColor: launcher.accentColor
                    selectedTextColor: launcher.surfaceColor
                    verticalAlignment: TextInput.AlignVCenter
                    selectByMouse: true
                    clip: true
                    font.family: "Azeret Mono"
                    font.pixelSize: 14
                    Accessible.name: "Search applications"

                    onTextChanged: {
                        launcher.selectedId = ""
                        launcher.keyboardNavigation = false
                        launcher.animatedSection = null
                        appList.contentY = 0
                    }
                    onAccepted: {
                        if (!launcher.keyboardNavigation)
                            return
                        const app = launcher.visibleApps.find(candidate => candidate.id === launcher.selectedId)
                        if (app)
                            launcher.launch(app)
                    }
                    Keys.onEscapePressed: launcher.dismiss()
                    Keys.onUpPressed: launcher.moveSelection(0, -1)
                    Keys.onDownPressed: launcher.moveSelection(0, 1)
                    Keys.onLeftPressed: (event) => {
                        if (event.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))
                            event.accepted = false
                        else
                            launcher.moveSelection(-1, 0)
                    }
                    Keys.onRightPressed: (event) => {
                        if (event.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))
                            event.accepted = false
                        else
                            launcher.moveSelection(1, 0)
                    }
                }
            }

            Flickable {
                id: appList

                anchors.top: searchField.bottom
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 16
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                flickableDirection: Flickable.VerticalFlick
                contentWidth: width
                contentHeight: sections.height

                Column {
                    id: sections

                    width: appList.width
                    spacing: 6

                    AppSection {
                        id: favoriteSection
                        visible: entries.length > 0
                        width: parent.width
                        title: "Favorites"
                        entries: launcher.favorites
                    }

                    AppSection {
                        id: regularSection
                        visible: entries.length > 0
                        width: parent.width
                        title: "Applications"
                        entries: launcher.regular
                    }

                    AppSection {
                        id: hiddenSection
                        visible: entries.length > 0
                        width: parent.width
                        title: "Hidden"
                        entries: launcher.hidden
                        collapsed: true
                    }
                }
            }

            Text {
                anchors.centerIn: appList
                visible: launcher.matches.length === 0
                text: "No matching applications"
                color: launcher.textColor
                opacity: 0.7
                font.family: "Azeret Mono"
                font.pixelSize: 13
            }

            Controls.Menu {
                id: appMenu

                x: 0
                y: 0
                popupType: Controls.Popup.Item
                topPadding: 6
                bottomPadding: 6
                leftPadding: 6
                rightPadding: 6
                onOpened: {
                    x = Math.max(6, Math.min(x, content.width - width - 6))
                    y = Math.max(6, Math.min(y, content.height - height - 6))
                }
                onClosed: if (launcher.expanded) search.forceActiveFocus()

                background: Rectangle {
                    implicitWidth: 226
                    implicitHeight: 46
                    radius: 11
                    color: launcher.fieldColor
                    border.width: 1
                    border.color: Qt.alpha(launcher.accentColor, 0.3)
                }

                LauncherMenuItem {
                    readonly property bool favorite: launcher.favoriteIds.includes(launcher.menuApp?.id)
                    text: favorite ? "Remove from favorites" : "Add to favorites"
                    onTriggered: launcher.classify(launcher.menuApp, favorite ? "regular" : "favorite")
                }

                LauncherMenuItem {
                    readonly property bool hidden: launcher.hiddenIds.includes(launcher.menuApp?.id)
                    text: hidden ? "Show in applications" : "Hide application"
                    onTriggered: launcher.classify(launcher.menuApp, hidden ? "regular" : "hidden")
                }
            }
        }
    }
}
