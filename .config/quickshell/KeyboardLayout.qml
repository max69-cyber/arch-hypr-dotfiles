import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io

Scope {
    id: layout

    property string code: ""

    function next() {
        if (!switchLayout.running)
            switchLayout.running = true
    }

    function updateCode(keyboards) {
        const keyboard = keyboards.find(device => device.main) ?? keyboards[0]
        if (!keyboard)
            return

        const codes = keyboard.layout.toLowerCase().split(",").map(value => value.trim())
        const xkbCode = codes[keyboard.active_layout_index] ?? ""
        const aliases = {
            us: "en", gb: "en", au: "en",
            ua: "uk", br: "pt", gr: "el",
            jp: "ja", kr: "ko", cn: "zh", cz: "cs"
        }
        code = aliases[xkbCode] ?? xkbCode
    }

    Component.onCompleted: refresh.start()

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activelayout" || event.name === "configreloaded")
                refresh.restart()
        }
    }

    Timer {
        id: refresh
        interval: 25
        onTriggered: {
            if (readDevices.running)
                restart()
            else
                readDevices.running = true
        }
    }

    Process {
        id: readDevices
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text)
                    layout.updateCode(JSON.parse(text).keyboards)
            }
        }
    }

    Process {
        id: switchLayout
        command: ["hyprctl", "switchxkblayout", "all", "next"]
        onExited: refresh.restart()
    }
}
