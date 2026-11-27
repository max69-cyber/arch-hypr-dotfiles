import QtQuick

Flickable {
    id: stack

    required property var entries
    required property color cardColor
    required property color textColor
    required property color accentColor

    signal swiped(var entry)
    signal clearAnimationFinished()
    property bool clearing: false
    property int clearIndex: -1

    function animateClear() {
        if (clearing || count === 0)
            return

        cancelFlick()
        const top = contentY
        const bottom = top + height
        const visibleRows = []
        for (let index = 0; index < count; index++) {
            const card = cards.itemAt(index)
            if (card && card.y + card.height > top && card.y < bottom)
                visibleRows.push(index)
        }

        clearing = true
        for (let index = rows.count - 1; index >= 0; index--) {
            if (!visibleRows.includes(index))
                rows.remove(index)
        }
        contentY = originY

        clearIndex = rows.count - 1
        if (clearIndex < 0) {
            clearAnimationFinished()
            return
        }
        slidePrevious()
        if (clearIndex >= 0)
            clearStagger.start()
    }

    function slidePrevious() {
        cards.itemAt(clearIndex)?.swipeForClear()
        clearIndex--
        if (clearIndex < 0)
            clearStagger.stop()
    }

    function finishSlide(index) {
        rows.remove(index)
        if (rows.count === 0)
            clearAnimationFinished()
    }

    function finishClear(success) {
        clearing = false
        if (!success)
            syncEntries()
    }

    Timer {
        id: clearStagger
        interval: 75
        repeat: true
        onTriggered: stack.slidePrevious()
    }

    property int layoutRevision: 0
    readonly property int count: cards.count
    readonly property real visibleHeight: {
        // Re-evaluate when the Repeater creates or removes a delegate.
        const revision = layoutRevision
        const visibleCount = Math.min(cards.count, 5)
        if (visibleCount === 0)
            return 0

        let height = column.spacing * (visibleCount - 1)
        for (let index = 0; index < visibleCount; index++)
            height += cards.itemAt(index)?.height ?? 0
        return height
    }

    property real viewportHeight: visibleHeight

    Behavior on viewportHeight {
        enabled: stack.count > 0 || stack.clearing
        NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
    }

    function syncEntries() {
        const keys = entries.map((entry, index) => entry.notificationId || "preview-" + index)
        for (let index = rows.count - 1; index >= 0; index--) {
            if (!keys.includes(rows.get(index).notificationKey))
                rows.remove(index)
        }

        for (let index = 0; index < entries.length; index++) {
            const entry = entries[index]
            const key = keys[index]
            let existing = index
            while (existing < rows.count && rows.get(existing).notificationKey !== key)
                existing++

            if (existing === rows.count) {
                rows.insert(index, { notificationKey: key, entryData: entry })
            } else {
                if (existing !== index)
                    rows.move(existing, index, 1)
                const previous = rows.get(index).entryData
                if (previous.app !== entry.app || previous.title !== entry.title
                        || previous.body !== entry.body || previous.icon !== entry.icon)
                    rows.setProperty(index, "entryData", entry)
            }
        }
    }

    Component.onCompleted: syncEntries()
    onEntriesChanged: syncEntries()

    ListModel { id: rows }

    contentWidth: width
    contentHeight: column.height
    interactive: !clearing && contentHeight > height
    flickableDirection: Flickable.VerticalFlick
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    Column {
        id: column

        width: stack.width
        spacing: 10

        move: Transition {
            enabled: !stack.clearing
            NumberAnimation { properties: "y"; duration: 250; easing.type: Easing.OutCubic }
        }

        Repeater {
            id: cards

            model: rows
            onItemAdded: stack.layoutRevision++
            onItemRemoved: stack.layoutRevision++

            delegate: NotificationCard {
                required property var entryData
                required property int index
                width: column.width
                entry: entryData
                cardColor: stack.cardColor
                swipeEnabled: !stack.clearing
                onSwiped: (bulk) => {
                    if (bulk) {
                        stack.finishSlide(index)
                    } else if (!stack.clearing) {
                        stack.swiped(entryData)
                    }
                }
                textColor: stack.textColor
                accentColor: stack.accentColor
            }
        }
    }
}
