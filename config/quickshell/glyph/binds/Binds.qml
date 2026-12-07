import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.components

// lista de keybinds de janela: Super+/. Mesmo vocabulário visual de Clip/Launcher — busca em pílula com acento vermelho,
// chips de filtro por categoria (Tab), lista rolável com teclas em Space Mono.
PanelWindow {
    id: root

    readonly property var filters: ["all", "window", "group", "workspace"]
    readonly property var binds: [
        // Focus & Move
        { cat: "window", keys: ["SUPER", "←/→/↑/↓"], desc: "Focus window in direction" },
        { cat: "window", keys: ["SUPER", "SHIFT", "←/→/↑/↓"], desc: "Move window in direction" },
        { cat: "window", keys: ["SUPER", "Z"], desc: "Drag / move window (mouse)" },
        { cat: "window", keys: ["SUPER", "SHIFT", "LMB"], desc: "Drag / move window (mouse)" },
        { cat: "window", keys: ["CTRL", "SUPER", "\\"], desc: "Center floating window" },
        { cat: "window", keys: ["SUPER", "ALT", "C"], desc: "Center active window in scrolling layout" },

        // Resize
        { cat: "window", keys: ["SUPER", "X"], desc: "Resize window (mouse)" },
        { cat: "window", keys: ["SUPER", "LMB"], desc: "Resize window (mouse)" },
        { cat: "window", keys: ["SUPER", "- / ="], desc: "Decrease / increase width" },
        { cat: "window", keys: ["SUPER", "SHIFT", "- / ="], desc: "Decrease / increase height" },
        { cat: "window", keys: ["SUPER", "ALT", "←/→"], desc: "Decrease / increase width" },
        { cat: "window", keys: ["SUPER", "ALT", "↑/↓"], desc: "Decrease / increase height" },
        { cat: "window", keys: ["CTRL", "SUPER", "ALT", "\\"], desc: "Resize window to 55% × 70% and center" },

        // States
        { cat: "window", keys: ["SUPER", "F"], desc: "Toggle fullscreen" },
        { cat: "window", keys: ["SUPER", "ALT", "F"], desc: "Toggle maximized (bordered fullscreen)" },
        { cat: "window", keys: ["SUPER", "ALT", "SPACE"], desc: "Toggle floating / tiling" },
        { cat: "window", keys: ["SUPER", "SHIFT", "P"], desc: "Pin window" },
        { cat: "window", keys: ["SUPER", "ALT", "\\"], desc: "Picture-in-Picture (float + pin)" },
        { cat: "window", keys: ["SUPER", "C"], desc: "Close window" },
        { cat: "window", keys: ["SUPER", "SHIFT", "U"], desc: "Kill window (hyprctl kill)" },
        { cat: "window", keys: ["SUPER", "/"], desc: "Toggle this keybinds list" },

        // Groups
        { cat: "group", keys: ["ALT", "TAB"], desc: "Cycle next window in group" },
        { cat: "group", keys: ["SHIFT", "ALT", "TAB"], desc: "Cycle previous window in group" },
        { cat: "group", keys: ["CTRL", "ALT", "TAB"], desc: "Next window in group" },
        { cat: "group", keys: ["CTRL", "SHIFT", "ALT", "TAB"], desc: "Previous window in group" },
        { cat: "group", keys: ["SUPER", ","], desc: "Toggle window group" },
        { cat: "group", keys: ["SUPER", "U"], desc: "Remove window from group" },
        { cat: "group", keys: ["SUPER", "SHIFT", ","], desc: "Lock active group" },

        // Workspaces
        { cat: "workspace", keys: ["SUPER", "ALT", "1..0"], desc: "Move window to workspace 1..10" },
        { cat: "workspace", keys: ["CTRL", "SUPER", "ALT", "1..0"], desc: "Move window to workspace group 1..10" },
        { cat: "workspace", keys: ["SUPER", "ALT", "PGUP/PGDN"], desc: "Move window to workspace -1 / +1" },
        { cat: "workspace", keys: ["SUPER", "ALT", "SCROLL"], desc: "Move window to workspace -1 / +1" },
        { cat: "workspace", keys: ["CTRL", "SUPER", "SHIFT", "←/→"], desc: "Move window to workspace -1 / +1" },
        { cat: "workspace", keys: ["SUPER", "ALT", "S"], desc: "Move window to special workspace" },
        { cat: "workspace", keys: ["CTRL", "SUPER", "SHIFT", "↑"], desc: "Move window to special workspace" },
        { cat: "workspace", keys: ["CTRL", "SUPER", "SHIFT", "↓"], desc: "Move window out of special workspace" }
    ]

    property int filter: 0
    property int sel: 0
    readonly property string query: input.text.trim().toLowerCase()
    readonly property var view: binds.filter(b => {
        if (filter !== 0 && b.cat !== filters[filter]) return false;
        if (!query) return true;
        return b.desc.toLowerCase().includes(query)
            || b.cat.toLowerCase().includes(query)
            || b.keys.join(" ").toLowerCase().includes(query);
    })

    onFilterChanged: sel = 0
    onQueryChanged: sel = 0

    property bool shown: false
    property real t: shown ? 1 : 0
    Behavior on t { NumberAnimation { duration: Theme.t; easing.type: Easing.BezierSpline; easing.bezierCurve: Theme.glide } }

    function open() {
        input.text = "";
        filter = 0;
        sel = 0;
        shown = true;
    }
    function close() { shown = false; }
    function toggle() { shown ? close() : open(); }
    function move(d) {
        if (!view.length) return;
        sel = Math.max(0, Math.min(sel + d, view.length - 1));
        rows.positionViewAtIndex(sel, ListView.Contain);
    }

    visible: t > 0
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.namespace: "glyph-binds"

    Rectangle {
        anchors.fill: parent
        color: Theme.scrim
        opacity: root.t
        MouseArea { anchors.fill: parent; onClicked: root.close() }
    }

    Stage {
        id: stage

        Rectangle {
            id: panel
            x: (stage.width - width) / 2
            y: 120 + 24 * (1 - root.t)
            width: 960
            height: Math.min(stage.height - 240, 820)
            opacity: root.t
            radius: Theme.corner(44)
            color: Theme.s1
            border { width: 1; color: Theme.s2 }
            MouseArea { anchors.fill: parent }

            Rectangle {
                id: search
                x: 34
                y: 30
                width: parent.width - 68
                height: 66
                radius: Theme.corner(33)
                color: Theme.s2

                Icon { id: lens; x: 24; anchors.verticalCenter: parent.verticalCenter; text: "\u{F0349}"; color: Theme.grey; font.pixelSize: 22 }
                TextInput {
                    id: input
                    focus: true
                    anchors { left: lens.right; leftMargin: 16; right: chips.left; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    font { family: Theme.ui; pixelSize: 22 }
                    color: Theme.fg
                    selectionColor: Theme.s3
                    clip: true
                    cursorDelegate: Rectangle {
                        width: 2
                        color: Theme.accent
                        Timer { running: input.activeFocus; interval: 500; repeat: true; onTriggered: parent.opacity = 1 - parent.opacity }
                    }
                    Text {
                        visible: !input.text
                        x: 6
                        text: "Search window keybinds"
                        font: input.font
                        color: Theme.mute
                    }
                    Keys.onPressed: e => {
                        const ctrl = e.modifiers & Qt.ControlModifier;
                        if (e.key === Qt.Key_Escape) root.close();
                        else if (e.key === Qt.Key_Tab) root.filter = (root.filter + 1) % root.filters.length;
                        else if (e.key === Qt.Key_Backtab) root.filter = (root.filter + root.filters.length - 1) % root.filters.length;
                        else if (e.key === Qt.Key_Down || ctrl && e.key === Qt.Key_J) root.move(1);
                        else if (e.key === Qt.Key_Up || ctrl && e.key === Qt.Key_K) root.move(-1);
                        else return;
                        e.accepted = true;
                    }
                }
                Row {
                    id: chips
                    anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    spacing: 6
                    Repeater {
                        model: root.filters
                        Rectangle {
                            required property string modelData
                            required property int index
                            width: chip.width + 32
                            height: chip.height + 20
                            radius: height / 2
                            color: root.filter === index ? Theme.fg : "transparent"
                            Lb { id: chip; anchors.centerIn: parent; text: parent.modelData; px: 11; color: root.filter === parent.index ? Theme.ink : Theme.grey }
                            TapHandler { onTapped: { root.filter = parent.index; input.forceActiveFocus(); } }
                        }
                    }
                }
            }

            Row {
                id: head
                x: 42
                y: search.y + search.height + 28
                spacing: 14
                Num { anchors.baseline: hlab.baseline; text: root.view.length; font.pixelSize: 34 }
                Lb { id: hlab; text: root.view.length === 1 ? "bind" : "binds" }
            }

            ListView {
                id: rows
                anchors { left: parent.left; leftMargin: 34; right: parent.right; rightMargin: 34; top: head.bottom; topMargin: 16; bottom: foot.top; bottomMargin: 18 }
                clip: true
                spacing: 4
                model: root.view
                boundsBehavior: Flickable.StopAtBounds
                delegate: Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool on: root.sel === index
                    width: rows.width
                    height: 52

                    Rectangle {
                        anchors.fill: parent
                        radius: Theme.corner(18)
                        color: row.on ? Theme.s2 : "transparent"
                    }

                    Row {
                        anchors { left: parent.left; leftMargin: 16; right: keycaps.left; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        spacing: 12

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: row.on ? Theme.accent : Theme.s3
                        }

                        Lb {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 92
                            text: row.modelData.cat
                            px: 10
                            color: row.on ? Theme.grey : Theme.mute
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 120
                            text: row.modelData.desc
                            textFormat: Text.PlainText
                            elide: Text.ElideRight
                            font { family: Theme.ui; pixelSize: 16 }
                            color: row.on ? Theme.fg : Theme.grey
                        }
                    }

                    Row {
                        id: keycaps
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
                        spacing: 6
                        Repeater {
                            model: row.modelData.keys
                            Rectangle {
                                required property string modelData
                                width: ktext.width + 18
                                height: 28
                                radius: Theme.corner(10)
                                color: row.on ? Theme.fg : Theme.s2
                                border { width: row.on ? 0 : 1; color: Theme.s3 }
                                Text {
                                    id: ktext
                                    anchors.centerIn: parent
                                    text: parent.modelData
                                    textFormat: Text.PlainText
                                    font { family: Theme.mono; pixelSize: 12; weight: Font.Bold }
                                    color: row.on ? Theme.ink : Theme.fg
                                }
                            }
                        }
                    }

                    HoverHandler { onHoveredChanged: if (hovered) root.sel = row.index }
                    TapHandler { onTapped: { root.sel = row.index; input.forceActiveFocus(); } }
                }
            }

            Row {
                id: foot
                anchors { left: parent.left; leftMargin: 42; bottom: parent.bottom; bottomMargin: 24 }
                spacing: 28
                Lb { text: "↑↓ navigate"; px: 11 }
                Lb { text: "tab filter"; px: 11 }
                Lb { text: "esc close"; px: 11 }
            }
        }
    }
}
