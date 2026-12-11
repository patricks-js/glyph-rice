//@ pragma IconTheme Rice
import QtQuick
import Quickshell
import Quickshell.Hyprland
import "bar"
import "binds"
import "cal"
import "clip"
import "deck"
import "glyph"
import "home"
import "launcher"
import "note"
import "power"
import "prefs"
import "quick"
import "settings"
import "shot"
import "vpn"
import "wall"

ShellRoot {
    id: shell

    Launcher { id: launcher }
    Quick { id: quick; onPowerRequested: power.open(); onSettingsRequested: prefs.open() }
    Power { id: power }
    Prefs { id: prefs; onWallRequested: walls.open() }
    Glyph {}
    Cal { id: cal }
    Binds { id: binds }
    Clip { id: clip }
    Note { id: note }
    Deck { id: deck }
    Shot { id: shot }
    Vpn { id: vpn }
    Walls { id: walls }

    Variants {
        model: Quickshell.screens
        Scope {
            id: s
            required property var modelData
            Back { screen: s.modelData }
            Home { screen: s.modelData; visible: Theme.scr(s.modelData.name, "home") }
            Hot { screen: s.modelData; onTriggered: quick.peek() }
            Bar {
                screen: s.modelData
                visible: Theme.scr(s.modelData.name, "bar")
                onMarkClicked: launcher.toggle()
                onTrayClicked: quick.toggle()
                onPowerClicked: power.visible ? power.close() : power.open()
                onClockClicked: cal.toggle()
            }
        }
    }

    Component.onCompleted: {
        termGlass = Theme.isGlass("term");
        hypr();
        if (Theme.state.scheme !== "default") Theme.apps();
        Rules.night();
        Rules.idle();
    }
    function hypr() {
        Rules.monitor();
        Rules.input();
        Rules.motion();
        Rules.layout();
        Theme.apply();
    }
    Connections {
        target: Hyprland
        function onRawEvent(e) { if (e.name === "configreloaded") shell.hypr(); }
    }
    Connections {
        target: Quickshell
        function onScreensChanged() { Rules.monitor(true); }
    }
    Connections {
        target: Theme
        function onGreysChanged() { paint.restart(); }
    }
    Timer { id: paint; interval: 300; onTriggered: { Theme.apply(); Theme.apps(); } }
    // тона обоев (Theme.pick) — здесь, не в Theme: его грузит и лок, ему хватает готовых из glyph.json. Пусто — копия обоев не
    // загрузилась (серые дают 16 цветов): старые тона остаются. Новые обои — с первого тона
    ColorQuantizer {
        source: Theme.url(Theme.wallSrc(Theme.wall))
        depth: 4
        rescaleSize: 64
        onColorsChanged: {
            if (!colors.length) return;
            const t = Theme.pick(colors);
            if (t.join() === Theme.state.tones.join()) return;
            Theme.state.tones = t;
            Theme.state.paintAt = 0;
        }
    }
    property bool termGlass: false
    Connections {
        target: Theme.state
        function onRoundingChanged() { Theme.apply(); }
        function onGlassChanged() {
            const on = Theme.isGlass("term");
            if (on === shell.termGlass) return;
            shell.termGlass = on;
            Theme.apply();
        }
        function onGlassAlphaChanged() { if (Theme.isGlass("term")) Theme.apply(); }
        function onNotifyCapsLockChanged() { if (Theme.state.notifyCapsLock) Sys.refreshKeyboard(); }
        function onNotifyNumLockChanged() { if (Theme.state.notifyNumLock) Sys.refreshKeyboard(); }
    }
    Connections {
        target: Rules.store
        function onUltraChanged() { Theme.apply(); }
        function onGameChanged() { Rules.motion(); Theme.apply(); }
    }

    Shortcut { name: "launcher"; description: "launcher (Super+A)"; onPressed: launcher.toggle() }
    Shortcut { name: "altar"; description: "deck: bottom dashboard"; onPressed: deck.toggle() }
    Shortcut { name: "quick"; description: "quick settings"; onPressed: quick.toggle() }
    Shortcut { name: "ward"; description: "quick settings"; onPressed: quick.toggle() }
    Shortcut { name: "settings"; description: "settings"; onPressed: prefs.toggle() }
    Shortcut { name: "keyboardLocks"; description: "refresh Caps Lock and Num Lock"; onReleased: if (Theme.state.notifyCapsLock || Theme.state.notifyNumLock) Sys.refreshKeyboard() }
    Shortcut { name: "power"; description: "power menu"; onPressed: power.visible ? power.close() : power.open() }
    Shortcut { name: "shot"; description: "screenshot"; onPressed: shot.open() }
    Shortcut { name: "pact"; description: "vpn: clash verge"; onPressed: vpn.toggle() }
    Shortcut { name: "clip"; description: "clipboard history"; onPressed: clip.toggle() }
    Shortcut { name: "note"; description: "quick note"; onPressed: note.toggle() }
    Shortcut { name: "wall"; description: "wallpapers"; onPressed: walls.toggle() }
    Shortcut { name: "binds"; description: "window keybinds (Super+/)"; onPressed: binds.toggle() }
    Shortcut { name: "game"; description: "game mode"; onPressed: Rules.store.game = !Rules.store.game }

    component Shortcut: GlobalShortcut { appid: "shell" }
}
