pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pipewire
import Quickshell.Services.SystemTray
import Quickshell.Wayland
import qs.services
import qs.settings

// то, что трогают бар, быстрые настройки, Glyph и лок: звук, яркость, раскладка, запись, ночник, авиарежим, кофеин, vpn
Singleton {
    id: root

    // deck (панель снизу) открыта — SysStats нужен подробный опрос, как на пустом воркспейсе (Home)
    property bool deckOpen: false
    // пикер обоев открыт — дом меняет обои сразу, без волны: её уже показал пикер
    property bool wallOpen: false

    // ---- звук ----
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var mic: Pipewire.defaultAudioSource
    PwObjectTracker { objects: [root.sink, root.mic] }
    readonly property real vol: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? true
    readonly property bool micOn: !(mic?.audio?.muted ?? true)
    function setVol(v) {
        if (!sink?.audio) return;
        sink.audio.muted = false;
        sink.audio.volume = Math.max(0, Math.min(1, v));
    }
    // микрофон кто-то слушает — центр знака в баре краснеет
    PwNodeLinkTracker { id: micUse; node: root.mic }
    readonly property bool live: rec || micUse.linkGroups.length > 0

    // ---- яркость: встроенная (brightnessctl) + внешние по DDC/CI (ddcutil) ----
    readonly property real bri: Backlight.value
    readonly property bool hasBri: Backlight.available
    signal briMoved()
    function setBri(v) { Backlight.set(v); }
    function hasBriFor(mon) { return Backlight.hasFor(mon); }
    function briFor(mon) { return Backlight.valueFor(mon); }
    function setBriFor(mon, v) { Backlight.setFor(mon, v); }
    Connections { target: Backlight; function onMoved() { root.briMoved(); } }
    Binding { target: Backlight; property: "steps"; value: Theme.state.briSteps }

    // ---- раскладка: старт — main-клавиатура из hyprctl, дальше событие activelayout ----
    property string kbd: ""
    property string mainKbdName: ""
    property var keyboardLayouts: []
    property var capsLock: null
    property var numLock: null
    property var kbdLocks: ({})
    signal keyboardLockChanged(string key, bool enabled)
    function refreshKeyboard() { keyboardRead.restart(); }
    Timer { id: keyboardRead; interval: 30; onTriggered: if (!keyboard.running) keyboard.running = true; else restart() }
    Process {
        id: keyboard
        running: true
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let keys;
                try { keys = JSON.parse(text).keyboards; } catch (e) { return; }
                const main = keys?.find(k => k.main) ?? keys?.[0];
                const layouts = main?.layout?.split(",") ?? [];
                const variants = main?.variant?.split(",") ?? [];
                root.keyboardLayouts = layouts.map((layout, i) => variants[i] ? `${layout} (${variants[i]})` : layout).filter(Boolean);
                if (!main) return;
                root.mainKbdName = main.name ?? "";
                if (!root.kbd) root.kbd = main.active_keymap ?? "";
                const prev = root.kbdLocks;
                const next = {};
                let capsEvent = null;
                let numEvent = null;
                for (const k of keys) {
                    if (!k?.name) continue;
                    const c = k.capsLock ?? null;
                    const n = k.numLock ?? null;
                    next[k.name] = { caps: c, num: n };
                    const old = prev[k.name];
                    if (old) {
                        if (old.caps !== null && c !== null && old.caps !== c) capsEvent = c;
                        if (old.num !== null && n !== null && old.num !== n) numEvent = n;
                    }
                }
                root.kbdLocks = next;
                root.capsLock = capsEvent !== null ? capsEvent : (main.capsLock ?? null);
                root.numLock = numEvent !== null ? numEvent : (main.numLock ?? null);
                if (capsEvent !== null) root.keyboardLockChanged("Caps Lock", capsEvent);
                if (numEvent !== null) root.keyboardLockChanged("Num Lock", numEvent);
            }
        }
    }
    Connections {
        target: Hyprland
        function onRawEvent(e) {
            if (e.name !== "activelayout") return;
            const comma = e.data.indexOf(",");
            const dev = comma >= 0 ? e.data.slice(0, comma) : "";
            if (!root.mainKbdName || dev === root.mainKbdName) root.kbd = e.data.slice(comma + 1);
        }
    }
    readonly property string layout: kbd.slice(0, 2).toLowerCase() // "English (US)" → en

    // ---- запись и авиарежим: их же включают бинды hypr, поэтому опрос. Ночник — общий с demonshot, в его rules.json
    // ponytail: pgrep раз в 3 с; станет заметно — следить за процессами через systemd-run --scope ----
    property bool rec: false
    readonly property bool night: Rules.store.night
    property bool air: false
    Process {
        id: poll
        command: ["sh", "-c", "pgrep -f '^gpu-screen-recorder' >/dev/null && echo rec; "
                            + "rfkill -rno SOFT | grep -qv '^blocked' || echo air"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.rec = text.includes("rec");
                root.air = text.includes("air");
            }
        }
    }
    Timer { running: true; repeat: true; interval: 3000; triggeredOnStart: true; onTriggered: poll.running = true }

    function sh(c) { Quickshell.execDetached(["sh", "-c", c]); }
    // настройки записи из Theme.state (quick/Rec) → флаги gpu-screen-recorder; их же берёт скриншотилка
    readonly property var recFps: [30, 60, 120]
    function recArgs() {
        const st = Theme.state;
        const a = ["", "default_output", "default_input", "default_output|default_input"][st.recAudio];
        return `-f ${st.recFps} -q ${["medium", "high", "very_high", "ultra"][st.recQuality]} -cursor ${st.recCursor ? "yes" : "no"}` + (a ? ` -a "${a}"` : "");
    }
    // второй раз — стоп. Область — slurp; отменили выбор — gsr не стартует, rec поправит опрос
    function toggleRec() {
        const w = Theme.state.recArea ? `-w region -region "$(slurp -f %wx%h+%x+%y)"` : `-w ${Hyprland.focusedMonitor?.name ?? "screen"}`;
        sh(`pkill -INT -f '^gpu-screen-recorder' || exec gpu-screen-recorder ${w} ${recArgs()} -o "$(xdg-user-dir VIDEOS)/rec-$(date +%F_%H-%M-%S).mp4"`);
        rec = !rec;
    }
    function toggleNight() { Rules.store.night = !night; Rules.night(); }
    function toggleAir() { Quickshell.execDetached(["rfkill", air ? "unblock" : "block", "all"]); air = !air; }
    function toggleMic() { if (mic?.audio) mic.audio.muted = !mic.audio.muted; }


    // ---- Bluetooth сам не переподключает устройства, когда адаптер включили обратно (пилюля, авиарежим, rfkill).
    // BlueZ сначала рвёт соединения и только потом гасит адаптер (Connected:false за 40–90 мс до Powered:false), так что
    // снимок в момент выключения пуст. Поэтому список подключённых пишем с задержкой: выключение её отменяет, и в
    // btResume остаётся то, что было до. Отключил сам или наушники убрали в кейс — через полсекунды список это примет ----
    readonly property var btOn: Bluetooth.devices.values.filter(d => d.connected).map(d => d.address)
    property var btResume: []
    onBtOnChanged: btKeep.restart()
    Timer { id: btKeep; interval: 500; running: true; onTriggered: if (Bluetooth.defaultAdapter?.enabled && !btResumeT.running) root.btResume = root.btOn }
    Connections {
        target: Bluetooth.defaultAdapter
        function onEnabledChanged() { if (Bluetooth.defaultAdapter.enabled) btResumeT.restart(); else { btKeep.stop(); btResumeT.stop(); } }
    }
    // адаптеру нужно время после включения
    Timer { id: btResumeT; interval: 1500; onTriggered: { for (const d of Bluetooth.devices.values) if (root.btResume.includes(d.address) && !d.connected) d.connect(); } }

    // ---- кофеин: не спать. Ингибитору нужно живое окно — невидимое 1×1 (0×0 не маппится в Wayland) ----
    property bool caffeine: false
    IdleInhibitor {
        enabled: root.caffeine
        window: PanelWindow {
            visible: root.caffeine
            anchors { top: true; left: true }
            implicitWidth: 1
            implicitHeight: 1
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "glyph-caffeine"
            mask: Region {}
        }
    }

    // ---- vpn: NetBird ----
    readonly property string vpnUrl: Theme.state.vpnUrl
    property bool vpn: false
    property bool vpnBusy: false
    property bool vpnInstalled: true
    property string vpnIp: ""
    property string vpnFqdn: ""
    property string vpnMgmt: ""
    property bool vpnMgmtConnected: false
    property var vpnPeers: []
    property var vpnProfiles: []

    function refreshVpn() {
        if (!nbStatus.running) nbStatus.running = true;
        if (!nbProfiles.running) nbProfiles.running = true;
    }

    function toggleVpn() {
        if (vpnBusy) return;
        vpnBusy = true;
        nbToggle.command = vpn
            ? ["/home/patrick/.local/bin/netbird-vpn", "down"]
            : (vpnUrl ? ["/home/patrick/.local/bin/netbird-vpn", "up", "--management-url", vpnUrl] : ["/home/patrick/.local/bin/netbird-vpn", "up"]);
        nbToggle.running = true;
    }

    function selectVpnProfile(name) {
        if (vpnBusy || !name) return;
        vpnBusy = true;
        nbProfAct.command = ["netbird", "profile", "select", name];
        nbProfAct.running = true;
    }

    function addVpnProfile(name) {
        if (vpnBusy || !name) return;
        vpnBusy = true;
        nbProfAct.command = ["sh", "-c", 'netbird profile add "$1" && netbird profile select "$1"', "sh", name];
        nbProfAct.running = true;
    }

    Process {
        id: nbStatus
        running: true
        command: ["netbird", "status", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    root.vpnInstalled = true;
                    root.vpn = (j.daemonStatus ?? j.localPeerState?.state) === "Connected";
                    root.vpnIp = j.netbirdIp ?? j.localPeerState?.netbirdIp ?? "";
                    root.vpnFqdn = j.fqdn ?? j.localPeerState?.fqdn ?? "";
                    root.vpnMgmt = j.management?.url ?? j.managementState?.url ?? "";
                    root.vpnMgmtConnected = !!(j.management?.connected ?? j.managementState?.connected);
                    root.vpnPeers = (j.peers?.details ?? []).slice().sort((a, b) => {
                        const ca = a.status === "Connected" ? 0 : 1;
                        const cb = b.status === "Connected" ? 0 : 1;
                        return ca - cb || (a.fqdn || "").localeCompare(b.fqdn || "");
                    });
                } catch (e) {
                    root.vpn = false;
                    root.vpnPeers = [];
                }
            }
        }
        onExited: code => {
            if (code === 127) root.vpnInstalled = false;
            else if (code !== 0) root.vpn = false;
        }
    }

    Process {
        id: nbProfiles
        running: true
        command: ["netbird", "profile", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const list = [];
                for (const line of text.trim().split("\n")) {
                    const t = line.trim();
                    if (!t || /^NAME\b/i.test(t)) continue;
                    const active = /\*\s*$/.test(t);
                    const name = t.replace(/\s*\*\s*$/, "").trim().split(/\s+/)[0];
                    if (name) list.push({ name, active });
                }
                root.vpnProfiles = list;
            }
        }
    }

    Process {
        id: nbToggle
        onExited: {
            root.vpnBusy = false;
            root.refreshVpn();
        }
    }

    Process {
        id: nbProfAct
        onExited: {
            root.vpnBusy = false;
            root.refreshVpn();
        }
    }

    Timer { interval: 5000; running: true; repeat: true; onTriggered: root.refreshVpn() }
}
