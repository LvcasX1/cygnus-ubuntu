//@ pragma UseQApplication
//
// Solitude island bar — a standalone Quickshell bar.
//   quickshell -p bar.qml
//
// Three rounded slabs (left / center / right) floating in a transparent
// strip, each stroked with the same gradient Hyprland paints around the
// focused window. Workspaces and clock are implemented; the remaining
// modules are specified in README.md and drop into the same three lists.

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.Polkit
import Quickshell.Services.SystemTray
import Quickshell.Services.UPower
import Quickshell.Wayland
import Quickshell.Widgets
import "pods.js" as Pods
import "tailscale.js" as Ts

ShellRoot {
  id: shell

  // ------------------------------------------------------------ palette
  readonly property color background:  "#101315"
  readonly property color foreground:  "#cacccc"
  readonly property color accent:      "#798186"
  readonly property color urgent:      "#de6145"
  readonly property color selection:   "#343d41"   // slider troughs, hovered rows
  readonly property color muted:       "#4b4e55"   // secondary label text
  readonly property string fontFamily: "JetBrainsMono Nerd Font"
  readonly property int   fontSize:    12
  // Right-side glyphs. Material Design marks carry padding inside the em box,
  // so at 12px they read ~20% smaller than 12px digits do. Text stays at
  // fontSize; only the indicator glyphs take this. One number to tune.
  readonly property int   iconSize:    15
  // Gap on each side of every right-side glyph, so 2x this between neighbours.
  readonly property int   iconGap:     6

  // Font roles named after Omarchy's Style.font.*, so panel typography is the
  // same hierarchy it uses: caption for the dim uppercase status lines, body
  // for row names, title for panel headings, display for the hero glyph.
  readonly property int fontCaption:   fontSize - 3
  readonly property int fontBodySmall: fontSize - 2
  readonly property int fontBody:      fontSize
  readonly property int fontHeading:   fontSize + 3
  readonly property int fontTitle:     fontSize + 4
  readonly property int fontDisplay:   34

  // ------------------------------------------------------------ geometry
  readonly property int  barSize:          26   // strip height
  readonly property int  islandRadius:     10
  readonly property real islandBorderWidth: 1.5 // real, not int — 1.5 must not truncate
  readonly property real islandAlpha:      0.96 // matches unfocused window opacity
  readonly property int  islandInset:      3    // slab float inside the strip
  readonly property int  islandPadding:    6    // slab edge -> first widget
  readonly property int  islandEdgeMargin: 8    // outer slab -> screen edge

  // The active-border gradient from hyprland.conf. Qt hex is #AARRGGBB, so
  // Hyprland's rgba(798186ee) becomes #ee798186.
  readonly property color borderStart: "#ee798186"
  readonly property color borderEnd:   "#eecacccc"

  // ------------------------------------------------- right-side data sources
  //
  // Two kinds. UPower, BlueZ and PipeWire come from Quickshell's own DBus
  // services — but only if something *binds* to them: the first property read
  // starts the async fetch, so a one-shot read at startup always sees zeros.
  // The bindings inside each module are what force that init.
  //
  // The rest is one shell probe, because Quickshell.Networking speaks
  // NetworkManager and nothing else ("Network will not work. Could not find an
  // available backend"). This machine runs iwd + systemd-networkd, so the link
  // is read from /proc/net/wireless and /sys/class/net instead. Backlight rides
  // along in the same poll rather than paying for another.
  //
  // Tailscale used to ride along too, as one up/down/absent field. It has its
  // own service now — see TailscaleService below — because the panel needs the
  // whole of `tailscale status --json`, not a summary.
  property string netKind:      "off"      // wifi | ethernet | off
  property int    netStrength:  0          // 0-100, wifi only
  property int    backlight:    -1         // 0-100, -1 = no backlight device
  property bool   haveBrightnessctl: false // slider is inert without it
  property bool   haveHyprlock: false      // System > Lock hides without it
  property bool   btPresent: false         // /sys/class/bluetooth has an hciN
  property int    kbdBacklight: -1         // 0-100, -1 = no keyboard backlight
  property bool   lidAwake: false          // a handle-lid-switch inhibitor is held
  property bool   twingateInstalled: false // the Twingate module's CLI probe found it
  // NetworkManager, when it is there. This is the backend Omarchy's network
  // panel is written against and the only one Quickshell.Networking speaks
  // (NetworkBackendType is None | NetworkManager, nothing else), so with NM
  // running the module reads live objects instead of parsing iwctl. Without it
  // the /proc + iwctl probe above still drives everything.
  readonly property bool nmReady: Networking.backend === NetworkBackendType.NetworkManager

  readonly property var nmWifi: {
    if (!nmReady) return null
    for (const d of Networking.devices.values) if (d.type === DeviceType.Wifi) return d
    return null
  }
  readonly property var nmWired: {
    if (!nmReady) return null
    for (const d of Networking.devices.values)
      if (d.type === DeviceType.Wired && d.connected) return d
    return null
  }
  readonly property var nmActive: {
    const d = nmWifi
    if (!d || !d.networks) return null
    for (const n of d.networks.values) if (n.connected) return n
    return null
  }

  // What the glyph actually renders, from whichever source is live.
  readonly property string linkKind: nmReady
    ? (nmActive ? "wifi" : (nmWired ? "ethernet" : "off"))
    : netKind
  readonly property int linkStrength: {
    if (!nmReady) return netStrength
    if (!nmActive) return 0
    const raw = nmActive.signalStrength
    // NM reports 0-100; normalise in case a backend hands back a 0-1 fraction,
    // which would otherwise pin the ladder to one bar forever.
    return Math.round(raw <= 1 ? raw * 100 : raw)
  }
  readonly property string linkAddress: nmReady
    ? ((nmWifi && nmWifi.address) || (nmWired && nmWired.address) || "")
    : ""

  property string monName:   ""            // focused output, e.g. eDP-1
  property int    monWidth:  0             // physical pixels
  property int    monHeight: 0
  property real   monScale:  0
  // Every enabled output, as {name, width, height, scale}. The mon* fields
  // above are the focused one out of this list.
  property var    monitors:  []

  // ----------------------------------------------------------------- AirPods
  //
  // BlueZ has no org.bluez.Battery1 for AirPods, so per-pod battery, the
  // listening modes and ear detection can only come from a daemon that speaks
  // Apple's AAP protocol. librepods does; the packaged build publishes nothing
  // a shell can read, so steps/16-librepods.sh builds the fork that does.
  //
  // It writes one line of JSON to $XDG_STATE_HOME/librepods/status.json on
  // every change and removes the file when it quits, which is why nothing here
  // polls: the file appearing is the daemon starting, its absence is the
  // daemon gone.
  readonly property string podsStatePath:
    (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
    + "/librepods/status.json"

  property bool   podsDaemon:    false     // the status file exists
  property bool   podsConnected: false     // the AAP link, not the daemon
  property string podsDevice:    ""        // the BlueZ alias
  property string podsModel:     ""        // marketing name, once identified
  property bool   podsProSeries: false
  property bool   podsHeadset:   false     // AirPods Max: one battery, no case
  property bool   podsHasOff:          true   // the Pro 3 dropped Off
  property bool   podsHasNoiseControl: true   // AirPods 1, 2, 3 and plain 4 have no modes
  property bool   podsHasAdaptive:     false
  property bool   podsHasCA:           false  // Conversation Awareness
  property bool   podsHasOneBud:       false
  property int    podsNoiseMode:     Pods.NOISE_UNKNOWN
  property int    podsAdaptiveLevel: 0      // 0-100, only while Adaptive is live
  property bool   podsCA:            false
  property bool   podsOneBud:        false
  property int    podsEarDetection:  Pods.EAR_PAUSE_ONE_OUT
  property int    podsLidState:      Pods.LID_UNKNOWN
  property bool   podsSchemaUnsupported: false
  property var    podsLeft:  Pods.defaultPod()
  property var    podsRight: Pods.defaultPod()
  property var    podsCase:    ({ level: Pods.LEVEL_UNKNOWN, charging: false })
  property var    podsHeadsetBattery: ({ level: Pods.LEVEL_UNKNOWN, charging: false })
  property string podsError:  ""           // a status file that would not parse
  property string podsAction: ""           // a verb librepods-ctl rejected
  property string podsCtl:    ""           // absolute path, from the probe

  readonly property int podsLowPercent: 20

  readonly property bool podsPresent: podsDaemon && podsConnected
  // Battery keeps arriving over BLE while the audio link is down, so a closed
  // case still has something to draw.
  readonly property bool podsHaveBattery: podsDaemon && (podsHeadset
    ? podsHeadsetBattery.level !== Pods.LEVEL_UNKNOWN
    : (podsLeft.level  !== Pods.LEVEL_UNKNOWN
       || podsRight.level !== Pods.LEVEL_UNKNOWN
       || podsCase.level  !== Pods.LEVEL_UNKNOWN))
  readonly property var podsModes:
    Pods.availableModes(podsHasNoiseControl, podsHasOff, podsHasAdaptive)

  // What the bar puts next to the glyph: the side that runs out first.
  readonly property int podsBarLevel: {
    if (podsHeadset) return podsHeadsetBattery.level
    if (podsLeft.level === Pods.LEVEL_UNKNOWN) return podsRight.level
    if (podsRight.level === Pods.LEVEL_UNKNOWN) return podsLeft.level
    return Math.min(podsLeft.level, podsRight.level)
  }
  readonly property bool podsBarLow: podsBarLevel !== Pods.LEVEL_UNKNOWN
    && podsBarLevel <= podsLowPercent

  // A control verb is a write to the pods over Bluetooth, and the daemon only
  // rewrites its file once they answer — a beat long enough that the click
  // reads as dead. So the new value is applied here first and held, and
  // whichever lands first, the daemon's own state or the timeout, wins.
  property string podsPendingField: ""
  property var    podsPendingValue: null
  // One slot, not a queue: a verb sent while another is in flight replaces the
  // waiting one rather than stacking, which is what a dragged slider produces.
  property var    podsQueued: null
  readonly property int podsSettleMs: 4000
  readonly property int podsActionMs: 2200

  function podsApplyLine(raw) {
    const status = Pods.parseStatus(raw)
    if (!status.ok) {
      // A line we cannot read still proves the daemon is running and writing.
      podsDaemon = true
      podsConnected = false
      podsSchemaUnsupported = status.schemaTooNew
      podsError = status.lastError
      return
    }
    podsDaemon = true
    podsSchemaUnsupported = false
    podsError = ""

    podsConnected  = status.connected
    podsDevice     = status.deviceName
    podsModel      = status.modelName
    podsProSeries  = status.isProSeries
    podsHeadset    = status.isHeadset
    podsHasOff          = status.supportsNoiseOff
    podsHasNoiseControl = status.supportsNoiseControl
    podsHasAdaptive     = status.supportsAdaptive
    podsHasCA           = status.supportsConversationalAwareness
    podsHasOneBud       = status.supportsOneBudANC
    podsLeft            = status.left
    podsRight           = status.right
    podsCase            = status.caseBattery
    podsHeadsetBattery  = status.headset
    podsLidState        = status.lidState

    podsNoiseMode     = podsSettle("podsNoiseMode",     status.noiseMode)
    podsAdaptiveLevel = podsSettle("podsAdaptiveLevel", status.adaptiveNoiseLevel)
    podsCA            = podsSettle("podsCA",            status.conversationalAwareness)
    podsOneBud        = podsSettle("podsOneBud",        status.oneBudANC)
    podsEarDetection  = podsSettle("podsEarDetection",  status.earDetectionBehavior)
  }

  // The daemon removes the file when it stops, so an absent file is a stopped
  // daemon and not an error worth showing.
  function podsGone() {
    podsDaemon = false
    podsConnected = false
    podsSchemaUnsupported = false
    podsError = ""
  }

  function podsSettle(field, reported) {
    if (podsPendingField !== field) return reported
    if (reported === podsPendingValue) { podsClearPending(); return reported }
    return podsPendingValue
  }

  function podsClearPending() {
    podsPendingField = ""
    podsPendingValue = null
    podsSettleTimer.stop()
  }

  function podsSend(verb, field, optimistic) {
    if (verb === "" || podsCtl === "") return
    podsPendingField = field
    podsPendingValue = optimistic
    shell[field] = optimistic
    podsSettleTimer.restart()
    if (podsCtlProc.running) {
      podsQueued = { verb: verb, field: field, optimistic: optimistic }
      return
    }
    podsCtlProc.command = [podsCtl, verb]
    podsCtlProc.running = true
  }

  // Guards the bar's right click as much as the panel rows: a mode the device
  // does not have is not sent at all.
  function podsSetNoiseMode(mode) {
    if (podsModes.indexOf(mode) < 0) return
    podsSend(Pods.noiseModeVerb(mode), "podsNoiseMode", mode)
  }

  function podsCycleNoiseMode() {
    if (!podsPresent || podsModes.length === 0) return
    const at = podsModes.indexOf(podsNoiseMode)
    // An unknown current mode has no next one, so start at the head.
    podsSetNoiseMode(at < 0 ? podsModes[0] : podsModes[(at + 1) % podsModes.length])
  }

  function podsSetAdaptiveLevel(level) {
    const clamped = Math.max(0, Math.min(100, Math.round(level)))
    podsSend("adaptive:" + clamped, "podsAdaptiveLevel", clamped)
  }

  function podsSetCA(on) {
    podsSend(on ? "ca:on" : "ca:off", "podsCA", on)
  }

  function podsSetOneBud(on) {
    podsSend(on ? "onebud:on" : "onebud:off", "podsOneBud", on)
  }

  function podsCycleEarDetection() {
    const next = (podsEarDetection + 1) % Pods.EAR_BEHAVIOR_COUNT
    podsSend(Pods.earDetectionVerb(next), "podsEarDetection", next)
  }

  FileView {
    id: podsState
    path: shell.podsStatePath
    watchChanges: true
    printErrors: false
    // text() is stale inside the change signal, so both paths go through reload.
    onFileChanged: reload()
    onLoaded: shell.podsApplyLine(text())
    onLoadFailed: shell.podsGone()
  }

  Timer {
    // Bounds the optimistic hold, and re-reads: a verb that changed nothing
    // leaves the file untouched, so no watch fires to correct the display.
    id: podsSettleTimer
    interval: shell.podsSettleMs
    onTriggered: { shell.podsClearPending(); podsState.reload() }
  }

  Timer {
    id: podsActionTimer
    interval: shell.podsActionMs
    onTriggered: shell.podsAction = ""
  }

  Process {
    id: podsCtlProc
    stderr: StdioCollector { id: podsCtlErr; waitForEnd: true }
    onExited: (code, status) => {
      if (code !== 0) {
        shell.podsClearPending()
        podsState.reload()
        shell.podsQueued = null
        // Its own field with its own timer, or the next status read wipes it
        // before it has been seen.
        shell.podsAction = Pods.elideError(podsCtlErr.text
          || "librepods-ctl rejected the command")
        podsActionTimer.restart()
      }
      if (shell.podsQueued) {
        const next = shell.podsQueued
        shell.podsQueued = null
        shell.podsSend(next.verb, next.field, next.optimistic)
      }
    }
  }

  // ---------------------------------------------------------------- launcher
  // Omarchy v4 folded its launcher into the shell process for the same reason
  // the bar is not Waybar: a separate app means a second theme that drifts.
  // This one is built from the components already here, so the palette, the
  // stroke and the font come from the same tokens the islands use.
  property bool launcherOpen: false

  // Clicking the bar icon of an open panel has two possible outcomes: the
  // compositor consumes the click to dismiss the grab (nothing more to do), or
  // the click also reaches the icon and would reopen what just closed. This
  // records the dismissal so a reopen arriving in the same breath is ignored.
  property double lastPanelClose: 0

  // Every screen gets its own bar and so its own copy of each popup, and one
  // launcher window. Only the copy on activeScreen shows. A bar click pins it
  // to the screen that bar is on; a keybind or IPC call to the focused
  // monitor, captured at open so it stays put while the pointer wanders.
  property string activeScreen: ""
  property string pendingScreen: ""

  function screenOf(item) {
    const win = item ? item.QsWindow.window : null
    return win && win.screen ? win.screen.name : ""
  }

  function focusedScreen() {
    if (Hyprland.focusedMonitor) return Hyprland.focusedMonitor.name
    return Quickshell.screens.length ? Quickshell.screens[0].name : ""
  }

  // A stale name (the monitor was unplugged) falls back to the first screen
  // rather than leave the popup nowhere.
  function isActiveScreen(name) {
    if (Quickshell.screens.some(s => s.name === activeScreen))
      return name === activeScreen
    return Quickshell.screens.length > 0 && name === Quickshell.screens[0].name
  }

  function onActiveScreen(item) { return isActiveScreen(screenOf(item)) }

  onOpenPanelChanged: if (openPanel !== "") {
    activeScreen = pendingScreen || focusedScreen()
    pendingScreen = ""
  }

  function togglePanel(name, item) {
    if (openPanel === name) { openPanel = ""; return }
    if (new Date().getTime() - lastPanelClose < 250) return
    panelFloating = false                 // bar click: hang it under its icon
    pendingScreen = screenOf(item)
    openPanel = name
  }

  function notePanelClosed() {
    lastPanelClose = new Date().getTime()
    openPanel = ""
  }

  // A panel has two homes. Clicking its bar icon drops it under that icon,
  // where the eye and the pointer already are. Reaching the same panel from the
  // arch menu has no such icon to point at — the pointer is over on the left,
  // and hanging the panel off a module on the right would throw it to the
  // opposite corner — so that route centres it instead.
  //
  // The menu itself stays under its own icon either way. It is the thing being
  // opened that moves to the middle, not the thing opening it.
  //
  // It is one popup either way. Only the anchor moves, so the right-hand
  // modules keep exactly the behaviour they had.
  property bool panelFloating: false

  // The screen in logical pixels, which is the coordinate space the bar's root
  // item uses. hyprctl reports physical pixels, hence the divide.
  readonly property real screenW: monScale > 0 ? monWidth  / monScale : monWidth
  readonly property real screenH: monScale > 0 ? monHeight / monScale : monHeight

  // monWidth and friends start at 0 and stay there until the first probe lands.
  // Centring against a zero-sized screen puts the popup at a negative offset,
  // which is off-screen, so until the numbers arrive every popup keeps the
  // anchored placement. A panel opened in that first moment hangs under its
  // icon instead of centring — visibly wrong-ish, rather than invisible.
  readonly property bool canCenter: screenW > 0 && screenH > 0
  readonly property bool floatPanels: panelFloating && canCenter

  // Centre a popup that is anchored to a bar module, written as an offset from
  // that module: mapToItem(null, …) is the module's position inside the bar
  // window's root item, and the bar spans the full width at the top, so that
  // item's coordinates are the screen's.
  //
  // The 1x1 rect is a point to hang a corner on — with edges Top|Left and
  // gravity Bottom|Right the popup's own top-left lands on it.
  function centerRect(item, w, h) {
    const p = item.mapToItem(null, 0, 0)
    const win = item.QsWindow.window
    const sw = win && win.screen ? win.screen.width  : screenW
    const sh = win && win.screen ? win.screen.height : screenH
    return Qt.rect((sw - w) / 2 - p.x, (sh - h) / 2 - p.y, 1, 1)
  }

  // Lets a keybind open a specific panel, e.g.
  //   bind = SUPER, N, exec, quickshell ipc call panel toggle network
  IpcHandler {
    target: "panel"
    function toggle(name: string): void {
      shell.panelFloating = false         // a keybind points at no icon either,
      shell.openPanel = shell.openPanel === name ? "" : name
    }                                     // but it is the bar's panel it means
    function open(name: string): void {
      shell.panelFloating = false
      shell.openPanel = name
    }
    function close(): void { shell.openPanel = "" }
  }

  IpcHandler {
    target: "launcher"
    function toggle(): void { shell.launcherOpen = !shell.launcherOpen }
    function open(): void  { shell.launcherOpen = true }
    function close(): void { shell.launcherOpen = false }
  }

  // Same idea for the arch menu, and it can land on a page directly:
  //   bind = SUPER, Escape, exec, quickshell ipc call menu page system
  IpcHandler {
    target: "menu"
    function toggle(): void {
      shell.archPage = "root"
      shell.openPanel = shell.openPanel === "arch" ? "" : "arch"
    }
    function page(name: string): void {
      shell.archPage = shell.archPages[name] ? name : "root"
      shell.openPanel = "arch"
    }
    // Any row's action, without opening the menu at all:
    //   bind = SUPER SHIFT, Q, exec, quickshell ipc call menu run logout
    function run(act: string): void { shell.archRun(act) }
    function close(): void { shell.openPanel = "" }
  }

  // One row per visible .desktop entry, and nothing else.
  //
  // Desktop entries also carry their own actions — "New Private Window", "Open
  // in Safe Mode", one per browser profile — and listing those as rows of their
  // own buried the applications among them: a handful of apps could put a dozen
  // rows in front of the one being typed at. The launcher answers "which app",
  // and an app's actions are the app's own business once it is open.
  readonly property var launcherItems: {
    const out = []
    for (const app of DesktopEntries.applications.values) {
      if (app.noDisplay) continue
      out.push({
        entry: app,
        name: app.name || app.id,
        sub: app.genericName || app.comment || "",
        hay: [app.name, app.genericName, app.comment, app.id,
              (app.keywords || []).join(" "), (app.categories || []).join(" ")]
             .filter(Boolean).join(" ")
      })
    }
    // Every acting row of the arch menu, found by typing like any app. Read off
    // archPages rather than listed twice, so a new menu row is searchable with
    // no second edit, and hidden here on the same `when` that hides it there.
    // `act` goes through archRun, so the two are one path. "apps" is left out:
    // it opens the very launcher it would be picked from.
    for (const key in archPages) {
      const page = archPages[key]
      const trail = []
      for (let p = page; p && p.parent; p = archPages[p.parent]) trail.unshift(p.title)
      // A nested page's rows keep its title, or Lid's "Suspend" is two rows
      // that look identical to System's.
      const nested = page.parent && page.parent !== "root"
      for (const row of page.items) {
        if (!row.act || row.act === "apps" || row.when === false) continue
        const name = nested ? page.title + ": " + row.label : row.label
        out.push({
          act: row.act, g: row.g, entry: {},
          name: name,
          sub: trail.join(" › ") + (row.sub ? " · " + row.sub : ""),
          hay: [name, trail.join(" "), row.hay || ""].join(" ")
        })
      }
    }
    return out
  }

  // Ranked, not just filtered: a prefix hit beats a word-start hit beats a
  // loose subsequence, so typing "fire" puts Firefox above "Firewall config".
  function launcherScore(hay, needle) {
    if (!needle) return 1
    const h = hay.toLowerCase(), n = needle.toLowerCase()
    const i = h.indexOf(n)
    if (i === 0) return 100
    if (i > 0) return (h[i - 1] === " " || h[i - 1] === "-") ? 80 : 50
    let at = 0                       // fall back to a subsequence match
    for (const ch of n) {
      at = h.indexOf(ch, at) + 1
      if (at === 0) return 0
    }
    return 20
  }

  // --------------------------------------------------------------- wallpaper
  // swww takes the new image live. The choice is persisted outside the repo:
  // ~/.config/cygnus-ubuntu/current/background is the link the swww exec-once
  // loads at login, and current/wallpaper.conf is the variable hyprlock.conf
  // sources, so the next login and the lock screen agree with the desktop.
  // Both live under current/, which is gitignored — the configs themselves are
  // symlinks into the repo and are never rewritten.
  property bool wallOpen: false
  property string wallCurrent: ""
  // One overlay at a time: both want the keyboard, and stacked they read as one.
  onWallOpenChanged: if (wallOpen) { launcherOpen = false; activeScreen = focusedScreen() }
  onLauncherOpenChanged: if (launcherOpen) { wallOpen = false; activeScreen = focusedScreen() }
  readonly property string wallDir: Quickshell.env("HOME") + "/Pictures/wallpapers"

  FolderListModel {
    id: wallModel
    folder: "file://" + shell.wallDir
    nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp"]
    showDirs: false
    sortField: FolderListModel.Name
  }

  // By file name, not path: current/background is a link, and which side of it
  // a path was spelled from is not worth caring about.
  function wallIsCurrent(name) { return wallCurrent.split("/").pop() === name }

  function setWallpaper(path) {
    // A newline would break the hyprlang line written below.
    if (!path || /\n/.test(path)) return
    wallCurrent = path
    wallProc.running = false
    wallProc.command = ["sh", "-c",
      'swww img "$1" --transition-type fade; '
      + 'c="$HOME/.config/cygnus-ubuntu/current"; mkdir -p "$c" && '
      + 'ln -sfn "$1" "$c/background" && '
      + 'printf \'$lock_wallpaper = %s\\n\' "$1" > "$c/wallpaper.conf"', "sh", path]
    wallProc.running = true
  }

  function wallStep(d) {
    const n = wallModel.count
    if (n === 0) return
    let i = -1
    for (let k = 0; k < n; k++)
      if (wallIsCurrent(wallModel.get(k, "fileName"))) i = k
    setWallpaper(wallModel.get(((i + d) % n + n) % n, "filePath"))
  }

  Process { id: wallProc }

  Process {
    running: true
    command: ["sh", "-c",
      "readlink -f \"$HOME/.config/cygnus-ubuntu/current/background\""]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: if (shell.wallCurrent === "") shell.wallCurrent = text.trim()
    }
  }

  //   quickshell ipc call wallpaper next
  IpcHandler {
    target: "wallpaper"
    function toggle(): void { shell.wallOpen = !shell.wallOpen }
    function open(): void   { shell.wallOpen = true }
    function close(): void  { shell.wallOpen = false }
    function next(): void   { shell.wallStep(1) }
    function prev(): void   { shell.wallStep(-1) }
    function set(path: string): void { shell.setWallpaper(path) }
    function current(): string { return shell.wallCurrent }
  }

  // ------------------------------------------------------------- arch menu
  // Omarchy's omarchy-menu, adapted. Its shape is a flat top level whose rows
  // either run something or descend one level, each row a glyph and a label
  // with a way back at the top — the same walk, drawn with these tokens
  // instead of walker's dmenu, and trimmed to what this machine can do.
  //
  // Rows are data, not markup:
  //   g       leading glyph
  //   label   row text
  //   sub     dim trailing hint
  //   page    descend into archPages[page]
  //   act     dispatch through archRun()
  //   danger  paint urgent on hover
  //   when    false hides the row
  //   hay     extra words the launcher matches the row on
  // A new row is one line here, plus one case in archRun if it acts.
  //
  // Every glyph was resolved by name out of the font's post table — md-apps,
  // md-cog, md-power, md-lock, md-sleep, md-logout, md-restart, md-chevron_*
  // — not picked by eye, which is how the launcher once got a letter E in a box.
  readonly property var archPages: ({
    root: {
      title: "Solitude", parent: "",
      items: [
        { g: "󰀻", label: "Apps",   sub: "search", act:  "apps"   },
        { g: "󰒓", label: "Setup",                 page: "setup"  },
        { g: "󰐦", label: "System",                page: "system" }
      ]
    },

    // Nothing new behind these: each row opens the panel that its own bar glyph
    // already opens, so the right-hand modules are reachable without aiming at
    // a 15px target. Rows drop out on the same conditions the modules use.
    // Wallpaper is the exception: it has no bar glyph, and opens the picker.
    setup: {
      title: "Setup", parent: "root",
      items: [
        { g: "󰖩", label: "Network",    act: "panel:network",
          hay: "wifi wi-fi wireless" },
        { g: "󰂯", label: "Bluetooth",  act: "panel:bluetooth",
          when: btPresent },
        { g: "󰕾", label: "Audio",      act: "panel:audio",
          hay: "sound volume speaker output" },
        { g: "󰃟", label: "Brightness", act: "panel:brightness",
          when: backlight >= 0 },
        { g: "󰦝", label: "VPN",        act: "panel:twingate",
          when: twingateInstalled, hay: "twingate vpn shield" },
        { g: "󰁹", label: "Battery",    act: "panel:power",
          hay: "power" },
        { g: "󰸉", label: "Wallpaper",  act: "wallpaper",
          hay: "background desktop image picture" },
        { g: "󰌢", label: "Lid",        page: "lid",
          sub: lidAwake ? "stay awake" : "suspend" }
      ]
    },

    // Closing the lid is logind's call, not Hyprland's: nothing in hypr binds
    // the switch, so HandleLidSwitch decides. Rather than rewrite logind.conf
    // per click — root, and a daemon restart — "Stay awake" holds a
    // handle-lid-switch inhibitor, which any user may take and which logind
    // honours over the configured action.
    //
    // Session-scoped on purpose. The persistent default lives in
    // /etc/systemd/logind.conf.d/10-lid.conf, so a reboot always returns to
    // suspending, rather than leaving a lid that was inerted once still inert
    // the next time the machine goes in a bag.
    lid: {
      title: "Lid", parent: "setup",
      items: [
        { g: "󰒲", label: "Suspend",    act: "lid:suspend",
          sub: lidAwake ? "" : "active" },
        { g: "󰒳", label: "Stay awake", act: "lid:awake",
          sub: lidAwake ? "active" : "" }
      ]
    },

    // Hibernate is absent deliberately. logind answers CanHibernate=na on this
    // machine, the only swap is 3.8G of zram, and the kernel cmdline carries no
    // resume= — all three would have to change before the row could work, so a
    // row that reported "not available" would be the only honest version.
    //
    // Lock is hyprlock; the probe hides the row when it is not installed
    // rather than offering a no-op. `sudo apt install hyprlock` makes it appear.
    system: {
      title: "System", parent: "root",
      items: [
        { g: "󰌾", label: "Lock",      act: "lock", when: haveHyprlock,
          hay: "screen" },
        { g: "󰒲", label: "Suspend",   act: "suspend", hay: "sleep" },
        { g: "󰍃", label: "Log out",   act: "logout",
          danger: true, hay: "logout exit session" },
        { g: "󰜉", label: "Restart",   act: "reboot",   danger: true,
          hay: "reboot" },
        { g: "󰐥", label: "Shut down", act: "poweroff", danger: true,
          hay: "shutdown poweroff power off" }
      ]
    }
  })

  // Which page the menu is showing. Reset on close, so it never reopens
  // halfway down a descent.
  property string archPage: "root"

  function archDescend(page) { archPage = page }

  function archBack() {
    const p = archPages[archPage]
    archPage = (p && p.parent) ? p.parent : "root"
  }

  // setsid -f, not a bare child: logout and reboot both tear down this very
  // process, and a child still in the shell's process group can be killed
  // before systemd has taken the request.
  function archExec(cmd) {
    archProc.command = ["setsid", "-f", "sh", "-c", cmd]
    archProc.running = true
  }

  function archRun(act) {
    openPanel = ""                        // closes this menu and its grab
    archPage  = "root"

    // Opening another surface has to wait a beat. This click is still releasing
    // the menu's focus grab, and anything opened inside that release is torn
    // down with it.
    if (act.startsWith("panel:")) {
      archDefer.what = act.substring(6); archDefer.restart(); return
    }
    if (act === "apps" || act === "wallpaper") {
      archDefer.what = act === "apps" ? "launcher" : "wallpaper"
      archDefer.restart(); return
    }

    // The inhibitor is the whole mechanism: hold one and logind ignores the
    // switch, drop it and the configured action is back, no root either way.
    // The PID goes to a file because the obvious `pkill -f` pattern would also
    // match the very `sh -c` that archExec wrapped the command in, and kill the
    // shell mid-command.
    if (act === "lid:awake" || act === "lid:suspend") {
      const dir = 'd=$XDG_RUNTIME_DIR; [ -n "$d" ] || d=/tmp; '
      archExec(act === "lid:awake"
        ? dir + 'systemd-inhibit --what=handle-lid-switch --who=solitude-lid '
              + '--why=stay-awake --mode=block sleep infinity & '
              + 'echo $! > "$d/solitude-lid.pid"'
        : dir + 'kill $(cat "$d/solitude-lid.pid" 2>/dev/null) 2>/dev/null; '
              + 'rm -f "$d/solitude-lid.pid"')
      return
    }

    switch (act) {
      case "lock":     archExec("hyprlock");            break
      case "suspend":  archExec("systemctl suspend");   break
      case "logout":   archExec("hyprctl dispatch 'hl.dsp.exit()'"); break
      case "reboot":   archExec("systemctl reboot");    break
      case "poweroff": archExec("systemctl poweroff");  break
    }
  }

  Process { id: archProc }

  Timer {
    id: archDefer
    property string what: ""
    interval: 120
    onTriggered: {
      if (archDefer.what === "launcher") shell.launcherOpen = true
      else if (archDefer.what === "wallpaper") shell.wallOpen = true
      else if (archDefer.what !== "") {
        shell.panelFloating = true        // reached from the menu, so centre it
        shell.openPanel = archDefer.what
      }
      archDefer.what = ""
    }
  }

  // --------------------------------------------------------------------- OSD
  // The macOS HUD: a glyph and a level, centre-bottom, gone after a beat.
  //
  // Two ways in, because the two kinds of change are observable in different
  // ways. Volume is a live PipeWire property, so the shell just watches it and
  // catches every source at once — the function keys, the bar's scroll wheel,
  // the panel slider, pavucontrol, anything. Backlight is a root-owned sysfs
  // file that only changes because something ran brightnessctl, and sysfs does
  // not reliably deliver inotify events for attribute writes, so polling it
  // fast enough to feel instant would mean polling it constantly. The keybind
  // tells us instead, over Quickshell's IPC.
  property string osdKind: ""          // brightness | kbd | volume | mic
  property real   osdValue: 0          // 0..1
  property bool   osdMuted: false

  // Volume ladder: more waves as the level climbs, mute glyph at zero. Omarchy
  // has no glyph ladder to copy here — its audio module picks a glyph by output
  // *device* (speaker / headphones / HDMI), and its 15/30/50/70/85 thresholds
  // drive text labels ("Whisper", "Party mode"), not icons. So the breakpoints
  // are thirds, which is what puts one wave, two waves and three waves each on
  // an equal share of the range. The device glyph still has a home: it titles
  // the audio panel.
  function volumeGlyph(vol, muted) {
    if (muted || vol <= 0.001) return "󰝟"
    if (vol < 1 / 3) return "󰕿"
    if (vol < 2 / 3) return "󰖀"
    return "󰕾"
  }

  function showOsd(kind, value, muted) {
    osdKind  = kind
    osdValue = Math.max(0, Math.min(1, value))
    osdMuted = muted === true
    osdTimer.restart()
  }

  Timer { id: osdTimer; interval: 1600; onTriggered: shell.osdKind = "" }

  IpcHandler {
    target: "osd"
    // Called by ~/.config/hypr/osd.sh, which the function-row binds run.
    // Named `level`, not `show`: `quickshell ipc call osd show ...` collides
    // with the CLI's own `ipc show` subcommand and never reaches the handler.
    function level(kind: string, value: string, muted: string): void {
      shell.showOsd(kind, parseFloat(value) / 100, muted === "1")
    }
  }

  // Volume, watched rather than pushed. The guard exists because binding to a
  // PipeWire property fires once when it first resolves, which would otherwise
  // flash the HUD every time the shell starts.
  property bool osdArmed: false
  Timer { running: true; interval: 2500; onTriggered: shell.osdArmed = true }

  readonly property var osdSink: Pipewire.defaultAudioSink
  readonly property var osdAudio: osdSink ? osdSink.audio : null

  Connections {
    target: shell.osdAudio
    enabled: shell.osdAudio !== null

    function onVolumeChanged() {
      if (!shell.osdArmed || !shell.osdAudio) return
      shell.showOsd("volume", shell.osdAudio.volume, shell.osdAudio.muted)
    }
    function onMutedChanged() {
      if (!shell.osdArmed || !shell.osdAudio) return
      shell.showOsd("volume", shell.osdAudio.volume, shell.osdAudio.muted)
    }
  }

  // Which panel is open, "" for none. A single string instead of a bool per
  // module is what makes them mutually exclusive for free.
  //
  // Quickshell 0.3.1 ships no HyprlandFocusGrab, so there is no click-outside
  // dismissal to hook: clicking the icon again closes it, and opening another
  // panel closes this one. That is the one behavioral divergence from Omarchy,
  // whose shell grabs focus for its popups.
  property string openPanel: ""

  // No ${...} anywhere in here: this is a JS template literal, so a bash
  // brace expansion would be eaten by the QML engine before sh ever saw it.
  readonly property string probeScript: `
    kind=off; strength=0
    w=$(awk 'NR>2 {gsub(":","",$1); print $1, int($3); exit}' /proc/net/wireless 2>/dev/null)
    if [ -n "$w" ]; then
      iface=$(echo "$w" | cut -d' ' -f1); link=$(echo "$w" | cut -d' ' -f2)
      [ "$(cat /sys/class/net/$iface/operstate 2>/dev/null)" = up ] && { kind=wifi; strength=$(( link * 100 / 70 )); }
    fi
    if [ "$kind" = off ]; then
      for d in /sys/class/net/*/; do
        i=$(basename "$d"); [ "$i" = lo ] && continue; [ -d "$d/wireless" ] && continue
        [ "$(cat "$d/operstate" 2>/dev/null)" = up ] && { kind=ethernet; break; }
      done
    fi
    echo "net|$kind|$strength"
    b=-1
    for d in /sys/class/backlight/*/; do
      cur=$(cat "$d/brightness" 2>/dev/null); max=$(cat "$d/max_brightness" 2>/dev/null)
      if [ -n "$cur" ] && [ -n "$max" ] && [ "$max" -gt 0 ]; then b=$(( cur * 100 / max )); break; fi
    done
    echo "backlight|$b"
    command -v brightnessctl >/dev/null 2>&1 && echo "bctl|yes" || echo "bctl|no"
    command -v hyprlock >/dev/null 2>&1 && echo "hyprlock|yes" || echo "hyprlock|no"
    ls /sys/class/bluetooth 2>/dev/null | grep -q . && echo "bt|yes" || echo "bt|no"
    lrd=$XDG_RUNTIME_DIR; [ -n "$lrd" ] || lrd=/tmp
    lpid=$(cat "$lrd/solitude-lid.pid" 2>/dev/null)
    if [ -n "$lpid" ] && kill -0 "$lpid" 2>/dev/null
      then echo "lid|awake"
      else echo "lid|suspend"
    fi
    lp=""
    for c in "$HOME/.local/bin/librepods-ctl" /usr/bin/librepods-ctl; do
      [ -x "$c" ] && { lp=$c; break; }
    done
    [ -n "$lp" ] || lp=$(command -v librepods-ctl 2>/dev/null)
    echo "podsctl|$lp"
    kb=-1
    for d in /sys/class/leds/*kbd_backlight/; do
      cur=$(cat "$d/brightness" 2>/dev/null); max=$(cat "$d/max_brightness" 2>/dev/null)
      if [ -n "$cur" ] && [ -n "$max" ] && [ "$max" -gt 0 ]; then kb=$(( cur * 100 / max )); break; fi
    done
    echo "kbd|$kb"
    # One line per output, printed at availableModes, which hyprctl lists
    # after the current mode, scale and focused lines.
    hyprctl monitors 2>/dev/null | awk '
      /^Monitor / { name=$2 }
      /^[ \t]*[0-9]+x[0-9]+@/ { split($1, a, "@"); split(a[1], b, "x"); w=b[1]; h=b[2]; r=a[2] }
      /^[ \t]*scale:/ { s=$2 }
      /^[ \t]*focused:/ { f=$2 }
      /^[ \t]*availableModes:/ {
        $1 = ""; sub(/^ /, "")
        if (name != "") print "monitor|" name "|" w "|" h "|" s "|" f "|" r "|" $0
        name="" }'
  `


  // Columns, not whitespace: iwctl right-pads a fixed-width table and an SSID
  // may contain spaces. ANSI colour has to come off first.
  // Wi-Fi list. nmcli when NetworkManager is running, iwctl otherwise.
  //
  // This does NOT use Quickshell.Networking for the list, deliberately: its
  // WifiDevice.networks only exposes networks NetworkManager has a saved
  // profile for. With one profile saved that is a one-row list you cannot join
  // anything from, while `nmcli device wifi list` shows every AP in range.
  //
  // "|" as the separator again, so the awk programs need no escapes that a JS
  // template literal would eat.
  // Wi-Fi list and link stats. nmcli when NetworkManager is running, iwctl
  // otherwise.
  //
  // This does NOT use Quickshell.Networking for the list, deliberately: its
  // WifiDevice.networks only exposes networks NetworkManager already has a
  // saved profile for. With one profile saved that is a one-row list you cannot
  // join anything from, while `nmcli device wifi list` shows every AP in range.
  //
  // "|" as the separator, and no ${...} anywhere: this is a JS template literal
  // and a shell brace expansion would be eaten before sh ever saw it.
  readonly property string scanScript: `
    gw=$(ip route show default 2>/dev/null | awk '{print $3; exit}')
    echo "GW|$gw"

    if command -v nmcli >/dev/null 2>&1; then
      dev=$(nmcli -t -f DEVICE,TYPE device | awk -F: '$2 == "wifi" { print $1; exit }')
      echo "IFACE|$dev"
      echo "IP|$(nmcli -t -f IP4.ADDRESS device show "$dev" 2>/dev/null | head -1 | cut -d: -f2 | cut -d/ -f1)"
      nmcli -t -f NAME,TYPE connection show 2>/dev/null | awk -F: '$2 ~ /wireless/ { print "SAVED|" $1 }'
      nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY,FREQ device wifi list 2>/dev/null | awk -F: '
        $2 != "" { print "NET|" ($1 == "*" ? 1 : 0) "|" $2 "|" $3 "|" $4 "|" $5 }'
    else
      dev=$(ls /sys/class/net | while read i; do [ -d /sys/class/net/$i/wireless ] && echo $i && break; done)
      if [ -z "$dev" ]; then echo "IFACE|"; exit 0; fi
      echo "IFACE|$dev"
      echo "IP|$(ip -4 -brief addr show $dev 2>/dev/null | awk '{print $3}' | cut -d/ -f1)"
      iwctl station $dev get-networks 2>/dev/null | sed -r 's/\x1B\[[0-9;]*[mK]//g' | awk '
        NR<=4 { next }
        {
          conn = (substr($0,1,6) ~ />/) ? 1 : 0
          name = substr($0,7,34);  gsub(/^ +| +$/,"",name)
          sec  = substr($0,41,20); gsub(/^ +| +$/,"",sec)
          sig  = substr($0,61);    gsub(/[^*]/,"",sig)
          if (name != "") print "NET|" conn "|" name "|" (length(sig) * 25) "|" sec "|0"
        }'
    fi

    # Throughput the honest way: two counter reads a second apart. Cheap enough
    # at the 8s cadence the panel polls while open, and exact.
    if [ -n "$dev" ]; then
      rx1=$(cat /sys/class/net/$dev/statistics/rx_bytes 2>/dev/null || echo 0)
      tx1=$(cat /sys/class/net/$dev/statistics/tx_bytes 2>/dev/null || echo 0)
      sleep 1
      rx2=$(cat /sys/class/net/$dev/statistics/rx_bytes 2>/dev/null || echo 0)
      tx2=$(cat /sys/class/net/$dev/statistics/tx_bytes 2>/dev/null || echo 0)
      echo "RATE|$((rx2 - rx1))|$((tx2 - tx1))"
      echo "TOTAL|$rx2|$tx2"
    fi

    if [ -n "$gw" ]; then
      out=$(ping -c 2 -W 1 "$gw" 2>/dev/null)
      avg=$(echo "$out" | awk -F/ '/rtt|round-trip/ { printf "%.1f", $5 }')
      loss=$(echo "$out" | awk -F, '/packet loss/ { gsub(/[^0-9]/, "", $3); print $3 }')
      [ -z "$avg" ] && avg=-
      [ -z "$loss" ] && loss=0
      echo "PING|$avg|$loss"
    fi
  `

  Process {
    id: probe
    command: ["sh", "-c", shell.probeScript]
    stdout: StdioCollector {
      onStreamFinished: {
        const mons = []
        for (const line of text.split("\n")) {
          const f = line.trim().split("|")
          switch (f[0]) {
            case "net":
              shell.netKind = f[1]; shell.netStrength = parseInt(f[2]); break
            case "backlight":
              shell.backlight = parseInt(f[1]); break
            case "bctl":
              shell.haveBrightnessctl = f[1] === "yes"; break
            case "hyprlock":
              shell.haveHyprlock = f[1] === "yes"; break
            case "bt":
              shell.btPresent = f[1] === "yes"; break
            case "lid":
              shell.lidAwake = f[1] === "awake"; break
            case "podsctl":
              shell.podsCtl = f[1] || ""; break
            case "kbd":
              shell.kbdBacklight = parseInt(f[1]); break
            case "monitor":
              mons.push({ name: f[1], width: parseInt(f[2]), height: parseInt(f[3]),
                          scale: parseFloat(f[4]), focused: f[5] === "yes",
                          refresh: parseFloat(f[6]) || 0,
                          modes: (f[7] || "").split(" ").filter(m => m) })
              break
          }
        }
        if (mons.length) {
          const cur = mons.find(m => m.focused) || mons[0]
          shell.monName   = cur.name
          shell.monWidth  = cur.width
          shell.monHeight = cur.height
          shell.monScale  = cur.scale
          shell.monitors  = mons
        }
      }
    }
  }

  Timer {
    running: true; repeat: true; interval: 5000; triggeredOnStart: true
    onTriggered: {
      if (!probe.running) probe.running = true
      // A FileView watch survives its file being deleted and recreated, but it
      // cannot attach to a file inside a directory that does not exist yet —
      // and ~/.local/state/librepods is created by the daemon's first start,
      // which on a fresh install is after the bar is already up. Retrying while
      // the daemon looks absent costs one stat every five seconds.
      if (!shell.podsDaemon) podsState.reload()
    }
  }

  // PipeWire hands out node metadata only while something holds the node open.
  // Without this the sink's volume and muted properties never populate.
  PwObjectTracker { objects: [Pipewire.defaultAudioSink] }

  // Live from startup rather than from the first time the panel opens: the bar
  // icon reports the tailnet either way. Defined further down, with its module.
  TailscaleService { id: tailscale }

  // Omarchy's omarchy.tailscale IPC, minus the open/close/toggle verbs the
  // `panel` handler above already covers for every module.
  IpcHandler {
    target: "tailscale"
    function refresh(): string { tailscale.refresh(true);     return "ok" }
    function up(): string      { tailscale.loginOrUp();       return "ok" }
    function down(): string    { tailscale.down();            return "ok" }
    function toggle(): string  { tailscale.toggleTailscale(); return "ok" }
    function status(): string  { return tailscale.statusText }
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      required property var modelData
      screen: modelData

      color: "transparent"
      implicitHeight: shell.barSize
      anchors { top: true; left: true; right: true }

      Island {
        anchors.verticalCenter: parent.verticalCenter
        x: left.x - shell.islandPadding
        contentSpan: left.width
      }

      RowLayout {
        id: left
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: shell.islandEdgeMargin + shell.islandPadding
        spacing: 0

        ArchMenu {}
        Workspaces {}
      }

      Island {
        anchors.verticalCenter: parent.verticalCenter
        anchors.horizontalCenter: parent.horizontalCenter
        contentSpan: center.width
      }

      RowLayout {
        id: center
        anchors.centerIn: parent
        spacing: 0

        Clock {}
      }

      Island {
        anchors.verticalCenter: parent.verticalCenter
        x: right.x - shell.islandPadding
        contentSpan: right.width
      }

      RowLayout {
        id: right
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: shell.islandEdgeMargin + shell.islandPadding
        spacing: 0

        // README order, left to right. Agents is not here — see README.md
        // "Not included".
        Tray {}
        AirPods {}
        Tailscale {}
        Twingate {}
        BluetoothStatus {}
        Network {}
        AudioOut {}
        Brightness {}
        Power {}
      }
    }
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: launcherWin
      required property var modelData
      screen: modelData

      visible: shell.launcherOpen && shell.isActiveScreen(modelData.name)
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      aboveWindows: true
      focusable: true                       // it has to own the keyboard
      anchors { top: true; bottom: true; left: true; right: true }

      property string query: ""
      readonly property var results: {
        const q = query.trim()
        const scored = []
        for (const it of shell.launcherItems) {
          const sc = shell.launcherScore(it.hay, q)
          if (sc > 0) scored.push({ item: it, score: sc })
        }
        scored.sort((a, b) => b.score - a.score || a.item.name.localeCompare(b.item.name))
        return scored.slice(0, 40).map(x => x.item)
      }

      function run(item) {
        if (!item) return
        if (item.act) { shell.launcherOpen = false; shell.archRun(item.act); return }
        item.entry.execute()
        shell.launcherOpen = false
      }

      // Rows appearing or scrolling under a resting pointer also fire hover
      // events, which would steal the selection from the first result. Only
      // follow the pointer once it has moved from where it was last seen.
      property var lastPointer: null
      function hoverRow(area, index) {
        const p = area.mapToItem(null, area.mouseX, area.mouseY)
        const moved = lastPointer !== null
          && (Math.abs(p.x - lastPointer.x) >= 1 || Math.abs(p.y - lastPointer.y) >= 1)
        if (lastPointer === null || moved) lastPointer = { x: p.x, y: p.y }
        if (moved) list.currentIndex = index
      }

      // Reset on every open, so it never reappears holding a stale query.
      onVisibleChanged: {
        if (visible) {
          lastPointer = null
          query = ""
          list.currentIndex = 0
          input.forceActiveFocus()
        }
      }

      // Dim, and a click anywhere outside the box closes. With no focus-grab
      // in Quickshell 0.3.1 this and Escape are the way out.
      Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35)
        MouseArea { anchors.fill: parent; onClicked: shell.launcherOpen = false }
      }

      Rectangle {
        id: box
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(parent.height * 0.16)
        width: Math.min(560, parent.width - 80)
        // Whole rows only: a partial row at the bottom reads as a rendering
        // fault rather than a scroll hint. So the row strip is sized as an exact
        // multiple of rowHeight and the box is derived from it — not the other
        // way round, which is how a 16px shortfall put half a row on screen.
        // 34 matches the menu's row rhythm (fontSize + 14) plus the second line.
        readonly property int rowHeight: 34
        readonly property int maxRows: Math.floor(320 / rowHeight)
        readonly property int listPad: 8
        // A query that matches nothing says so. Collapsing to a bare input
        // looks like the launcher broke.
        readonly property bool empty:
          launcherWin.results.length === 0 && launcherWin.query.trim() !== ""
        readonly property int listArea: empty
          ? 26
          : Math.min(launcherWin.results.length, maxRows) * rowHeight
        height: 14 + header.height + listPad + listArea + listPad
        radius: shell.islandRadius
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0.0; color: shell.borderStart }
          GradientStop { position: 1.0; color: shell.borderEnd }
        }

        Rectangle {
          anchors.fill: parent
          anchors.margins: shell.islandBorderWidth
          radius: parent.radius - shell.islandBorderWidth
          color: Qt.rgba(shell.background.r, shell.background.g,
                         shell.background.b, shell.islandAlpha)

          RowLayout {
            id: header
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 14
            height: 30
            spacing: 8

            Text {
              // md-magnify. The chevron this replaced read as a shell prompt,
              // which collided with the menu's chevron meaning "descend".
              text: "󰍉"
              font.family: shell.fontFamily
              font.pixelSize: shell.iconSize
              color: shell.accent
              verticalAlignment: Text.AlignVCenter
              renderType: Text.NativeRendering
            }

            TextInput {
              id: input
              Layout.fillWidth: true
              text: launcherWin.query
              onTextChanged: {
                launcherWin.query = text
                list.currentIndex = 0
              }
              leftPadding: 3
              font.family: shell.fontFamily
              font.pixelSize: shell.fontSize + 2
              color: shell.foreground
              selectionColor: shell.selection
              selectedTextColor: shell.foreground
              clip: true
              focus: true
              cursorDelegate: Rectangle {
                width: 2
                color: shell.foreground
                // A steady block reads as frozen; this is the terminal's blink.
                SequentialAnimation on opacity {
                  loops: Animation.Infinite
                  NumberAnimation { to: 0; duration: 500 }
                  NumberAnimation { to: 1; duration: 500 }
                }
              }

              Keys.onEscapePressed: shell.launcherOpen = false
              Keys.onDownPressed: list.currentIndex =
                Math.min(list.currentIndex + 1, launcherWin.results.length - 1)
              Keys.onUpPressed: list.currentIndex = Math.max(list.currentIndex - 1, 0)
              Keys.onReturnPressed: launcherWin.run(launcherWin.results[list.currentIndex])
              Keys.onEnterPressed: launcherWin.run(launcherWin.results[list.currentIndex])

              Text {
                anchors.fill: parent
                anchors.leftMargin: 3
                visible: input.text.length === 0
                text: "Search applications"
                font: input.font
                color: shell.muted
                verticalAlignment: Text.AlignVCenter
                renderType: Text.NativeRendering
              }
            }

            // Only while there is a query. A standing count of every
            // .desktop file on the machine is noise, not information.
            Text {
              visible: launcherWin.query.trim() !== ""
              text: launcherWin.results.length
              font.family: shell.fontFamily
              font.pixelSize: shell.fontCaption
              color: shell.muted
              renderType: Text.NativeRendering
            }
          }

          Rectangle {
            anchors.top: header.bottom
            anchors.topMargin: 6
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            height: 1
            color: shell.selection
            visible: launcherWin.results.length > 0 || box.empty
          }

          // PanelEmpty's voice, without the Layout attachments it carries for
          // use inside a ColumnLayout.
          Text {
            anchors.top: header.bottom
            anchors.topMargin: 14
            anchors.left: parent.left
            anchors.leftMargin: 22
            visible: box.empty
            text: "No matches"
            font.family: shell.fontFamily
            font.pixelSize: shell.fontBodySmall
            color: Qt.darker(shell.foreground, 1.5)
            renderType: Text.NativeRendering
          }

          ListView {
            id: list
            anchors.top: header.bottom
            anchors.topMargin: box.listPad
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            // Explicit, not anchored to the box bottom: the box takes its height
            // from this, so anchoring both ends would be circular.
            height: box.listArea
            clip: true
            model: launcherWin.results
            currentIndex: 0
            highlightMoveDuration: 90
            keyNavigationWraps: false

            delegate: Rectangle {
              id: lrow
              required property var modelData
              required property int index

              readonly property bool current: index === list.currentIndex

              width: list.width
              height: box.rowHeight
              radius: 5
              color: current ? shell.selection : "transparent"

              RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 6
                anchors.rightMargin: 6
                spacing: 10

                // Fixed-width slot, always. Half these entries have no icon
                // in the current theme (Avahi, Dolphin), and letting the slot
                // collapse would step their text left out of the column.
                Item {
                  Layout.preferredWidth: 22
                  Layout.preferredHeight: 22
                  Layout.alignment: Qt.AlignVCenter

                  // App icons are the one thing in this shell whose palette it
                  // does not own, and a wall of vendor colour is most of what
                  // made this list read as a generic dmenu beside the
                  // monochrome menus. They go through a desaturating layer, and
                  // only the active row gets its colour back — the same "hue
                  // only where it is earned" rule that keeps the bar grey until
                  // the battery is low.
                  IconImage {
                    id: rowIcon
                    anchors.fill: parent
                    source: lrow.modelData.entry.icon
                      ? Quickshell.iconPath(lrow.modelData.entry.icon, true) : ""
                    visible: status === Image.Ready
                    // layer.enabled, not MultiEffect wrapping the item: the
                    // layer works on any item, where MultiEffect's source has
                    // to be a texture provider and IconImage is not one.
                    layer.enabled: true
                    layer.effect: MultiEffect {
                      saturation: lrow.current ?  0.0 : -1.0
                      brightness: lrow.current ?  0.0 : -0.10
                      Behavior on saturation { NumberAnimation { duration: 130 } }
                      Behavior on brightness { NumberAnimation { duration: 130 } }
                    }
                  }

                  Text {
                    anchors.centerIn: parent
                    visible: !rowIcon.visible
                    // U+F08C6 mdi-application. Not U+F0B0C, which is
                    // alpha-e-box and draws a literal letter E in a box.
                    // Built-in rows bring their own glyph.
                    text: lrow.modelData.g || "󰣆"
                    font.family: shell.fontFamily
                    font.pixelSize: shell.iconSize
                    // ArchRow's glyph column exactly: accent at rest, full
                    // foreground on the row that is about to run.
                    color: lrow.current ? shell.foreground : shell.accent
                    renderType: Text.NativeRendering
                  }
                }

                ColumnLayout {
                  Layout.fillWidth: true
                  spacing: 0
                  Text {
                    Layout.fillWidth: true
                    text: lrow.modelData.name
                    elide: Text.ElideRight
                    font.family: shell.fontFamily
                    font.pixelSize: shell.fontBody
                    color: shell.foreground
                    renderType: Text.NativeRendering
                  }
                  Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: lrow.modelData.sub
                    elide: Text.ElideRight
                    font.family: shell.fontFamily
                    font.pixelSize: shell.fontCaption
                    color: shell.muted
                    renderType: Text.NativeRendering
                  }
                }

                // What Return will do, on the row it will do it to. The menu
                // marks a descent with a chevron; this marks a launch.
                Text {
                  visible: lrow.current
                  text: "󰌑"
                  font.family: shell.fontFamily
                  font.pixelSize: shell.iconSize
                  color: shell.accent
                  verticalAlignment: Text.AlignVCenter
                  renderType: Text.NativeRendering
                }
              }

              MouseArea {
                id: lrowMouse
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: launcherWin.run(lrow.modelData)
                onEntered: launcherWin.hoverRow(lrowMouse, lrow.index)
                onPositionChanged: launcherWin.hoverRow(lrowMouse, lrow.index)
                hoverEnabled: true
              }
            }
          }
        }
      }
    }
  }

  // Wallpaper picker. The launcher's frame — dim, bordered island, Escape or a
  // click outside to leave — around a grid of the backgrounds folder. Arrows,
  // h/j/k/l, g/G (first/last) or hover move the selection, Enter or a click applies; the image on screen
  // wears the bright ring, the selection the dim one.
  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: wallWin
      required property var modelData
      screen: modelData

      visible: shell.wallOpen && shell.isActiveScreen(modelData.name)
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      aboveWindows: true
      focusable: true
      anchors { top: true; bottom: true; left: true; right: true }

      function apply(i) {
        if (i < 0 || i >= wallModel.count) return
        shell.setWallpaper(wallModel.get(i, "filePath"))
        shell.wallOpen = false
      }

      // Same guard as the launcher's hoverRow: a tile appearing or scrolling
      // under a resting pointer must not take the selection.
      property var lastPointer: null
      function hoverTile(area, index) {
        const p = area.mapToItem(null, area.mouseX, area.mouseY)
        const moved = lastPointer !== null
          && (Math.abs(p.x - lastPointer.x) >= 1 || Math.abs(p.y - lastPointer.y) >= 1)
        if (lastPointer === null || moved) lastPointer = { x: p.x, y: p.y }
        if (moved) grid.currentIndex = index
      }

      // Opens on the image already showing, so Enter straight away is a no-op.
      onVisibleChanged: {
        if (!visible) return
        lastPointer = null
        let i = 0
        for (let k = 0; k < wallModel.count; k++)
          if (shell.wallIsCurrent(wallModel.get(k, "fileName"))) i = k
        grid.currentIndex = i
        grid.forceActiveFocus()
      }

      Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.35)
        MouseArea { anchors.fill: parent; onClicked: shell.wallOpen = false }
      }

      Rectangle {
        id: wbox
        anchors.centerIn: parent
        // Thumbnails are 16:10, the panel's own shape, so each reads as a
        // miniature of the desktop rather than a crop of it.
        readonly property int cols: Math.max(1, Math.min(3, wallModel.count))
        readonly property int rows: Math.max(1, Math.min(3, Math.ceil(wallModel.count / cols)))
        readonly property int cellW: 212
        readonly property int cellH: 125 + 12 + 24
        width: cols * cellW + 2 * 14
        height: 14 + 30 + 8 + rows * cellH + 8
        radius: shell.islandRadius
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0.0; color: shell.borderStart }
          GradientStop { position: 1.0; color: shell.borderEnd }
        }

        // Swallows clicks on the frame, which would otherwise fall through to
        // the dim layer and close the picker.
        MouseArea { anchors.fill: parent }

        Rectangle {
          anchors.fill: parent
          anchors.margins: shell.islandBorderWidth
          radius: parent.radius - shell.islandBorderWidth
          color: Qt.rgba(shell.background.r, shell.background.g,
                         shell.background.b, shell.islandAlpha)

          RowLayout {
            id: wheader
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 14
            height: 30
            spacing: 8

            Text {
              text: "󰸉"                     // md-wallpaper
              font.family: shell.fontFamily
              font.pixelSize: shell.iconSize
              color: shell.accent
              verticalAlignment: Text.AlignVCenter
              renderType: Text.NativeRendering
            }

            Text {
              Layout.fillWidth: true
              text: "Wallpaper"
              font.family: shell.fontFamily
              font.pixelSize: shell.fontSize + 2
              color: shell.foreground
              verticalAlignment: Text.AlignVCenter
              renderType: Text.NativeRendering
            }

            Text {
              text: "hjkl move  ↵ apply  esc/q close"
              font.family: shell.fontFamily
              font.pixelSize: shell.fontSize
              color: shell.muted
              verticalAlignment: Text.AlignVCenter
              renderType: Text.NativeRendering
            }
          }

          Text {
            anchors.centerIn: grid
            visible: wallModel.count === 0
            text: "No images in ~/Pictures/wallpapers"
            font.family: shell.fontFamily
            font.pixelSize: shell.fontSize
            color: shell.accent
            renderType: Text.NativeRendering
          }

          GridView {
            id: grid
            anchors.top: wheader.bottom
            anchors.topMargin: 8
            anchors.horizontalCenter: parent.horizontalCenter
            width: wbox.cols * wbox.cellW
            height: wbox.rows * wbox.cellH
            cellWidth: wbox.cellW
            cellHeight: wbox.cellH
            clip: true
            model: wallModel
            focus: true
            highlightFollowsCurrentItem: false

            Keys.onEscapePressed: shell.wallOpen = false
            Keys.onPressed: event => {
              switch (event.text) {
                case "q": case "Q": shell.wallOpen = false; break
                case "h": grid.moveCurrentIndexLeft();  break
                case "j": grid.moveCurrentIndexDown();  break
                case "k": grid.moveCurrentIndexUp();    break
                case "l": grid.moveCurrentIndexRight(); break
                case "g": if (grid.count > 0) grid.currentIndex = 0; break
                case "G": grid.currentIndex = grid.count - 1; break
                default: return
              }
              event.accepted = true
              if (shell.wallOpen) grid.positionViewAtIndex(grid.currentIndex, GridView.Contain)
            }
            Keys.onReturnPressed: wallWin.apply(currentIndex)
            Keys.onEnterPressed: wallWin.apply(currentIndex)

            delegate: Item {
              id: wcell
              required property int index
              required property string fileName
              required property string fileBaseName
              required property url fileUrl

              readonly property bool current: shell.wallIsCurrent(fileName)
              readonly property bool selected: GridView.isCurrentItem

              width: grid.cellWidth
              height: grid.cellHeight

              Rectangle {
                id: ring
                x: 6; y: 6
                width: parent.width - 12
                height: Math.round(width * 10 / 16)
                radius: 6
                color: "transparent"
                border.width: 2
                border.color: wcell.current ? shell.foreground
                            : wcell.selected ? shell.accent : "transparent"

                Image {
                  anchors.fill: parent
                  anchors.margins: 4
                  source: wcell.fileUrl
                  // Decoded at thumbnail size: five full-resolution JPEGs are
                  // tens of megabytes of texture for a 200px tile.
                  sourceSize.width: 400
                  fillMode: Image.PreserveAspectCrop
                  asynchronous: true
                  smooth: true
                  opacity: wcell.current || wcell.selected ? 1 : 0.7
                }
              }

              Text {
                anchors.top: ring.bottom
                anchors.topMargin: 4
                anchors.horizontalCenter: ring.horizontalCenter
                width: ring.width
                horizontalAlignment: Text.AlignHCenter
                // "1-on-pole" reads as "on pole": the number only fixes order.
                text: wcell.fileBaseName.replace(/^\d+-/, "").replace(/[-_]/g, " ")
                elide: Text.ElideRight
                font.family: shell.fontFamily
                font.pixelSize: shell.fontSize
                color: wcell.current || wcell.selected ? shell.foreground : shell.accent
                renderType: Text.NativeRendering
              }

              MouseArea {
                id: wcellMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onEntered: wallWin.hoverTile(wcellMouse, wcell.index)
                onPositionChanged: wallWin.hoverTile(wcellMouse, wcell.index)
                onClicked: wallWin.apply(wcell.index)
              }
            }
          }
        }
      }
    }
  }

  // The HUD itself. Separate Variants from the bar: different anchor, and it
  // must not reserve space or swallow clicks.
  Variants {
    model: Quickshell.screens

    PanelWindow {
      required property var modelData
      screen: modelData

      visible: shell.osdKind !== ""
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore   // never reserve screen space
      aboveWindows: true
      focusable: false
      mask: Region {}                       // click-through: no input at all
      anchors { bottom: true; left: true; right: true }
      implicitHeight: 210

      Rectangle {
        id: hud
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 40
        width: 132
        height: 132
        radius: 20
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0.0; color: shell.borderStart }
          GradientStop { position: 1.0; color: shell.borderEnd }
        }

        opacity: shell.osdKind !== "" ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 120 } }

        Rectangle {
          anchors.fill: parent
          anchors.margins: shell.islandBorderWidth
          radius: parent.radius - shell.islandBorderWidth
          color: Qt.rgba(shell.background.r, shell.background.g,
                         shell.background.b, shell.islandAlpha)

          ColumnLayout {
            anchors.centerIn: parent
            width: parent.width - 36
            spacing: 14

            Text {
              Layout.alignment: Qt.AlignHCenter
              text: {
                switch (shell.osdKind) {
                  case "brightness": return "󰃠"
                  case "kbd":        return "󰌌"
                  case "mic":        return shell.osdMuted ? "󰍭" : "󰍬"
                  default:           return shell.volumeGlyph(shell.osdValue, shell.osdMuted)
                }
              }
              font.family: shell.fontFamily
              font.pixelSize: 42
              color: shell.osdMuted ? shell.muted : shell.foreground
              renderType: Text.NativeRendering
            }

            // Same trough and fill as the panel sliders, so the HUD reads as
            // part of the same set rather than a separate widget.
            Rectangle {
              Layout.fillWidth: true
              implicitHeight: 4
              radius: 2
              color: shell.selection

              Rectangle {
                width: parent.width * (shell.osdMuted ? 0 : shell.osdValue)
                height: parent.height
                radius: 2
                color: shell.foreground
                Behavior on width { NumberAnimation { duration: 90 } }
              }
            }

            Text {
              Layout.alignment: Qt.AlignHCenter
              text: shell.osdMuted ? "muted" : Math.round(shell.osdValue * 100) + "%"
              font.family: shell.fontFamily
              font.pixelSize: shell.fontSize - 1
              color: shell.muted
              renderType: Text.NativeRendering
            }
          }
        }
      }
    }
  }

  // A rounded slab behind one section. The cross axis is always the full
  // island thickness so all three read as the same height whatever they
  // hold; an empty section reports a zero span and the slab disappears.
  //
  // Qt has no gradient border, so this is two stacked rounded rectangles:
  // the outer one is the stroke, the inner one insets by the stroke width.
  // --------------------------------------------------------------- polkit
  // The shell is the session's polkit agent, so pkexec and every other
  // privileged request (the Twingate and Tailscale panels, apt frontends,
  // systemctl) asks for the password in this palette instead of in a KDE
  // dialog themed by whatever Qt style happens to be set. polkit-kde is no
  // longer started from Startup_Apps: only one agent can register per session.
  //
  // With the shell down there is no agent, and pkexec refuses outright.
  PolkitAgent { id: polkit }

  readonly property var polkitFlow: polkit.flow

  // A prompt takes the keyboard, so nothing else may hold a grab under it.
  onPolkitFlowChanged: if (polkitFlow) {
    openPanel = ""
    launcherOpen = false
    wallOpen = false
    activeScreen = focusedScreen()
  }

  Variants {
    model: Quickshell.screens

    PanelWindow {
      id: authWin
      required property var modelData
      screen: modelData

      readonly property var flow: shell.polkitFlow
      visible: !!flow && !flow.isCompleted && shell.isActiveScreen(modelData.name)
      color: "transparent"
      exclusionMode: ExclusionMode.Ignore
      aboveWindows: true
      focusable: true
      WlrLayershell.layer: WlrLayer.Overlay
      WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
      anchors { top: true; bottom: true; left: true; right: true }

      function submit() {
        if (!flow || !flow.isResponseRequired) return
        flow.submit(pass.text)
        pass.text = ""
      }
      function cancel() { if (flow) flow.cancelAuthenticationRequest() }

      onVisibleChanged: if (visible) { pass.text = ""; pass.forceActiveFocus() }

      // A failed attempt restarts the conversation with a fresh prompt; take
      // the keyboard back for it rather than leaving the field dead.
      Connections {
        target: authWin.flow
        function onIsResponseRequiredChanged() {
          if (authWin.flow && authWin.flow.isResponseRequired) pass.forceActiveFocus()
        }
      }

      // Same dim the launcher uses. Clicking outside does not cancel: a stray
      // click should not throw away a request something is waiting on.
      Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.45)
      }

      Rectangle {
        id: authBox
        anchors.centerIn: parent
        width: Math.min(420, parent.width - 80)
        height: authCol.implicitHeight + 40
        radius: shell.islandRadius
        gradient: Gradient {
          orientation: Gradient.Horizontal
          GradientStop { position: 0.0; color: shell.borderStart }
          GradientStop { position: 1.0; color: shell.borderEnd }
        }

        Rectangle {
          anchors.fill: parent
          anchors.margins: shell.islandBorderWidth
          radius: parent.radius - shell.islandBorderWidth
          color: shell.background
        }

        ColumnLayout {
          id: authCol
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: 20
          spacing: 14

          PanelHero {
            glyph: "󰦝"
            title: "Authentication required"
            status: {
              const id = authWin.flow ? authWin.flow.selectedIdentity : null
              return id ? "as " + (id.displayName || id.name) : ""
            }
          }

          PanelSeparator {}

          // polkit's own sentence for the action, e.g. "Authentication is
          // needed to run `/usr/bin/systemctl' as the super user".
          Text {
            Layout.fillWidth: true
            text: authWin.flow ? authWin.flow.message : ""
            wrapMode: Text.WordWrap
            font.family: shell.fontFamily
            font.pixelSize: shell.fontBodySmall
            color: shell.foreground
            lineHeight: 1.2
            renderType: Text.NativeRendering
          }

          Rectangle {
            Layout.fillWidth: true
            implicitHeight: 32
            radius: 5
            color: Qt.rgba(0, 0, 0, 0.25)
            border.width: 1
            border.color: pass.activeFocus ? shell.accent : shell.selection
            opacity: authWin.flow && authWin.flow.isResponseRequired ? 1 : 0.5

            Text {
              id: passGlyph
              anchors.left: parent.left
              anchors.leftMargin: 10
              anchors.verticalCenter: parent.verticalCenter
              text: "󰌾"
              font.family: shell.fontFamily
              font.pixelSize: shell.fontBody
              color: shell.accent
              renderType: Text.NativeRendering
            }

            TextInput {
              id: pass
              anchors.left: passGlyph.right
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.bottom: parent.bottom
              anchors.leftMargin: 8
              anchors.rightMargin: 10
              verticalAlignment: TextInput.AlignVCenter
              enabled: !!authWin.flow && authWin.flow.isResponseRequired
              echoMode: authWin.flow && authWin.flow.responseVisible
                ? TextInput.Normal : TextInput.Password
              passwordCharacter: "•"
              font.family: shell.fontFamily
              font.pixelSize: shell.fontBody
              color: shell.foreground
              selectionColor: shell.selection
              selectedTextColor: shell.foreground
              clip: true
              focus: true

              Keys.onReturnPressed: authWin.submit()
              Keys.onEnterPressed:  authWin.submit()
              Keys.onEscapePressed: authWin.cancel()

              Text {
                anchors.fill: parent
                visible: pass.text.length === 0
                text: {
                  const p = authWin.flow ? authWin.flow.inputPrompt.trim() : ""
                  return p.replace(/:$/, "") || "Password"
                }
                font: pass.font
                color: Qt.darker(shell.foreground, 1.6)
                verticalAlignment: Text.AlignVCenter
                renderType: Text.NativeRendering
              }
            }
          }

          // `urgent` only for a real failure, the theme's one use of the hue.
          Text {
            Layout.fillWidth: true
            readonly property var f: authWin.flow
            visible: text !== ""
            text: !f ? ""
              : f.supplementaryMessage !== "" ? f.supplementaryMessage
              : f.failed ? "Wrong password. Try again."
              : ""
            wrapMode: Text.WordWrap
            font.family: shell.fontFamily
            font.pixelSize: shell.fontBodySmall
            color: f && (f.failed || f.supplementaryIsError) ? shell.urgent : shell.muted
            renderType: Text.NativeRendering
          }

          RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Text {
              Layout.fillWidth: true
              text: "↵ authenticate  esc cancel"
              font.family: shell.fontFamily
              font.pixelSize: shell.fontCaption
              color: shell.muted
              renderType: Text.NativeRendering
            }
            PanelChip {
              text: "Cancel"
              onClicked: authWin.cancel()
            }
            PanelChip {
              text: "Authenticate"
              active: true
              onClicked: authWin.submit()
            }
          }
        }
      }
    }
  }

  component Island: Rectangle {
    property real contentSpan: 0

    z: -1
    visible: contentSpan > 0
    radius: shell.islandRadius
    width: Math.ceil(contentSpan) + shell.islandPadding * 2
    height: shell.barSize - shell.islandInset * 2

    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0.0; color: shell.borderStart }
      GradientStop { position: 1.0; color: shell.borderEnd }
    }

    Rectangle {
      anchors.fill: parent
      anchors.margins: shell.islandBorderWidth
      radius: parent.radius - shell.islandBorderWidth
      color: Qt.rgba(shell.background.r, shell.background.g,
                     shell.background.b, shell.islandAlpha)
    }
  }

  // One menu row: glyph, label, then either a dim hint or the chevron that says
  // this row descends. PanelRow is the same idea for the Wi-Fi list, but it has
  // no glyph column and no danger state, and widening it would complicate three
  // panels to serve one.
  component ArchRow: Rectangle {
    id: arow
    property string glyph: ""
    property string label: ""
    property string hint: ""
    property bool descends: false
    property bool danger: false
    signal picked()

    Layout.fillWidth: true
    implicitHeight: shell.fontSize + 14
    radius: 5
    color: arowHover.hovered ? shell.selection : "transparent"

    HoverHandler { id: arowHover }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: 6
      anchors.rightMargin: 6
      spacing: 10

      Text {
        Layout.preferredWidth: shell.iconSize + 4
        text: arow.glyph
        font.family: shell.fontFamily
        font.pixelSize: shell.iconSize
        // Hue only where it is earned: the three rows that end a session go
        // urgent under the pointer, and nothing else in the menu has colour.
        color: arow.danger && arowHover.hovered ? shell.urgent
             : arowHover.hovered ? shell.foreground : shell.accent
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        renderType: Text.NativeRendering
      }

      Text {
        Layout.fillWidth: true
        text: arow.label
        elide: Text.ElideRight
        font.family: shell.fontFamily
        font.pixelSize: shell.fontBody
        color: arow.danger && arowHover.hovered ? shell.urgent : shell.foreground
        renderType: Text.NativeRendering
      }

      Text {
        visible: arow.hint.length > 0 && !arow.descends
        text: arow.hint
        font.family: shell.fontFamily
        font.pixelSize: shell.fontCaption
        color: shell.muted
        renderType: Text.NativeRendering
      }

      Text {
        visible: arow.descends
        text: "󰅂"
        font.family: shell.fontFamily
        font.pixelSize: shell.iconSize
        color: arowHover.hovered ? shell.foreground : shell.muted
        verticalAlignment: Text.AlignVCenter
        renderType: Text.NativeRendering
      }
    }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: arow.picked()
    }
  }

  // U+F31B nf-linux-ubuntu, scaled 1.03x to sit at the same optical height as
  // the Arch mark it replaces in hypr-setup.
  component ArchMenu: Text {
    id: archMod

    Layout.preferredWidth: implicitWidth + 15
    Layout.preferredHeight: shell.barSize
    text: ""
    font.family: shell.fontFamily
    font.pixelSize: shell.fontSize * 1.03
    color: shell.foreground
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: shell.togglePanel("arch", archMod)
    }

    PopupWindow {
      id: archPop
      visible: shell.openPanel === "arch" && shell.onActiveScreen(archMod)
      grabFocus: true                       // dismiss on any outside click
      onClosed: {
        shell.notePanelClosed()
        shell.archPage = "root"             // never reopens mid-descent
      }
      color: "transparent"
      implicitWidth: 260
      implicitHeight: archCol.implicitHeight + 34
      anchor.item: archMod
      anchor.edges: Edges.Bottom
      anchor.gravity: Edges.Bottom

      readonly property var page: shell.archPages[shell.archPage]
      readonly property var rows:
        (page ? page.items : []).filter(r => r.when !== false)

      PanelFrame {}

      ColumnLayout {
        id: archCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 20
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 6

        // The heading doubles as the way back. At root it is only a title; one
        // level down it grows a chevron and the whole strip becomes the button,
        // which is a much larger target than the glyph alone.
        Item {
          Layout.fillWidth: true
          implicitHeight: shell.fontHeading + 6

          Text {
            id: archBackGlyph
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            visible: shell.archPage !== "root"
            text: "󰅁"
            font.family: shell.fontFamily
            font.pixelSize: shell.iconSize
            color: archHeadHover.hovered ? shell.foreground : shell.accent
            renderType: Text.NativeRendering
          }

          Text {
            anchors.left: archBackGlyph.visible ? archBackGlyph.right : parent.left
            anchors.leftMargin: archBackGlyph.visible ? 6 : 0
            anchors.verticalCenter: parent.verticalCenter
            text: archPop.page ? archPop.page.title : ""
            font.family: shell.fontFamily
            font.pixelSize: shell.fontHeading
            font.bold: true
            color: shell.foreground
            renderType: Text.NativeRendering
          }

          HoverHandler { id: archHeadHover; enabled: shell.archPage !== "root" }

          MouseArea {
            anchors.fill: parent
            enabled: shell.archPage !== "root"
            cursorShape: Qt.PointingHandCursor
            onClicked: shell.archBack()
          }
        }

        PanelSeparator {}

        Repeater {
          model: archPop.rows

          ArchRow {
            required property var modelData

            glyph: modelData.g
            label: modelData.label
            hint: modelData.sub || ""
            descends: modelData.page !== undefined
            danger: modelData.danger === true
            onPicked: modelData.page !== undefined
              ? shell.archDescend(modelData.page)
              : shell.archRun(modelData.act)
          }
        }
      }
    }
  }

  // 1-5 always shown, 6-10 only once they exist. Focused collapses to a dot
  // (U+F14FB); an empty workspace sits at half opacity.
  component Workspaces: RowLayout {
    spacing: 1

    Repeater {
      model: {
        var ids = [1, 2, 3, 4, 5]
        for (const w of Hyprland.workspaces.values)
          if (w.id > 5 && w.id <= 10) ids.push(w.id)
        return ids.sort((a, b) => a - b)
      }

      Text {
        required property int modelData
        readonly property var ws: Hyprland.workspaces.values.find(w => w.id === modelData) ?? null
        readonly property bool focused: Hyprland.focusedWorkspace?.id === modelData

        Layout.preferredWidth: 20
        Layout.preferredHeight: shell.barSize
        text: focused ? "󱓻" : (modelData === 10 ? "0" : String(modelData))
        opacity: focused || (ws?.toplevels.values.length ?? 0) > 0 ? 1 : 0.5
        font.family: shell.fontFamily
        font.pixelSize: shell.fontSize
        color: shell.foreground
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        renderType: Text.NativeRendering

        MouseArea {
          anchors.fill: parent
          cursorShape: Qt.PointingHandCursor
          onClicked: Hyprland.dispatch("hl.dsp.focus({ workspace = " + modelData + " })")
        }
      }
    }
  }

  // Left-click swaps to the long form. The bar's horizontal center is pinned
  // to this module, so everything else in the center flanks it.
  component Clock: Text {
    property bool alt: false

    Layout.preferredHeight: shell.barSize
    Layout.leftMargin: 6
    Layout.rightMargin: 6
    text: Qt.formatDateTime(clockTick.date,
      alt ? "d MMMM 'W'ww yyyy" : "dddd HH:mm")
    font.family: shell.fontFamily
    font.pixelSize: shell.fontSize
    color: shell.foreground
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering

    SystemClock { id: clockTick; precision: SystemClock.Minutes }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: parent.alt = !parent.alt
    }
  }


  // ==========================================================================
  // Right section. Glyph vocabulary is README.md's; ladders, thresholds and
  // button bindings are Omarchy's (shell/plugins/panels/*/Model.js, quattro),
  // so the two bars pick the same glyph for the same state.
  //
  // Every module is one glyph plus a panel hung under it. Left click opens the
  // panel, and the extra buttons Omarchy binds still work: right = mute /
  // toggle radio / toggle percentage, scroll = volume.
  // ==========================================================================

  // ------------------------------------------------------------ panel chrome
  // The same two-rectangle trick as Island: outer is the gradient stroke, inner
  // insets by the stroke width. Panels share the bar's edge on purpose.
  //
  // It is also every panel's way out by keyboard: Escape or q closes. The
  // popups grab focus, so the keys land here unless something inside has
  // taken them first — a text field keeps its q, and the Tailscale panel owns
  // its keyboard outright and repeats the rule itself.
  component PanelFrame: Rectangle {
    anchors.fill: parent
    anchors.topMargin: 6                     // float clear of the bar strip
    focus: true
    Keys.onPressed: event => {
      if (event.key === Qt.Key_Escape || event.text.toLowerCase() === "q") {
        shell.openPanel = ""
        event.accepted = true
      }
    }
    radius: shell.islandRadius
    gradient: Gradient {
      orientation: Gradient.Horizontal
      GradientStop { position: 0.0; color: shell.borderStart }
      GradientStop { position: 1.0; color: shell.borderEnd }
    }
    Rectangle {
      anchors.fill: parent
      anchors.margins: shell.islandBorderWidth
      radius: parent.radius - shell.islandBorderWidth
      color: Qt.rgba(shell.background.r, shell.background.g,
                     shell.background.b, shell.islandAlpha)
    }
  }

  component PanelTitle: Text {
    Layout.fillWidth: true
    font.family: shell.fontFamily
    font.pixelSize: shell.fontSize
    font.bold: true
    color: shell.foreground
    renderType: Text.NativeRendering
  }

  component PanelLabel: Text {
    Layout.fillWidth: true
    font.family: shell.fontFamily
    font.pixelSize: shell.fontSize - 1
    color: shell.muted
    renderType: Text.NativeRendering
  }

  // label on the left, value hard right — the whole panel reads as a table.
  component PanelKV: RowLayout {
    id: kv
    property string key: ""
    property string value: ""
    Layout.fillWidth: true
    spacing: 8
    Text {
      text: kv.key
      font.family: shell.fontFamily
      font.pixelSize: shell.fontSize - 1
      color: shell.muted
      renderType: Text.NativeRendering
    }
    Item { Layout.fillWidth: true }
    Text {
      text: kv.value
      font.family: shell.fontFamily
      font.pixelSize: shell.fontSize - 1
      color: shell.foreground
      renderType: Text.NativeRendering
    }
  }

  // Hero block: big glyph, then a bold title over a dim letter-spaced status
  // line, then whatever control the panel puts on the right. Omarchy's layout,
  // 14px between the glyph and the labels.
  component PanelHero: Item {
    id: hero
    property string glyph: ""
    property string title: ""
    property string status: ""
    property bool dimmed: false
    // Lets a panel cross-fade the status line without reaching inside. Only the
    // Tailscale panel does, to rotate its patter.
    property real statusOpacity: 1
    // A drawn mark instead of the glyph, for a device the font cannot spell.
    // Null everywhere but the AirPods panel, which draws Apple's outlines.
    property Component mark: null

    Layout.fillWidth: true
    implicitHeight: Math.max(heroMark.implicitHeight, heroLabels.implicitHeight)

    Item {
      id: heroMark
      anchors.left: parent.left
      anchors.verticalCenter: parent.verticalCenter
      implicitWidth: hero.mark ? heroMarkLoader.implicitWidth : heroGlyph.implicitWidth
      implicitHeight: hero.mark ? heroMarkLoader.implicitHeight : heroGlyph.implicitHeight
      width: implicitWidth
      height: implicitHeight
      opacity: hero.dimmed ? 0.5 : 1

      Text {
        id: heroGlyph
        anchors.centerIn: parent
        visible: !hero.mark
        text: hero.glyph
        font.family: shell.fontFamily
        font.pixelSize: shell.fontDisplay
        color: shell.foreground
        renderType: Text.NativeRendering
      }

      Loader {
        id: heroMarkLoader
        anchors.centerIn: parent
        active: !!hero.mark
        sourceComponent: hero.mark
      }
    }

    ColumnLayout {
      id: heroLabels
      anchors.left: heroMark.right
      anchors.leftMargin: 14
      anchors.verticalCenter: parent.verticalCenter
      spacing: 2

      Text {
        text: hero.title
        font.family: shell.fontFamily
        font.pixelSize: shell.fontTitle
        font.bold: true
        color: shell.foreground
        renderType: Text.NativeRendering
      }
      Text {
        visible: hero.status !== ""
        opacity: hero.statusOpacity
        text: hero.status.toUpperCase()
        font.family: shell.fontFamily
        font.pixelSize: shell.fontCaption
        font.bold: true
        font.letterSpacing: 1.2
        color: Qt.darker(shell.foreground, 1.4)
        renderType: Text.NativeRendering
      }
    }
  }

  component PanelSectionHeader: Text {
    Layout.fillWidth: true
    Layout.topMargin: 4
    font.family: shell.fontFamily
    font.pixelSize: shell.fontCaption
    font.bold: true
    font.letterSpacing: 1.2
    color: Qt.darker(shell.foreground, 1.4)
    renderType: Text.NativeRendering
  }

  component PanelSeparator: Rectangle {
    Layout.fillWidth: true
    implicitHeight: 1
    color: shell.selection
  }

  component PanelEmpty: Text {
    Layout.fillWidth: true
    font.family: shell.fontFamily
    font.pixelSize: shell.fontBodySmall
    color: Qt.darker(shell.foreground, 1.5)
    wrapMode: Text.WordWrap
    renderType: Text.NativeRendering
  }

  // Small square icon button, as Omarchy's PanelActionButton.
  component PanelActionButton: Rectangle {
    id: pab
    property string glyph: ""
    property bool danger: false
    signal clicked()

    implicitWidth: 24
    implicitHeight: 22
    radius: 5
    color: pabHover.hovered ? shell.selection : "transparent"
    border.width: 1
    border.color: pabHover.hovered
      ? (pab.danger ? shell.urgent : shell.accent) : "transparent"

    HoverHandler { id: pabHover }

    Text {
      anchors.centerIn: parent
      text: pab.glyph
      font.family: shell.fontFamily
      font.pixelSize: shell.fontBody
      color: pab.danger ? shell.urgent : Qt.darker(shell.foreground, 1.4)
      renderType: Text.NativeRendering
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: pab.clicked()
    }
  }

  // The pill switch Omarchy puts at the right of its hero rows.
  component ToggleSwitch: Rectangle {
    id: sw
    property bool on: false
    signal toggled()

    implicitWidth: 38
    implicitHeight: Math.round(shell.fontBody * 1.2)
    radius: implicitHeight / 2
    color: sw.on ? shell.selection : "transparent"
    border.width: 1
    border.color: sw.on ? shell.accent : shell.selection

    Rectangle {
      width: parent.height - 6
      height: width
      radius: width / 2
      y: 3
      x: sw.on ? parent.width - width - 3 : 3
      color: sw.on ? shell.foreground : Qt.darker(shell.foreground, 1.6)
      Behavior on x { NumberAnimation { duration: 120; easing.type: Easing.OutQuint } }
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: sw.toggled()
    }
  }

  // One label/value pair for the stats grid.
  component PanelStat: RowLayout {
    id: st
    property string key: ""
    property string value: ""
    Layout.fillWidth: true
    spacing: 6
    Text {
      text: st.key
      font.family: shell.fontFamily
      font.pixelSize: shell.fontBodySmall
      color: shell.foreground
      opacity: 0.6
      renderType: Text.NativeRendering
    }
    Item { Layout.fillWidth: true }
    Text {
      text: st.value
      font.family: shell.fontFamily
      font.pixelSize: shell.fontBodySmall
      color: shell.foreground
      horizontalAlignment: Text.AlignRight
      renderType: Text.NativeRendering
    }
  }

  component PanelChip: Rectangle {
    id: chip
    property string text: ""
    property bool active: false
    signal clicked()

    implicitWidth: chipText.implicitWidth + 14
    implicitHeight: shell.fontSize + 10
    radius: 5
    color: chip.active ? shell.selection : "transparent"
    border.width: 1
    border.color: chip.active ? shell.accent : shell.selection

    Text {
      id: chipText
      anchors.centerIn: parent
      text: chip.text
      font.family: shell.fontFamily
      font.pixelSize: shell.fontSize - 1
      color: chip.active ? shell.foreground : shell.muted
      renderType: Text.NativeRendering
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: chip.clicked()
    }
  }

  // Hand-rolled rather than QtQuick.Controls: a Controls Slider drags its own
  // style in and would not match anything else here.
  component PanelSlider: Item {
    id: sl
    property real value: 0                   // 0..1
    signal moved(real v)

    Layout.fillWidth: true
    implicitHeight: 16

    Rectangle {
      anchors.verticalCenter: parent.verticalCenter
      width: parent.width
      height: 4
      radius: 2
      color: shell.selection

      Rectangle {
        width: parent.width * Math.max(0, Math.min(1, sl.value))
        height: parent.height
        radius: 2
        color: shell.foreground
      }
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      function pick(x) { sl.moved(Math.max(0, Math.min(1, x / width))) }
      onPressed: mouse => pick(mouse.x)
      onPositionChanged: mouse => { if (pressed) pick(mouse.x) }
    }
  }

  // A clickable list row: name on the left, state on the right.
  component PanelRow: Rectangle {
    id: row
    property string text: ""
    property string trailing: ""
    property bool current: false
    signal clicked()

    Layout.fillWidth: true
    implicitHeight: shell.fontSize + 10
    radius: 5
    color: rowHover.hovered ? shell.selection : "transparent"

    HoverHandler { id: rowHover }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: 6
      anchors.rightMargin: 6
      spacing: 6
      Text {
        Layout.fillWidth: true
        text: row.text
        elide: Text.ElideRight
        font.family: shell.fontFamily
        font.pixelSize: shell.fontSize - 1
        color: row.current ? shell.foreground : shell.muted
        renderType: Text.NativeRendering
      }
      Text {
        text: row.trailing
        font.family: shell.fontFamily
        font.pixelSize: shell.fontSize - 1
        color: row.current ? shell.accent : shell.muted
        renderType: Text.NativeRendering
      }
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: row.clicked()
    }
  }

  // One battery: a label, the same 4px trough the sliders use, the level, and
  // what that battery is doing. The AirPods panel draws three of these.
  component PodBattery: RowLayout {
    id: pbRow
    property string label: ""
    property var pod: Pods.defaultPod()
    property string meta: ""                 // overrides the pod's own state line

    readonly property string metaText: meta !== "" ? meta : Pods.podMeta(pod)
    // Charging is not low, however few percent are in it.
    readonly property bool low: pod.level !== Pods.LEVEL_UNKNOWN
      && pod.level <= shell.podsLowPercent && !pod.charging

    Layout.fillWidth: true
    spacing: 8

    Text {
      Layout.preferredWidth: 42
      text: pbRow.label
      font.family: shell.fontFamily
      font.pixelSize: shell.fontBodySmall
      color: shell.foreground
      opacity: 0.6
      renderType: Text.NativeRendering
    }

    Rectangle {
      id: pbTrack
      Layout.fillWidth: true
      Layout.alignment: Qt.AlignVCenter
      implicitHeight: 4
      radius: 2
      color: shell.selection

      Rectangle {
        width: pbTrack.width * Pods.levelFraction(pbRow.pod.level)
        height: parent.height
        radius: parent.radius
        color: pbRow.low ? shell.urgent : shell.foreground
      }
    }

    Text {
      Layout.preferredWidth: 34
      text: Pods.levelText(pbRow.pod.level)
      horizontalAlignment: Text.AlignRight
      font.family: shell.fontFamily
      font.pixelSize: shell.fontBodySmall
      color: shell.foreground
      renderType: Text.NativeRendering
    }

    Text {
      Layout.preferredWidth: 54
      text: pbRow.metaText
      elide: Text.ElideRight
      font.family: shell.fontFamily
      font.pixelSize: shell.fontCaption
      color: shell.muted
      renderType: Text.NativeRendering
    }
  }

  // A switch with a caption under its label, for the settings that need a line
  // of explanation next to them rather than a bare name.
  component PanelToggleRow: Item {
    id: tgRow
    property string label: ""
    property string caption: ""
    property bool on: false
    signal toggled()

    Layout.fillWidth: true
    implicitHeight: Math.max(tgLabels.implicitHeight, tgSwitch.implicitHeight)

    ColumnLayout {
      id: tgLabels
      anchors.left: parent.left
      anchors.right: tgSwitch.left
      anchors.rightMargin: 10
      anchors.verticalCenter: parent.verticalCenter
      spacing: 2

      Text {
        Layout.fillWidth: true
        text: tgRow.label
        font.family: shell.fontFamily
        font.pixelSize: shell.fontBodySmall
        color: shell.foreground
        renderType: Text.NativeRendering
      }
      Text {
        Layout.fillWidth: true
        visible: tgRow.caption !== ""
        text: tgRow.caption
        wrapMode: Text.WordWrap
        font.family: shell.fontFamily
        font.pixelSize: shell.fontCaption
        color: shell.muted
        renderType: Text.NativeRendering
      }
    }

    ToggleSwitch {
      id: tgSwitch
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      on: tgRow.on
      onToggled: tgRow.toggled()
    }
  }

  // One Bluetooth device. Omarchy's DeviceRow: glyph, name over a status line,
  // and a forget button that appears only on hover and only where it applies.
  component BtRow: Rectangle {
    id: btRow
    property var dev: null
    property string section: ""

    Layout.fillWidth: true
    implicitHeight: 40
    radius: 6
    color: btRowHover.hovered ? shell.selection : "transparent"

    readonly property bool busy: dev
      ? (dev.pairing || dev.state === BluetoothDeviceState.Connecting
         || dev.state === BluetoothDeviceState.Disconnecting)
      : false
    readonly property color statusColor: dev && (dev.connected || busy)
      ? shell.foreground : Qt.darker(shell.foreground, 1.4)
    readonly property string statusText: {
      if (!dev) return ""
      if (dev.state === BluetoothDeviceState.Disconnecting) return "Disconnecting…"
      if (dev.pairing || dev.state === BluetoothDeviceState.Connecting) return "Connecting…"
      if (dev.connected)
        return dev.batteryAvailable
          ? Math.round(dev.battery * 100) + "%"
          : (section === "connected" ? "" : "Connected")
      return ""
    }

    HoverHandler { id: btRowHover }

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: {
        const d = btRow.dev
        if (!d) return
        if (d.connected) d.disconnect()
        else if (d.paired || d.bonded) d.connect()
        else d.pair()            // an unknown device has to pair first
      }
    }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: 10
      anchors.rightMargin: 10
      spacing: 10

      Text {
        text: btRow.dev && btRow.dev.connected ? "󰂱" : "󰂯"
        font.family: shell.fontFamily
        font.pixelSize: shell.fontHeading
        color: btRow.statusColor
        renderType: Text.NativeRendering
      }

      ColumnLayout {
        Layout.fillWidth: true
        spacing: 1
        Text {
          Layout.fillWidth: true
          text: btRow.dev ? (btRow.dev.name || btRow.dev.deviceName || "Device") : ""
          elide: Text.ElideRight
          font.family: shell.fontFamily
          font.pixelSize: shell.fontBody
          color: shell.foreground
          renderType: Text.NativeRendering
        }
        Text {
          Layout.fillWidth: true
          visible: btRow.statusText !== ""
          text: btRow.statusText
          elide: Text.ElideRight
          font.family: shell.fontFamily
          font.pixelSize: shell.fontCaption
          color: btRow.statusColor
          renderType: Text.NativeRendering
        }
      }

      PanelActionButton {
        visible: btRowHover.hovered && btRow.section !== "found"
        glyph: "󰅙"
        danger: true
        onClicked: if (btRow.dev) btRow.dev.forget()
      }
    }
  }

  // One Wi-Fi network. Glyph, SSID over a status line, a lock or a forget
  // button on the right, and the passphrase prompt expanding underneath.
  component NetRow: Item {
    id: nr
    property var net: null
    property var pop: null

    readonly property bool asking: net && pop && pop.askSsid === net.name
    readonly property bool busy: net && pop && pop.busySsid === net.name
    readonly property bool failed: net && pop && pop.failSsid === net.name
    readonly property bool secured: net
      && net.sec !== "" && net.sec !== "--" && !/open|none/i.test(net.sec)

    implicitHeight: rowBody.height + (asking ? prompt.height + 4 : 0)

    readonly property string statusText: {
      if (!net) return ""
      if (busy) return "Connecting…"
      if (failed) return pop.failText
      if (net.conn) return "Connected"
      if (net.saved) return "Saved"
      return ""
    }
    readonly property color statusColor: failed ? shell.urgent
      : (net && (net.conn || busy) ? shell.foreground : Qt.darker(shell.foreground, 1.4))

    Rectangle {
      id: rowBody
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      height: 40
      radius: 6
      color: nrHover.hovered ? shell.selection : "transparent"

      HoverHandler { id: nrHover }

      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: if (nr.net) nr.pop.activate(nr.net)
      }

      RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 10

        Text {
          text: nr.net ? nr.pop.glyphFor(nr.net.signal) : ""
          font.family: shell.fontFamily
          font.pixelSize: shell.fontHeading
          color: nr.statusColor
          renderType: Text.NativeRendering
        }

        ColumnLayout {
          Layout.fillWidth: true
          spacing: 1
          Text {
            Layout.fillWidth: true
            text: nr.net ? (nr.net.name || "Hidden") : ""
            elide: Text.ElideRight
            font.family: shell.fontFamily
            font.pixelSize: shell.fontBody
            color: shell.foreground
            renderType: Text.NativeRendering
          }
          Text {
            Layout.fillWidth: true
            visible: nr.statusText !== ""
            text: nr.statusText
            elide: Text.ElideRight
            font.family: shell.fontFamily
            font.pixelSize: shell.fontCaption
            color: nr.statusColor
            renderType: Text.NativeRendering
          }
        }

        PanelActionButton {
          visible: nrHover.hovered && nr.net && nr.net.saved
          glyph: "󰅙"
          danger: true
          onClicked: if (nr.net) nr.pop.forget(nr.net)
        }

        Text {
          visible: !(nrHover.hovered && nr.net && nr.net.saved) && nr.secured
          text: "󰌾"
          font.family: shell.fontFamily
          font.pixelSize: shell.fontBodySmall
          color: Qt.darker(shell.foreground, 1.4)
          renderType: Text.NativeRendering
        }
      }
    }

    // Inline prompt, as Omarchy expands one under the row it belongs to.
    RowLayout {
      id: prompt
      visible: nr.asking
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: rowBody.bottom
      anchors.topMargin: 4
      anchors.leftMargin: 10
      anchors.rightMargin: 10
      height: visible ? 28 : 0
      spacing: 8

      onVisibleChanged: if (visible) pskField.forceActiveFocus()

      Rectangle {
        Layout.fillWidth: true
        height: 26
        radius: 5
        color: Qt.rgba(0, 0, 0, 0.25)
        border.width: 1
        border.color: shell.selection

        TextInput {
          id: pskField
          anchors.fill: parent
          anchors.leftMargin: 8
          anchors.rightMargin: 8
          verticalAlignment: TextInput.AlignVCenter
          echoMode: TextInput.Password
          passwordCharacter: "•"
          font.family: shell.fontFamily
          font.pixelSize: shell.fontBodySmall
          color: shell.foreground
          clip: true

          Keys.onEscapePressed: { nr.pop.askSsid = ""; text = "" }
          Keys.onReturnPressed: { nr.pop.join(nr.net, text); text = "" }
          Keys.onEnterPressed:  { nr.pop.join(nr.net, text); text = "" }

          Text {
            anchors.fill: parent
            visible: pskField.text.length === 0
            text: "Passphrase"
            font: pskField.font
            color: Qt.darker(shell.foreground, 1.6)
            verticalAlignment: Text.AlignVCenter
            renderType: Text.NativeRendering
          }
        }
      }

      PanelActionButton {
        glyph: "󰄬"
        onClicked: { nr.pop.join(nr.net, pskField.text); pskField.text = "" }
      }
    }
  }

  // One audio device (sink or source). Bold when it is the active one, with a
  // dot as the selected marker.
  component AudioDeviceRow: Rectangle {
    id: adr
    property var node: null
    property bool active: false
    property bool input: false
    signal picked()

    Layout.fillWidth: true
    implicitHeight: 30
    radius: 6
    color: adrHover.hovered ? shell.selection : "transparent"

    HoverHandler { id: adrHover }

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: 6
      anchors.rightMargin: 6
      spacing: 8

      Text {
        Layout.preferredWidth: 22
        horizontalAlignment: Text.AlignHCenter
        text: adr.input ? "󰍬" : "󰕾"
        font.family: shell.fontFamily
        font.pixelSize: shell.fontBody
        color: adr.active ? shell.foreground : Qt.darker(shell.foreground, 1.4)
        renderType: Text.NativeRendering
      }

      Text {
        Layout.fillWidth: true
        text: adr.node
          ? (adr.node.description || adr.node.nickname || adr.node.name || "") : ""
        elide: Text.ElideRight
        font.family: shell.fontFamily
        font.pixelSize: shell.fontBody
        font.bold: adr.active
        color: shell.foreground
        renderType: Text.NativeRendering
      }

      Text {
        visible: adr.active
        text: "󱓻"
        font.family: shell.fontFamily
        font.pixelSize: shell.fontCaption
        color: shell.accent
        renderType: Text.NativeRendering
      }
    }

    MouseArea {
      anchors.fill: parent
      z: -1
      cursorShape: Qt.PointingHandCursor
      onClicked: adr.picked()
    }
  }

  // Power-profile pill: glyph over label, bordered, active one highlighted.
  component ProfilePill: Rectangle {
    id: pp
    property string glyph: ""
    property string label: ""
    property bool active: false
    signal picked()

    implicitHeight: 30
    radius: 6
    color: pp.active ? shell.selection : "transparent"
    border.width: 1
    border.color: pp.active ? shell.accent
      : (ppHover.hovered ? shell.selection : Qt.darker(shell.selection, 1.3))

    HoverHandler { id: ppHover }

    RowLayout {
      anchors.centerIn: parent
      spacing: 5
      Text {
        text: pp.glyph
        font.family: shell.fontFamily
        font.pixelSize: shell.fontBody
        color: pp.active ? shell.foreground : Qt.darker(shell.foreground, 1.4)
        renderType: Text.NativeRendering
      }
      Text {
        text: pp.label
        font.family: shell.fontFamily
        font.pixelSize: shell.fontCaption
        color: pp.active ? shell.foreground : Qt.darker(shell.foreground, 1.4)
        renderType: Text.NativeRendering
      }
    }
    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: pp.picked()
    }
  }

  // ------------------------------------------------------------------ modules

  // Tray. Hover reveals, left click activates, right click opens the app's own
  // DBus menu — which is the "manage" half of Omarchy's tray behavior.
  component Tray: RowLayout {
    id: trayRow
    readonly property bool revealed: trayHover.hovered
    property var menuItem: null

    // nm-applet is dropped: it publishes the same wifi state the Network module
    // already draws three icons along, so revealing the tray put two identical
    // fans in one island. It was also the only mark in the bar resolved through
    // an icon theme rather than a glyph or a drawn QML mark, which is why a
    // missing theme could turn it into a smear of dark squares.
    readonly property var shown: SystemTray.items.values.filter(function (item) {
      return item.id !== "nm-applet"
    })

    visible: trayRow.shown.length > 0
    spacing: revealed ? 4 : 0

    HoverHandler { id: trayHover }

    Text {
      Layout.preferredHeight: shell.barSize
      Layout.leftMargin: shell.iconGap
      text: "󰅁"
      font.family: shell.fontFamily
      font.pixelSize: shell.iconSize
      color: shell.foreground
      opacity: trayRow.revealed ? 0.5 : 1
      verticalAlignment: Text.AlignVCenter
      renderType: Text.NativeRendering
    }

    Repeater {
      model: trayRow.shown

      IconImage {
        id: trayIcon
        required property var modelData
        source: modelData.icon
        implicitSize: shell.iconSize + 2
        Layout.preferredWidth: trayRow.revealed ? implicitSize : 0
        Layout.alignment: Qt.AlignVCenter
        opacity: trayRow.revealed ? 1 : 0
        clip: true

        Behavior on Layout.preferredWidth { NumberAnimation { duration: 120 } }
        Behavior on opacity { NumberAnimation { duration: 120 } }

        MouseArea {
          anchors.fill: parent
          acceptedButtons: Qt.LeftButton | Qt.RightButton
          cursorShape: Qt.PointingHandCursor
          onClicked: mouse => {
            if (mouse.button === Qt.RightButton && trayIcon.modelData.hasMenu) {
              trayRow.menuItem = trayIcon.modelData
              shell.pendingScreen = shell.screenOf(trayRow)
              shell.openPanel = "tray"
            } else {
              trayIcon.modelData.activate()
            }
          }
        }
      }
    }

    // The app supplies this menu over DBus; QsMenuOpener turns the handle into
    // a model. Entries are triggered by emitting their own triggered signal.
    PopupWindow {
      id: trayMenu
      visible: shell.openPanel === "tray" && trayRow.menuItem !== null
               && shell.onActiveScreen(trayRow)
      grabFocus: true                       // dismiss on any outside click
      onClosed: shell.notePanelClosed()
      color: "transparent"
      implicitWidth: 220
      implicitHeight: menuCol.implicitHeight + 26
      anchor.item: trayRow
      anchor.edges: Edges.Bottom
      anchor.gravity: Edges.Bottom

      PanelFrame {}

      QsMenuOpener {
        id: opener
        menu: trayRow.menuItem ? trayRow.menuItem.menu : null
      }

      ColumnLayout {
        id: menuCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 16
        anchors.leftMargin: 10
        anchors.rightMargin: 10
        spacing: 2

        Repeater {
          model: opener.children

          Item {
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: modelData.isSeparator ? 7 : shell.fontSize + 8

            Rectangle {
              visible: parent.modelData.isSeparator
              anchors.verticalCenter: parent.verticalCenter
              width: parent.width
              height: 1
              color: shell.selection
            }

            PanelRow {
              visible: !parent.modelData.isSeparator
              anchors.fill: parent
              text: parent.modelData.text || ""
              current: parent.modelData.enabled
              onClicked: {
                parent.modelData.triggered()
                shell.openPanel = ""
              }
            }
          }
        }
      }
    }
  }

  // Hidden unless a tailnet exists, which is how Omarchy treats it: an optional
  // service widget, not a permanently dark icon.
  // AirPods. Ported from thisisgm/omarchy-pods v1.3.6 (MIT) into this shell's
  // own components — the state file, the verbs and which control belongs to
  // which model are that plugin's work, the drawing is this bar's.
  //
  // It sits next to the Bluetooth module rather than inside it because BlueZ
  // cannot see any of this: no per-pod battery, no listening mode, no ear
  // detection. Bluetooth shows the link, this shows the device.
  component AirPods: Item {
    id: podsMod

    // The daemon names the family, so the mark is the shape of the device that
    // is actually connected.
    readonly property string variant: shell.podsHeadset ? "max"
      : (shell.podsProSeries ? "pro" : "buds")
    readonly property color tint: shell.podsBarLow ? shell.urgent : shell.foreground

    readonly property string title: shell.podsModel !== "" ? shell.podsModel
      : (shell.podsDevice !== "" ? shell.podsDevice : "AirPods")
    readonly property string statusLine: {
      if (!shell.podsDaemon) return "librepods is not running"
      if (shell.podsSchemaUnsupported) return "unsupported status schema"
      if (!shell.podsConnected) return "not connected"
      if (shell.podsModes.length === 0) return "connected"
      return Pods.noiseModeName(shell.podsNoiseMode).toLowerCase()
    }

    // Gone entirely rather than sitting in the bar with nothing to say. The
    // case still reports battery over BLE with the pods stowed, so the module
    // survives an unpaired-but-charging state and only leaves when the daemon
    // has nothing at all.
    visible: shell.podsPresent || shell.podsHaveBattery
    Layout.preferredHeight: shell.barSize
    Layout.leftMargin: shell.iconGap
    Layout.rightMargin: shell.iconGap
    opacity: shell.podsPresent ? 1 : 0.5
    // The mark is drawn rather than typed, so this module is a row of two items
    // where the others are one Text. The Item wraps them, because a MouseArea
    // filling a RowLayout is an item the layout would try to manage.
    implicitWidth: podsRow.implicitWidth
    implicitHeight: shell.barSize

    RowLayout {
      id: podsRow
      anchors.fill: parent
      spacing: 5

      AirPodsIcon {
        Layout.alignment: Qt.AlignVCenter
        // A pair of buds is wider than it is tall, so it needs a size above the
        // one the glyph modules take to carry the same row.
        iconSize: shell.iconSize + 2
        color: podsMod.tint
        variant: podsMod.variant
      }

      Text {
        Layout.alignment: Qt.AlignVCenter
        visible: shell.podsBarLevel !== Pods.LEVEL_UNKNOWN
        text: shell.podsBarLevel + "%"
        font.family: shell.fontFamily
        font.pixelSize: shell.fontSize
        color: podsMod.tint
        verticalAlignment: Text.AlignVCenter
        renderType: Text.NativeRendering
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: mouse => {
        // Right click walks the listening modes without opening anything,
        // which is the one control worth reaching without looking.
        if (mouse.button === Qt.RightButton) shell.podsCycleNoiseMode()
        else shell.togglePanel("airpods", podsMod)
      }
    }

    PopupWindow {
      id: podsPop
      visible: shell.openPanel === "airpods" && shell.onActiveScreen(podsMod)
      grabFocus: true                       // dismiss on any outside click
      onClosed: shell.notePanelClosed()
      color: "transparent"
      implicitWidth: 380
      implicitHeight: Math.min(podsCol.implicitHeight + 34, 560)
      anchor.item: podsMod
      anchor.rect: shell.floatPanels
        ? shell.centerRect(podsMod, podsPop.implicitWidth, podsPop.implicitHeight)
        : Qt.rect(0, 0, podsMod.width, podsMod.height)
      anchor.edges:   shell.floatPanels ? (Edges.Top | Edges.Left)
                                          : Edges.Bottom
      anchor.gravity: shell.floatPanels ? (Edges.Bottom | Edges.Right)
                                          : Edges.Bottom

      // A verb that changed nothing writes no file, so opening the panel asks
      // the current state rather than trusting what the last write left.
      onVisibleChanged: if (visible) podsState.reload()

      // Three capabilities, not one: an AirPods Max has Conversation Awareness
      // and no second bud, so One-Bud ANC has nothing to hold.
      readonly property bool modesVisible: shell.podsPresent && shell.podsModes.length > 0
      readonly property bool adaptiveVisible: shell.podsPresent && shell.podsHasAdaptive
        && shell.podsNoiseMode === Pods.NOISE_ADAPTIVE
      readonly property bool caVisible: shell.podsPresent && shell.podsHasCA
      readonly property bool oneBudVisible: shell.podsPresent && shell.podsHasOneBud
      readonly property string lidLabel: Pods.lidText(shell.podsLidState)

      PanelFrame {}

      ColumnLayout {
        id: podsCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 20
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 14

        PanelHero {
          mark: Component {
            AirPodsIcon {
              iconSize: shell.fontDisplay
              color: shell.foreground
              variant: podsMod.variant
            }
          }
          title: podsMod.title
          status: podsMod.statusLine
          dimmed: !shell.podsPresent
        }

        // A rejected verb gets its own line: the status file it did not change
        // would otherwise be the only answer, which is no answer.
        PanelEmpty {
          visible: shell.podsAction !== "" || (shell.podsError !== "" && shell.podsDaemon)
          text: shell.podsAction !== "" ? shell.podsAction : shell.podsError
          color: shell.urgent
        }
        PanelEmpty {
          visible: shell.podsDaemon && shell.podsCtl === ""
          text: "librepods-ctl is not installed, so the controls below are read-only."
          color: shell.urgent
        }

        PanelSeparator { visible: shell.podsHaveBattery }

        PanelSectionHeader { visible: shell.podsHaveBattery; text: "Battery" }

        ColumnLayout {
          visible: shell.podsHaveBattery
          Layout.fillWidth: true
          spacing: 6

          // A Max carries one battery and no case, so the pod trio would draw
          // two dashes and a case that does not exist.
          PodBattery {
            visible: shell.podsHeadset
            label: "Phones"
            pod: ({ level: shell.podsHeadsetBattery.level,
                    charging: shell.podsHeadsetBattery.charging, inEar: false })
          }
          PodBattery { visible: !shell.podsHeadset; label: "Left";  pod: shell.podsLeft }
          PodBattery { visible: !shell.podsHeadset; label: "Right"; pod: shell.podsRight }
          PodBattery {
            visible: !shell.podsHeadset
            label: "Case"
            pod: ({ level: shell.podsCase.level,
                    charging: shell.podsCase.charging, inEar: false })
            // Lid state comes from BLE advertisements the daemon stops
            // listening to while the control link is up, so it holds its last
            // value rather than going stale-blank.
            meta: podsPop.lidLabel
          }
        }

        PanelSeparator { visible: podsPop.modesVisible }

        PanelSectionHeader { visible: podsPop.modesVisible; text: "Listening mode" }

        // Only the modes this device has: the daemon says, so an AirPods Pro 3
        // gets no Off row and an AirPods 3 gets no section at all.
        Repeater {
          model: podsPop.modesVisible ? shell.podsModes : []

          PanelRow {
            required property var modelData
            text: Pods.noiseModeName(modelData)
            // md-check, the one mark measured to render in this font.
            trailing: shell.podsNoiseMode === modelData ? "󰄬" : ""
            current: shell.podsNoiseMode === modelData
            onClicked: shell.podsSetNoiseMode(modelData)
          }
        }

        // Adaptive is a range, not a switch, and it means nothing in the other
        // three modes — hence a slider that appears with the mode.
        ColumnLayout {
          visible: podsPop.adaptiveVisible
          Layout.fillWidth: true
          spacing: 6

          PanelKV { key: "Noise level"; value: shell.podsAdaptiveLevel + "%" }
          PanelSlider {
            value: shell.podsAdaptiveLevel / 100
            onMoved: v => shell.podsSetAdaptiveLevel(v * 100)
          }
        }

        PanelSeparator { visible: podsPop.caVisible || podsPop.oneBudVisible }

        PanelToggleRow {
          visible: podsPop.caVisible
          label: "Conversation Awareness"
          caption: "Lower the volume when you start talking"
          on: shell.podsCA
          onToggled: shell.podsSetCA(!shell.podsCA)
        }

        PanelToggleRow {
          visible: podsPop.oneBudVisible
          label: "One-Bud ANC"
          caption: "Keep noise cancellation on with one pod in"
          on: shell.podsOneBud
          onToggled: shell.podsSetOneBud(!shell.podsOneBud)
        }

        PanelSeparator { visible: shell.podsPresent }

        PanelRow {
          visible: shell.podsPresent
          text: "Ear detection"
          trailing: Pods.earDetectionName(shell.podsEarDetection)
          current: true
          onClicked: shell.podsCycleEarDetection()
        }

        PanelEmpty {
          visible: !shell.podsPresent && !shell.podsHaveBattery && !shell.podsSchemaUnsupported
          text: shell.podsDaemon
            ? "Open the case or connect your AirPods to see battery and listening controls."
            : "Start librepods to see battery and listening controls."
        }
      }
    }
  }

  // ==========================================================================
  // Tailscale
  //
  // A port of basecamp/omarchy's first-party omarchy.tailscale plugin (MIT):
  // shell/plugins/panels/tailscale/{Model.js,Service.qml,Panel.qml,
  // TailscaleIcon.qml}. Upstream splits it four ways because Omarchy loads it
  // as a plugin with its own manifest; here the model is tailscale.js and the
  // mark is TailscaleIcon.qml — the same split pods.js and AirPodsIcon.qml
  // already use — and the service and panel are inline components like every
  // other module in this file.
  //
  // Everything upstream does is here: the status poll and its watchdog, the
  // optimistic toggle, connection (account) switching, exit nodes including
  // Mullvad regions with a searchable picker, machine browsing, the per-machine
  // copy menu, Taildrop send, operator authorization, and the keyboard map
  // (j/k or arrows, enter/space, c/n/d/s, t, r, esc).
  //
  // Three Omarchy commands have no counterpart on this machine and are replaced
  // rather than ported: omarchy-launch-browser becomes xdg-open,
  // omarchy-tailscale-send becomes ~/.local/bin/tailscale-send, and Omarchy's
  // plugin settings store — which upstream uses to remember recently used
  // Mullvad regions — becomes the state file below.
  //
  // The service is a root-level object rather than something the module owns,
  // like the other data sources up top: the bar icon needs it live whether or
  // not the panel has ever been opened, and the IPC handler needs to reach it.
  // ==========================================================================

  readonly property string tailscaleStatePath:
    (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state"))
    + "/solitude/tailscale.json"

  component TailscaleService: Item {
    id: ts

    property bool   installed: false
    property bool   running: false
    property bool   needsLogin: false
    // The toggle flips the icon before tailscaled has caught up: -1 is "no
    // pending intent, believe the poll", 0 and 1 are the state just asked for.
    // Cleared as soon as reality agrees, or the command fails.
    property int    _desired: -1
    readonly property bool active: _desired === -1 ? running : (_desired === 1)
    property bool   refreshing: false
    property string backendState: "Unknown"
    property string statusText: "Checking…"
    property string selfName: ""
    property string selfDnsName: ""
    property string selfIp: ""
    property string selfUserId: ""
    property bool   fileSharing: false
    property string authUrl: ""
    property var    peers: []
    property var    exitNodes: []
    property var    tailnetExitNodes: []
    property var    mullvadExitNodes: []
    property var    mullvadRegions: []
    property var    accounts: []
    property string selectedAccountId: ""
    property string selectedAccountLabel: ""
    property string switchingAccountId: ""
    property string settingExitNodeId: ""
    property bool   accountsAccessDenied: false
    property string actionStatus: ""
    property string lastError: ""
    // Upstream exposes this as a plugin setting; nothing here has a settings UI
    // to change it from, so it is the schema's default.
    readonly property int refreshIntervalSec: 30

    readonly property bool busy: whichProcess.running || statusProcess.running
      || mullvadExitNodesProcess.running || accountsProcess.running
      || actionProcess.running || loginProcess.running || switchProcess.running
      || operatorProcess.running || exitNodeProcess.running
    readonly property string userName: Quickshell.env("USER") || Quickshell.env("LOGNAME") || ""

    // Recently chosen Mullvad regions, newest first, at most five.
    property var recentMullvadRegions: []

    property string _statusOutput: ""
    property string _statusError: ""
    property string _accountsOutput: ""
    property string _accountsError: ""
    property string _mullvadExitNodesOutput: ""
    property string _mullvadExitNodesError: ""
    property string _actionOutput: ""
    property string _actionError: ""
    property string _loginOutput: ""
    property string _loginError: ""
    property bool   _loginInProgress: false
    property bool   _loginUrlOpened: false
    property string _preLoginAuthUrl: ""
    property double _lastAccountsRefreshMs: 0
    property string _switchOutput: ""
    property string _switchError: ""
    property string _exitNodeOutput: ""
    property string _exitNodeError: ""
    property string _operatorOutput: ""
    property string _operatorError: ""

    // ---- model passthroughs ------------------------------------------------
    function filterIPv4(ips)                  { return Ts.filterIPv4(ips) }
    function cleanDnsName(name)               { return Ts.cleanDnsName(name) }
    function displayHostName(host, dns)       { return Ts.displayHostName(host, dns) }
    function osIcon(os)                       { return Ts.osIcon(os) }
    function accountLabel(account)            { return Ts.accountLabel(account) }

    // ---- clipboard ---------------------------------------------------------
    // The text goes in as an argument rather than inside the script, so a
    // machine name with a quote in it cannot end up as shell syntax.
    function copyToClipboard(value) {
      const text = String(value || "")
      if (text === "") return
      Quickshell.execDetached(["sh", "-c", 'printf %s "$1" | wl-copy', "sh", text])
    }

    function copyPeerIp(peer) {
      if (!peer) return
      const ips = Ts.filterIPv4(peer.TailscaleIPs || [])
      copyToClipboard(ips.length > 0 ? ips[0] : "")
    }

    function copyPeerName(peer) {
      if (!peer) return
      copyToClipboard(Ts.displayHostName(peer.HostName, peer.DNSName))
    }

    function copyPeerDnsName(peer) {
      if (!peer) return
      copyToClipboard(Ts.cleanDnsName(peer.DNSName))
    }

    function peerAddress(peer) {
      if (!peer) return ""
      if (peer.DNSName) return Ts.cleanDnsName(peer.DNSName)
      if (peer.HostName) return String(peer.HostName)
      const ips = Ts.filterIPv4(peer.TailscaleIPs || [])
      return ips.length > 0 ? ips[0] : ""
    }

    // ---- taildrop ----------------------------------------------------------
    function canSendFiles(peer) {
      if (!fileSharing || !running || !peer) return false
      return Ts.isTaildropTarget(peer, selfUserId)
    }

    // By absolute path, not by name: quickshell is started by the compositor
    // rather than by a login shell, and ~/.local/bin is not reliably on the
    // PATH it inherits — the same reason the probe hunts for librepods-ctl.
    readonly property string sendCommand:
      (Quickshell.env("HOME") || "") + "/.local/bin/tailscale-send"

    function sendFile(peer) {
      if (!canSendFiles(peer)) return
      const target = peerAddress(peer)
      if (target === "") return
      Quickshell.execDetached([sendCommand, target])
    }

    // ---- polling -----------------------------------------------------------
    function refresh(forceAccounts) {
      if (installed) {
        refreshStatusAndAccounts(forceAccounts === true)
        return
      }
      if (!whichProcess.running) {
        refreshing = true
        // Upstream runs `which`. Arch has no such binary — it is a zsh builtin
        // and nothing else — so this is the POSIX spelling, which also costs
        // nothing extra: sh is already the probe script's interpreter.
        whichProcess.command = ["sh", "-c", "command -v tailscale"]
        whichProcess.running = true
      }
    }

    function refreshStatusAndAccounts(forceAccounts) {
      if (!installed) return
      let launched = false
      if (!statusProcess.running) {
        _statusOutput = ""
        _statusError = ""
        refreshing = true
        statusProcess.command = ["tailscale", "status", "--json"]
        statusProcess.running = true
        launched = true
      }
      if (!mullvadExitNodesProcess.running) {
        _mullvadExitNodesOutput = ""
        _mullvadExitNodesError = ""
        mullvadExitNodesProcess.command = ["tailscale", "exit-node", "list"]
        mullvadExitNodesProcess.running = true
        launched = true
      }
      const now = Date.now()
      const shouldRefreshAccounts = forceAccounts === true || accounts.length === 0
        || now - _lastAccountsRefreshMs > 60000
      if (shouldRefreshAccounts && !accountsProcess.running) {
        _accountsOutput = ""
        _accountsError = ""
        _lastAccountsRefreshMs = now
        accountsProcess.command = ["tailscale", "switch", "--list", "--json"]
        accountsProcess.running = true
        launched = true
      }
      // Arm on the launch that needs watching and leave it alone after that.
      // Restarting it every refresh pushes the deadline out ahead of a hung
      // process forever once the refresh interval is shorter than the timeout.
      if (launched && !pollWatchdog.running) pollWatchdog.start()
    }

    function elideStatus(text) {
      const value = String(text || "").replace(/\s+/g, " ").trim()
      return value.length > 140 ? value.substring(0, 137) + "…" : value
    }

    function resetUnavailable(message) {
      running = false
      needsLogin = false
      _desired = -1
      backendState = "Unavailable"
      statusText = message
      selfName = ""
      selfDnsName = ""
      selfIp = ""
      selfUserId = ""
      fileSharing = false
      authUrl = ""
      peers = []
      exitNodes = []
      tailnetExitNodes = []
      mullvadExitNodes = []
      mullvadRegions = []
      accounts = []
      selectedAccountId = ""
      selectedAccountLabel = ""
      switchingAccountId = ""
      settingExitNodeId = ""
      accountsAccessDenied = false
    }

    function parseStatus(raw) {
      const parsed = Ts.parseStatus(raw)
      if (!parsed.ok) {
        resetUnavailable(parsed.message || "Status error")
        lastError = parsed.error || "Failed to parse tailscale status"
        console.warn("tailscale", lastError)
        return
      }
      if (parsed.unavailable) {
        resetUnavailable(parsed.message || "Disconnected")
        return
      }

      backendState = parsed.backendState
      running = parsed.running
      // Reality caught up to the pending toggle — stop overriding.
      if (_desired !== -1 && running === (_desired === 1)) _desired = -1
      needsLogin = parsed.needsLogin
      authUrl = parsed.authUrl
      if (needsLogin && _loginInProgress && !_loginUrlOpened && authUrl !== ""
          && authUrl !== _preLoginAuthUrl) openAuthUrlFrom(authUrl, false)
      selfName = parsed.selfName
      selfDnsName = parsed.selfDnsName
      selfIp = parsed.selfIp
      selfUserId = parsed.selfUserId
      fileSharing = parsed.fileSharing
      peers = parsed.running ? parsed.peers : []
      tailnetExitNodes = parsed.running ? parsed.exitNodes : []
      exitNodes = parsed.running ? tailnetExitNodes.concat(mullvadRegions) : []

      if (needsLogin) statusText = "Needs login"
      else if (running) {
        statusText = "Connected"
        _loginInProgress = false
        _loginUrlOpened = false
        _preLoginAuthUrl = ""
        loginTimeoutTimer.stop()
      } else if (backendState === "Stopped") {
        statusText = "Disconnected"
      } else {
        statusText = backendState
      }
      lastError = ""
    }

    function parseAccounts(raw) {
      const parsed = Ts.parseAccounts(raw)
      accounts = parsed.accounts
      selectedAccountId = parsed.selectedAccountId
      selectedAccountLabel = parsed.selectedAccountLabel
      accountsAccessDenied = false
    }

    function parseMullvadExitNodes(raw) {
      mullvadExitNodes = Ts.parseExitNodeList(raw)
      mullvadRegions = Ts.mullvadRegionOptions(mullvadExitNodes)
      exitNodes = running ? tailnetExitNodes.concat(mullvadRegions) : []
    }

    // ---- actions -----------------------------------------------------------
    function toggleTailscale() {
      if (!installed) return
      if (active) down()
      else loginOrUp()
    }

    function down() {
      // No progress status here — the greyed icon and hero line already convey
      // the optimistic off; only surface a message if the command fails.
      _desired = 0
      runAction(["tailscale", "down"])
    }

    function loginOrUp() {
      if (!installed || loginProcess.running) return
      _desired = -1
      const plan = Ts.loginPlan(needsLogin, authUrl)
      if (plan.authUrl !== "") {
        _loginUrlOpened = false
        openAuthUrlFrom(plan.authUrl, true)
        return
      }
      _loginOutput = ""
      _loginError = ""
      if (needsLogin) actionStatus = "Starting Tailscale login…"
      else _desired = 1
      _loginInProgress = needsLogin
      _loginUrlOpened = false
      _preLoginAuthUrl = authUrl
      loginProcess.command = plan.command
      loginProcess.running = true
      if (needsLogin) loginTimeoutTimer.restart()
    }

    function switchAccount(id) {
      const accountId = String(id || "")
      if (!installed || accountId === "" || accountId === selectedAccountId
          || switchProcess.running) return
      _switchOutput = ""
      _switchError = ""
      switchingAccountId = accountId
      switchProcess.command = ["tailscale", "switch", accountId]
      switchProcess.running = true
    }

    function exitNodeTarget(peer) {
      if (!peer) return ""
      if (peer.Mullvad === true) {
        const mullvadIps = Ts.filterIPv4(peer.TailscaleIPs || [])
        if (mullvadIps.length > 0) return mullvadIps[0]
      }
      return peerAddress(peer)
    }

    function setExitNode(peer) {
      if (!installed || !running || !peer || exitNodeProcess.running) return
      const on = peer.ExitNode === true
      const target = on ? "" : exitNodeTarget(peer)
      if (!on && target === "") return
      _exitNodeOutput = ""
      _exitNodeError = ""
      settingExitNodeId = String(peer.id || "")
      exitNodeProcess.command = ["tailscale", "set", "--exit-node=" + target]
      exitNodeProcess.running = true
    }

    // `tailscale switch --list` refuses to answer a user the profile does not
    // name as its operator. This is the one-click fix, and the only thing in
    // the panel that asks for a password.
    function authorizeTailscaleOperator() {
      if (!installed || operatorProcess.running || userName === "") return
      _operatorOutput = ""
      _operatorError = ""
      actionStatus = "Authorizing Tailscale operator…"
      operatorProcess.command = ["pkexec", "tailscale", "set", "--operator=" + userName]
      operatorProcess.running = true
    }

    function runAction(command, label) {
      if (actionProcess.running) return
      _actionOutput = ""
      _actionError = ""
      actionStatus = label || ""
      actionProcess.command = command
      actionProcess.running = true
    }

    function openAuthUrlFrom(text, allowFallback) {
      if (_loginUrlOpened) return true
      const match = String(text || "").match(/https?:\/\/\S+/)
      const url = match && match[0] ? match[0] : (allowFallback === true ? authUrl : "")
      if (url !== "") {
        // Turning on ended up needing browser auth — stop pretending we're up.
        _desired = -1
        _loginUrlOpened = true
        _loginInProgress = false
        loginTimeoutTimer.stop()
        Quickshell.execDetached(["xdg-open", url])
        return true
      }
      return false
    }

    function handleLoginOutput(data, isError) {
      const text = String(data || "")
      if (isError) _loginError += text + "\n"
      else _loginOutput += text + "\n"
      if (_loginInProgress && !_loginUrlOpened) openAuthUrlFrom(text, false)
    }

    // ---- Mullvad recents ---------------------------------------------------
    function rememberMullvadRegion(region) {
      const name = String(region || "")
      if (name === "") return
      const next = [name]
      for (let i = 0; i < recentMullvadRegions.length && next.length < 5; i++) {
        const existing = String(recentMullvadRegions[i] || "")
        if (existing !== "" && existing !== name && next.indexOf(existing) === -1)
          next.push(existing)
      }
      recentMullvadRegions = next
      // Written through sh rather than a FileView adapter so the directory can
      // be created in the same breath, and as an argument so a region name is
      // never shell syntax.
      Quickshell.execDetached(["sh", "-c",
        'mkdir -p "$(dirname "$1")" && printf %s "$2" > "$1"',
        "sh", shell.tailscaleStatePath, JSON.stringify({ recentMullvadRegions: next })])
    }

    FileView {
      id: tsState
      path: shell.tailscaleStatePath
      printErrors: false
      onLoaded: {
        try {
          const data = JSON.parse(text())
          ts.recentMullvadRegions = data.recentMullvadRegions instanceof Array
            ? data.recentMullvadRegions : []
        } catch (e) {
          ts.recentMullvadRegions = []
        }
      }
      onLoadFailed: ts.recentMullvadRegions = []
    }

    // ---- timers ------------------------------------------------------------
    Timer {
      id: refreshTimer
      interval: ts.refreshIntervalSec * 1000
      repeat: true
      running: true
      triggeredOnStart: true
      onTriggered: ts.refresh()
    }

    Timer {
      // After a fresh boot the startup poll usually lands before tailscaled has
      // connected, which left the icon stale until the next periodic refresh.
      // Poll quickly until the service shows up, or give up after ~30 seconds.
      id: startupRamp
      property int ticks: 0
      interval: 2000
      repeat: true
      running: true
      onTriggered: {
        ticks += 1
        if (ts.running || ticks >= 15) startupRamp.running = false
        else ts.refresh()
      }
    }

    Timer {
      id: delayedRefresh
      interval: 600
      repeat: false
      onTriggered: ts.refresh()
    }

    Timer {
      // Every poll is skipped while its own process is still running, so one
      // that never exits — tailscale can hang on a network that is coming and
      // going — silently stops the panel refreshing at all, and it stays
      // stopped. Reap anything still running well inside the refresh interval
      // so the next tick starts clean.
      id: pollWatchdog
      interval: 15000
      repeat: false
      onTriggered: {
        if (statusProcess.running) statusProcess.running = false
        if (mullvadExitNodesProcess.running) mullvadExitNodesProcess.running = false
        if (accountsProcess.running) accountsProcess.running = false
      }
    }

    Timer {
      id: actionStatusTimer
      interval: 2200
      repeat: false
      onTriggered: ts.actionStatus = ""
    }

    Timer {
      id: loginTimeoutTimer
      interval: 10000
      repeat: false
      onTriggered: {
        if (!ts._loginInProgress || ts._loginUrlOpened) return
        if (!ts.openAuthUrlFrom(ts.authUrl, true)) {
          ts._loginInProgress = false
          ts.actionStatus = "Tailscale login link not available yet"
        }
      }
    }

    // ---- processes ---------------------------------------------------------
    Process {
      id: whichProcess
      running: false
      command: []
      onExited: code => {
        ts.installed = code === 0
        if (ts.installed) ts.refreshStatusAndAccounts()
        else {
          ts.refreshing = false
          ts.resetUnavailable("Not installed")
        }
      }
    }

    Process {
      id: statusProcess
      running: false
      command: []
      stdout: StdioCollector { id: statusStdout; waitForEnd: true; onStreamFinished: ts._statusOutput = text }
      stderr: StdioCollector { id: statusStderr; waitForEnd: true; onStreamFinished: ts._statusError = text }
      onExited: code => {
        ts.refreshing = false
        const out = String(statusStdout.text || ts._statusOutput || "")
        const err = String(statusStderr.text || ts._statusError || "")
        if (code === 0) ts.parseStatus(out)
        else {
          ts.resetUnavailable("Disconnected")
          ts.lastError = err.trim()
        }
      }
    }

    Process {
      id: accountsProcess
      running: false
      command: []
      stdout: StdioCollector { id: accountsStdout; waitForEnd: true; onStreamFinished: ts._accountsOutput = text }
      stderr: StdioCollector { id: accountsStderr; waitForEnd: true; onStreamFinished: ts._accountsError = text }
      onExited: code => {
        const out = String(accountsStdout.text || ts._accountsOutput || "")
        const err = String(accountsStderr.text || ts._accountsError || "")
        if (code === 0) ts.parseAccounts(out)
        else {
          ts.parseAccounts("")
          if (/profiles access denied/i.test(err) || /profiles access denied/i.test(out)) {
            ts.accountsAccessDenied = true
            ts.lastError = "Authorize Tailscale operator to show connections"
          } else {
            ts.lastError = ts.elideStatus(err || out || "Could not list Tailscale connections")
          }
        }
      }
    }

    Process {
      id: mullvadExitNodesProcess
      running: false
      command: []
      stdout: StdioCollector { id: mullvadStdout; waitForEnd: true; onStreamFinished: ts._mullvadExitNodesOutput = text }
      stderr: StdioCollector { id: mullvadStderr; waitForEnd: true; onStreamFinished: ts._mullvadExitNodesError = text }
      onExited: code => {
        const out = String(mullvadStdout.text || ts._mullvadExitNodesOutput || "")
        if (code === 0) ts.parseMullvadExitNodes(out)
        else ts.parseMullvadExitNodes("")
      }
    }

    Process {
      id: actionProcess
      running: false
      command: []
      stdout: StdioCollector { id: actionStdout; waitForEnd: true; onStreamFinished: ts._actionOutput = text }
      stderr: StdioCollector { id: actionStderr; waitForEnd: true; onStreamFinished: ts._actionError = text }
      onExited: code => {
        const out = String(actionStdout.text || ts._actionOutput || "")
        const err = String(actionStderr.text || ts._actionError || "")
        if (code !== 0) {
          ts._desired = -1
          ts.lastError = ts.elideStatus(err || out || "Tailscale command failed")
          ts.actionStatus = ts.lastError
          actionStatusTimer.restart()
        } else {
          ts.lastError = ""
          ts.actionStatus = ""
        }
        delayedRefresh.restart()
      }
    }

    Process {
      id: loginProcess
      running: false
      command: []
      // SplitParser rather than StdioCollector: `tailscale up` prints the auth
      // URL and then keeps running until the browser trip finishes, so waiting
      // for the stream to end would mean never seeing the URL.
      stdout: SplitParser { onRead: data => ts.handleLoginOutput(data, false) }
      stderr: SplitParser { onRead: data => ts.handleLoginOutput(data, true) }
      onExited: code => {
        const combined = String(ts._loginOutput || "") + "\n" + String(ts._loginError || "")
        const opened = ts.openAuthUrlFrom(combined, true)
        if (code !== 0 && !opened) {
          ts._desired = -1
          ts._loginInProgress = false
          ts.lastError = ts.elideStatus(combined || "tailscale up failed")
          ts.actionStatus = ts.lastError
          actionStatusTimer.restart()
        } else if (!opened) {
          ts.lastError = ""
          ts.actionStatus = ""
        }
        delayedRefresh.restart()
      }
    }

    Process {
      id: switchProcess
      running: false
      command: []
      stdout: StdioCollector { id: switchStdout; waitForEnd: true; onStreamFinished: ts._switchOutput = text }
      stderr: StdioCollector { id: switchStderr; waitForEnd: true; onStreamFinished: ts._switchError = text }
      onExited: code => {
        const out = String(switchStdout.text || ts._switchOutput || "")
        const err = String(switchStderr.text || ts._switchError || "")
        if (code !== 0) {
          ts.lastError = ts.elideStatus(err || out || "Account switch failed")
          ts.actionStatus = ts.lastError
          actionStatusTimer.restart()
        } else {
          ts.lastError = ""
          ts.actionStatus = ""
          ts._lastAccountsRefreshMs = 0
        }
        ts.switchingAccountId = ""
        delayedRefresh.restart()
      }
    }

    Process {
      id: exitNodeProcess
      running: false
      command: []
      stdout: StdioCollector { id: exitNodeStdout; waitForEnd: true; onStreamFinished: ts._exitNodeOutput = text }
      stderr: StdioCollector { id: exitNodeStderr; waitForEnd: true; onStreamFinished: ts._exitNodeError = text }
      onExited: code => {
        const out = String(exitNodeStdout.text || ts._exitNodeOutput || "")
        const err = String(exitNodeStderr.text || ts._exitNodeError || "")
        if (code !== 0) {
          ts.lastError = ts.elideStatus(err || out || "Exit node selection failed")
          ts.actionStatus = ts.lastError
          actionStatusTimer.restart()
        } else {
          ts.lastError = ""
          ts.actionStatus = ""
        }
        ts.settingExitNodeId = ""
        delayedRefresh.restart()
      }
    }

    Process {
      id: operatorProcess
      running: false
      command: []
      stdout: StdioCollector { id: operatorStdout; waitForEnd: true; onStreamFinished: ts._operatorOutput = text }
      stderr: StdioCollector { id: operatorStderr; waitForEnd: true; onStreamFinished: ts._operatorError = text }
      onExited: code => {
        const out = String(operatorStdout.text || ts._operatorOutput || "")
        const err = String(operatorStderr.text || ts._operatorError || "")
        if (code !== 0) {
          ts.lastError = ts.elideStatus(err || out || "Tailscale authorization failed")
          ts.actionStatus = ts.lastError
          actionStatusTimer.restart()
        } else {
          ts.accountsAccessDenied = false
          ts.lastError = ""
          ts.actionStatus = "Tailscale operator authorized"
          actionStatusTimer.restart()
          ts._lastAccountsRefreshMs = 0
        }
        delayedRefresh.restart()
      }
    }
  }

  // Row surface shared by every list in the Tailscale panel — Omarchy's
  // CursorSurface. Three states that stack: the keyboard cursor draws the
  // accent ring, the hovered or cursored row takes a half-strength fill, and
  // the row that is actually on (selected account, live exit node) takes the
  // full one.
  component TsSurface: Rectangle {
    id: surf
    property bool hasCursor: false
    property bool current: false
    readonly property bool hovered: surfHover.hovered

    radius: 5
    color: surf.current ? shell.selection
      : ((surf.hasCursor || surfHover.hovered)
          ? Qt.rgba(shell.selection.r, shell.selection.g, shell.selection.b, 0.5)
          : "transparent")
    border.width: 1
    border.color: surf.hasCursor ? shell.accent : "transparent"

    HoverHandler { id: surfHover }
  }

  // `tailscale switch --list` refuses anyone the profile does not name as its
  // operator, so the connections section leads with the fix instead of an
  // empty list.
  component TsAuthRow: TsSurface {
    id: authRow
    property var pop: null

    Layout.fillWidth: true
    implicitHeight: authCol.implicitHeight + 12
    hasCursor: authRow.pop && authRow.pop.cursorActive && authRow.pop.focusSection === "auth"

    RowLayout {
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      anchors.leftMargin: 10
      anchors.rightMargin: 10
      spacing: 8

      Text {
        text: "󰒃"
        font.family: shell.fontFamily
        font.pixelSize: shell.fontHeading
        color: Qt.darker(shell.foreground, 1.55)
        Layout.alignment: Qt.AlignVCenter
        renderType: Text.NativeRendering
      }

      ColumnLayout {
        id: authCol
        Layout.fillWidth: true
        spacing: 1

        Text {
          Layout.fillWidth: true
          text: "Authorize Tailscale operator"
          font.family: shell.fontFamily
          font.pixelSize: shell.fontBody
          color: shell.foreground
          elide: Text.ElideRight
          renderType: Text.NativeRendering
        }
        Text {
          Layout.fillWidth: true
          text: "Allow this user to operate this Tailscale profile"
          font.family: shell.fontFamily
          font.pixelSize: shell.fontCaption
          color: Qt.darker(shell.foreground, 1.55)
          elide: Text.ElideRight
          renderType: Text.NativeRendering
        }
      }
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      enabled: !tailscale.busy
      cursorShape: tailscale.busy ? Qt.ArrowCursor : Qt.PointingHandCursor
      onEntered: if (authRow.pop) authRow.pop.setAuthCursor()
      onClicked: tailscale.authorizeTailscaleOperator()
    }
  }

  component TsAccountRow: TsSurface {
    id: accountRow
    property var pop: null
    property var account: null
    property int rowIndex: 0

    readonly property bool selectedAccount: !!account && account.selected === true
    readonly property bool switching: !!account
      && tailscale.switchingAccountId === String(account.id || "")

    Layout.fillWidth: true
    implicitHeight: shell.fontBody + 16
    current: selectedAccount
    hasCursor: accountRow.pop && accountRow.pop.cursorActive
      && accountRow.pop.focusSection === "accounts"
      && accountRow.pop.accountIndex === rowIndex

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: 6
      anchors.rightMargin: 6
      spacing: 8

      Text {
        text: ""
        font.family: shell.fontFamily
        font.pixelSize: shell.fontBody
        color: accountRow.selectedAccount || accountRow.switching
          ? shell.foreground : Qt.darker(shell.foreground, 1.55)
        Layout.preferredWidth: 22
        horizontalAlignment: Text.AlignHCenter
        renderType: Text.NativeRendering
        opacity: accountRow.switching ? 0.45 : 1.0

        SequentialAnimation on opacity {
          running: accountRow.switching
          loops: Animation.Infinite
          NumberAnimation { to: 1.0;  duration: 420; easing.type: Easing.InOutQuad }
          NumberAnimation { to: 0.45; duration: 420; easing.type: Easing.InOutQuad }
        }
      }

      Text {
        Layout.fillWidth: true
        text: accountRow.account ? tailscale.accountLabel(accountRow.account) : "Account"
        font.family: shell.fontFamily
        font.pixelSize: shell.fontBody
        font.bold: accountRow.selectedAccount
        color: shell.foreground
        elide: Text.ElideRight
        renderType: Text.NativeRendering
      }
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: if (accountRow.pop) accountRow.pop.setAccountCursor(accountRow.rowIndex)
      onClicked: if (accountRow.account) tailscale.switchAccount(accountRow.account.id)
    }
  }

  component TsExitNodeRow: TsSurface {
    id: exitRow
    property var pop: null
    property var peer: null
    property int rowIndex: 0

    readonly property bool addMullvad: !!peer && peer.AddMullvad === true
    readonly property bool activeNode: !!peer && peer.ExitNode === true
    readonly property bool settingNode: !!peer
      && tailscale.settingExitNodeId === String(peer.id || "")

    Layout.fillWidth: true
    implicitHeight: shell.fontBody + 16
    current: activeNode || settingNode
      || (addMullvad && exitRow.pop && exitRow.pop.mullvadPickerOpen)
    hasCursor: exitRow.pop && exitRow.pop.cursorActive
      && exitRow.pop.focusSection === "exitNodes"
      && exitRow.pop.exitNodeIndex === rowIndex

    onHasCursorChanged: if (hasCursor && exitRow.pop) exitRow.pop.ensureVisible(exitRow)

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: 6
      anchors.rightMargin: 6
      spacing: 8

      Text {
        id: exitGlyph
        text: exitRow.addMullvad ? "+"
          : (exitRow.peer && exitRow.peer.Mullvad === true ? "󰖂" : "󱇢")
        font.family: shell.fontFamily
        font.pixelSize: shell.fontBody
        color: exitRow.activeNode || exitRow.settingNode || exitRow.addMullvad
          ? shell.foreground : Qt.darker(shell.foreground, 1.55)
        Layout.preferredWidth: 22
        horizontalAlignment: Text.AlignHCenter
        renderType: Text.NativeRendering

        // The glyph spins while `tailscale set --exit-node` is in flight, which
        // is the only feedback that command gives before it returns.
        NumberAnimation on rotation {
          running: exitRow.settingNode
          from: 0; to: 360; duration: 900
          loops: Animation.Infinite
        }
        onRotationChanged: if (!exitRow.settingNode && rotation !== 0) rotation = 0
      }

      Text {
        Layout.fillWidth: true
        text: exitRow.peer
          ? String(exitRow.peer.DisplayName || exitRow.peer.HostName || "Unknown") : "Unknown"
        font.family: shell.fontFamily
        font.pixelSize: shell.fontBody
        font.bold: exitRow.activeNode
        color: shell.foreground
        elide: Text.ElideRight
        renderType: Text.NativeRendering
      }

      Text {
        visible: !exitRow.addMullvad && exitRow.hovered
        text: exitRow.activeNode ? "disconnect" : "connect"
        font.family: shell.fontFamily
        font.pixelSize: shell.fontCaption
        color: Qt.darker(shell.foreground, 1.55)
        renderType: Text.NativeRendering
      }
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: if (exitRow.pop) exitRow.pop.setExitNodeCursor(exitRow.rowIndex)
      onClicked: if (exitRow.pop) exitRow.pop.chooseExitNode(exitRow.peer)
    }
  }

  component TsMullvadRow: TsSurface {
    id: regionRow
    property var pop: null
    property var peer: null
    property int rowIndex: 0

    readonly property bool activeNode: !!peer && peer.ExitNode === true
    readonly property bool settingNode: !!peer
      && tailscale.settingExitNodeId === String(peer.id || "")
    readonly property bool selectedRegion: regionRow.pop
      && regionRow.pop.mullvadPickerOpen && regionRow.pop.mullvadRegionIndex === rowIndex

    Layout.fillWidth: true
    implicitHeight: regionCol.implicitHeight + 10
    current: activeNode || settingNode || selectedRegion

    onSelectedRegionChanged: if (selectedRegion && regionRow.pop) regionRow.pop.ensureVisible(regionRow)

    RowLayout {
      anchors.fill: parent
      anchors.leftMargin: 6
      anchors.rightMargin: 6
      spacing: 8

      Text {
        text: "󰖂"
        font.family: shell.fontFamily
        font.pixelSize: shell.fontBody
        color: regionRow.current ? shell.foreground : Qt.darker(shell.foreground, 1.55)
        Layout.preferredWidth: 22
        horizontalAlignment: Text.AlignHCenter
        renderType: Text.NativeRendering
      }

      ColumnLayout {
        id: regionCol
        Layout.fillWidth: true
        spacing: 1

        Text {
          Layout.fillWidth: true
          text: regionRow.pop ? regionRow.pop.mullvadRegionTitle(regionRow.peer) : ""
          font.family: shell.fontFamily
          font.pixelSize: shell.fontBody
          font.bold: regionRow.activeNode
          color: shell.foreground
          elide: Text.ElideRight
          renderType: Text.NativeRendering
        }
        Text {
          Layout.fillWidth: true
          visible: text !== ""
          text: regionRow.peer ? String(regionRow.peer.Country || "").trim() : ""
          font.family: shell.fontFamily
          font.pixelSize: shell.fontCaption
          color: Qt.darker(shell.foreground, 1.55)
          elide: Text.ElideRight
          renderType: Text.NativeRendering
        }
      }
    }

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: if (regionRow.pop) regionRow.pop.mullvadRegionIndex = regionRow.rowIndex
      onClicked: if (regionRow.pop) regionRow.pop.chooseExitNode(regionRow.peer)
    }
  }

  // One machine on the tailnet. Upstream hangs the copy menu off the button in
  // a Controls Popup; this file has no Controls anywhere — a Controls Popup
  // drags a style in that would match nothing else here — so the menu expands
  // inside the row instead, the way NetRow's passphrase prompt does.
  component TsPeerRow: Item {
    id: peerRow
    property var pop: null
    property var peer: null
    property int rowIndex: 0

    readonly property string peerName: peer
      ? String(peer.DisplayName || peer.HostName || "Unknown") : "Unknown"
    readonly property string peerIp: peer && peer.TailscaleIPs && peer.TailscaleIPs.length > 0
      ? String(peer.TailscaleIPs[0]) : ""
    readonly property string peerIpv6: peer && peer.TailscaleIPv6 && peer.TailscaleIPv6.length > 0
      ? String(peer.TailscaleIPv6[0] || "") : ""
    readonly property string peerDns: peer ? String(peer.DNSName || "") : ""

    readonly property var copyOptions: peerRow.pop ? peerRow.pop.copyOptionsFor(peer) : []

    readonly property bool hasCursor: peerRow.pop && peerRow.pop.cursorActive
      && peerRow.pop.focusSection === "peers" && peerRow.pop.peerIndex === rowIndex
    readonly property bool menuOpen: peerRow.pop && peerRow.pop.copyMenuPeer === rowIndex

    Layout.fillWidth: true
    implicitHeight: body.height + (menuOpen ? menu.implicitHeight + 4 : 0)

    onHasCursorChanged: if (hasCursor && peerRow.pop) peerRow.pop.ensureVisible(peerRow)

    function openCopyMenu() {
      if (copyOptions.length === 0 || !peerRow.pop) return
      peerRow.pop.openCopyMenu(peerRow.rowIndex)
    }

    function copyOption(kind) {
      if (kind === "name")      tailscale.copyPeerName(peerRow.peer)
      else if (kind === "dns")  tailscale.copyPeerDnsName(peerRow.peer)
      else if (kind === "ipv6") tailscale.copyToClipboard(peerRow.peerIpv6)
      else if (kind === "ip")   tailscale.copyPeerIp(peerRow.peer)
      if (peerRow.pop) peerRow.pop.closeCopyMenu()
    }

    TsSurface {
      id: body
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: parent.top
      height: Math.max(peerCol.implicitHeight, 22) + 12
      hasCursor: peerRow.hasCursor
      current: peerRow.menuOpen

      MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onContainsMouseChanged: if (containsMouse && peerRow.pop) peerRow.pop.setPeerCursor(peerRow.rowIndex)
      }

      RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 10
        anchors.rightMargin: 8
        spacing: 8

        Text {
          text: tailscale.osIcon(peerRow.peer ? peerRow.peer.OS : "")
          font.family: shell.fontFamily
          font.pixelSize: shell.iconSize
          color: shell.foreground
          Layout.alignment: Qt.AlignVCenter
          renderType: Text.NativeRendering
        }

        ColumnLayout {
          id: peerCol
          Layout.fillWidth: true
          spacing: 1

          Text {
            Layout.fillWidth: true
            text: peerRow.peerName
            font.family: shell.fontFamily
            font.pixelSize: shell.fontBody
            color: shell.foreground
            elide: Text.ElideRight
            renderType: Text.NativeRendering
          }
          Text {
            Layout.fillWidth: true
            text: {
              const parts = []
              if (peerRow.peerIp !== "")  parts.push(peerRow.peerIp)
              if (peerRow.peerDns !== "") parts.push(peerRow.peerDns)
              return parts.join(" · ")
            }
            font.family: shell.fontFamily
            font.pixelSize: shell.fontCaption
            color: Qt.darker(shell.foreground, 1.55)
            elide: Text.ElideRight
            renderType: Text.NativeRendering
          }
        }

        PanelActionButton {
          glyph: "󰒊"
          visible: tailscale.canSendFiles(peerRow.peer)
          Layout.alignment: Qt.AlignVCenter
          onClicked: if (peerRow.pop) peerRow.pop.sendPeerFile(peerRow.peer)
        }

        PanelActionButton {
          glyph: "󰆏"
          visible: peerRow.copyOptions.length > 0
          Layout.alignment: Qt.AlignVCenter
          onClicked: peerRow.openCopyMenu()
        }
      }
    }

    // The copy menu: one row per thing worth copying, in Omarchy's order —
    // name, DNS name, IPv6, IPv4.
    ColumnLayout {
      id: menu
      visible: peerRow.menuOpen
      anchors.left: parent.left
      anchors.right: parent.right
      anchors.top: body.bottom
      anchors.topMargin: 4
      anchors.leftMargin: 22
      spacing: 2

      Repeater {
        model: peerRow.menuOpen ? peerRow.copyOptions : []

        TsSurface {
          id: choice
          required property var modelData
          required property int index

          Layout.fillWidth: true
          implicitHeight: shell.fontBody + 12
          hasCursor: peerRow.pop && peerRow.pop.copyIndex === index

          RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 8

            Text {
              Layout.fillWidth: true
              text: String(choice.modelData.label || "")
              font.family: shell.fontFamily
              font.pixelSize: shell.fontBodySmall
              color: shell.foreground
              elide: Text.ElideRight
              renderType: Text.NativeRendering
            }
            Text {
              text: "󰆏"
              font.family: shell.fontFamily
              font.pixelSize: shell.fontBodySmall
              color: Qt.darker(shell.foreground, 1.55)
              renderType: Text.NativeRendering
            }
          }

          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: if (peerRow.pop) peerRow.pop.copyIndex = choice.index
            onClicked: peerRow.copyOption(String(choice.modelData.kind || ""))
          }
        }
      }
    }
  }

  // The bar module. Left click opens the panel, right toggles the radio,
  // middle refreshes — Omarchy's three bindings.
  component Tailscale: Item {
    id: tsMod

    // Never hidden the way the AirPods module is: an absent CLI is a state the
    // panel explains, and upstream keeps the icon in the bar for it.
    Layout.preferredHeight: shell.barSize
    Layout.leftMargin: shell.iconGap
    Layout.rightMargin: shell.iconGap
    implicitWidth: shell.iconSize
    implicitHeight: shell.barSize
    opacity: tailscale.active ? 1 : 0.5

    TailscaleIcon {
      anchors.centerIn: parent
      // The dots run edge to edge where a glyph's ink sits inside its em box,
      // so the mark takes a size under the glyphs' to read at the same height.
      iconSize: shell.iconSize - 4
      color: shell.foreground
      badgeColor: shell.urgent
      badgeTextColor: shell.background
      crossed: !tailscale.active && !tailscale.needsLogin
      warning: tailscale.needsLogin
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
      cursorShape: Qt.PointingHandCursor
      onClicked: mouse => {
        if (mouse.button === Qt.RightButton) tailscale.toggleTailscale()
        else if (mouse.button === Qt.MiddleButton) tailscale.refresh(true)
        else shell.togglePanel("tailscale", tsMod)
      }
    }

    PopupWindow {
      id: tsPop
      visible: shell.openPanel === "tailscale" && shell.onActiveScreen(tsMod)
      grabFocus: true
      onClosed: shell.notePanelClosed()
      color: "transparent"
      implicitWidth: 380
      implicitHeight: Math.min(tsCol.implicitHeight + 34, 560)
      anchor.item: tsMod
      anchor.rect: shell.floatPanels
        ? shell.centerRect(tsMod, tsPop.implicitWidth, tsPop.implicitHeight)
        : Qt.rect(0, 0, tsMod.width, tsMod.height)
      anchor.edges:   shell.floatPanels ? (Edges.Top | Edges.Left) : Edges.Bottom
      anchor.gravity: shell.floatPanels ? (Edges.Bottom | Edges.Right) : Edges.Bottom

      // ---- cursor state ----------------------------------------------------
      // One cursor walks the whole panel: `focusSection` says which list it is
      // in, and that list's own index says where. It only becomes visible once
      // a key is pressed, so opening the panel with the mouse shows no ring.
      property string focusSection: "header"
      property int  accountIndex: 0
      property int  peerIndex: 0
      property int  exitNodeIndex: 0
      property int  mullvadRegionIndex: 0
      property bool cursorActive: false
      property int  copyMenuPeer: -1        // -1 = closed
      property int  copyIndex: 0
      property bool mullvadPickerOpen: false
      property string mullvadQuery: ""
      property int  phraseIndex: 0

      // Omarchy's hero patter, shown in place of a status line while connected.
      readonly property var activePhrases: [
        "Encrypting connections", "Sending secrets", "Guarding wires",
        "Braiding packets", "Polishing tunnels", "Hiding routes",
        "Sealing ports", "Sorting tailnets", "Shuffling keys",
        "Watching machines"
      ]

      readonly property bool showConnections: tailscale.accounts.length > 1
        || tailscale.accountsAccessDenied
      readonly property bool showPeers: tailscale.active && tailscale.peers.length > 0
      readonly property bool showExitNodes: tailscale.active
        && (exitNodes.length > 0 || tailscale.mullvadRegions.length > 0)

      // Tailnet exit nodes first, then whichever Mullvad regions are live or
      // recently used, then the row that opens the full region picker.
      readonly property var exitNodes: {
        const nodes = []
        for (let i = 0; i < tailscale.tailnetExitNodes.length; i++)
          nodes.push(tailscale.tailnetExitNodes[i])
        const recents = recentMullvadNodes()
        for (let j = 0; j < recents.length; j++) nodes.push(recents[j])
        if (tailscale.mullvadRegions.length > 0)
          nodes.push({ id: "mullvad:add", AddMullvad: true, DisplayName: "Choose Mullvad region" })
        return nodes
      }

      readonly property var filteredMullvadRegions: {
        const query = String(mullvadQuery || "").trim().toLowerCase()
        const result = []
        for (let i = 0; i < tailscale.mullvadRegions.length; i++) {
          const node = tailscale.mullvadRegions[i]
          const label = (String(node.City || "") + " " + String(node.Country || "")).toLowerCase()
          if (query === "" || label.indexOf(query) !== -1) result.push(node)
        }
        return result
      }

      function recentMullvadNodes() {
        const nodes = []
        const seen = {}
        // Whatever is live comes first whether or not it was ever "recent".
        for (let a = 0; a < tailscale.mullvadRegions.length && nodes.length < 5; a++) {
          const live = tailscale.mullvadRegions[a]
          const liveKey = mullvadRegionKey(live)
          if (live.ExitNode === true && liveKey !== "" && !seen[liveKey]) {
            nodes.push(live)
            seen[liveKey] = true
          }
        }
        for (let i = 0; i < tailscale.recentMullvadRegions.length && nodes.length < 5; i++) {
          const region = String(tailscale.recentMullvadRegions[i] || "")
          if (region === "" || seen[region]) continue
          const node = mullvadRegionNode(region)
          if (node) {
            nodes.push(node)
            seen[region] = true
          }
        }
        return nodes
      }

      function mullvadRegionKey(node) {
        if (!node) return ""
        const country = String(node.Country || "")
        const city = String(node.City || "")
        if (country === "" || city === "") return ""
        return country + "\n" + city
      }

      function mullvadRegionNode(region) {
        for (let i = 0; i < tailscale.mullvadRegions.length; i++) {
          const node = tailscale.mullvadRegions[i]
          if (mullvadRegionKey(node) === String(region || "")) return node
          if (String(node.Country || "") === String(region || "")) return node
        }
        return null
      }

      function mullvadRegionTitle(peer) {
        if (!peer) return "Unknown"
        const city = String(peer.City || "").trim()
        const country = String(peer.Country || "").trim()
        if (city === "" || city === "Any") return country || String(peer.DisplayName || "Unknown")
        return city
      }

      function chooseExitNode(peer) {
        if (!peer) return
        if (peer.AddMullvad === true) {
          mullvadPickerOpen = !mullvadPickerOpen
          mullvadRegionIndex = 0
          if (mullvadPickerOpen) Qt.callLater(() => mullvadSearch.forceActiveFocus())
          else Qt.callLater(() => keyCatcher.forceActiveFocus())
          return
        }
        if (peer.Mullvad === true) tailscale.rememberMullvadRegion(mullvadRegionKey(peer))
        tailscale.setExitNode(peer)
        mullvadPickerOpen = false
        Qt.callLater(() => keyCatcher.forceActiveFocus())
      }

      function selectedPeer() {
        if (tailscale.peers.length === 0) return null
        return tailscale.peers[Math.max(0, Math.min(peerIndex, tailscale.peers.length - 1))]
      }

      function selectedExitNode() {
        if (exitNodes.length === 0) return null
        return exitNodes[Math.max(0, Math.min(exitNodeIndex, exitNodes.length - 1))]
      }

      function selectedMullvadRegion() {
        if (filteredMullvadRegions.length === 0) return null
        return filteredMullvadRegions[Math.max(0, Math.min(mullvadRegionIndex, filteredMullvadRegions.length - 1))]
      }

      function selectedAccount() {
        if (tailscale.accounts.length === 0) return null
        return tailscale.accounts[Math.max(0, Math.min(accountIndex, tailscale.accounts.length - 1))]
      }

      // Clamp every index to its list, and move the cursor out of any section
      // that has just gone away — a poll can empty one under it at any moment.
      function ensureCursor() {
        if (accountIndex >= tailscale.accounts.length)
          accountIndex = Math.max(0, tailscale.accounts.length - 1)
        if (peerIndex >= tailscale.peers.length)
          peerIndex = Math.max(0, tailscale.peers.length - 1)
        if (exitNodeIndex >= exitNodes.length)
          exitNodeIndex = Math.max(0, exitNodes.length - 1)
        if (mullvadRegionIndex >= filteredMullvadRegions.length)
          mullvadRegionIndex = Math.max(0, filteredMullvadRegions.length - 1)
        if (focusSection === "auth" && !tailscale.accountsAccessDenied)
          focusSection = tailscale.accounts.length > 1 ? "accounts"
            : (showExitNodes ? "exitNodes" : (showPeers ? "peers" : "header"))
        if (focusSection === "accounts" && tailscale.accounts.length <= 1)
          focusSection = tailscale.accountsAccessDenied ? "auth"
            : (showExitNodes ? "exitNodes" : (showPeers ? "peers" : "header"))
        if (focusSection === "peers" && !showPeers)
          focusSection = showExitNodes ? "exitNodes"
            : (tailscale.accountsAccessDenied ? "auth"
              : (tailscale.accounts.length > 1 ? "accounts" : "header"))
        if (focusSection === "exitNodes" && !showExitNodes)
          focusSection = showPeers ? "peers"
            : (tailscale.accountsAccessDenied ? "auth"
              : (tailscale.accounts.length > 1 ? "accounts" : "header"))
      }

      function moveCursor(dy) {
        cursorActive = true
        ensureCursor()
        if (dy !== 0) {
          if (focusSection === "header") {
            if (dy > 0) {
              if (tailscale.accountsAccessDenied) focusSection = "auth"
              else if (tailscale.accounts.length > 1) focusSection = "accounts"
              else if (showExitNodes) focusSection = "exitNodes"
              else if (showPeers) focusSection = "peers"
            }
          } else if (focusSection === "auth") {
            if (dy < 0) focusSection = "header"
            else if (tailscale.accounts.length > 1) focusSection = "accounts"
            else if (showExitNodes) focusSection = "exitNodes"
            else if (showPeers) focusSection = "peers"
          } else if (focusSection === "accounts") {
            if (dy < 0) {
              if (accountIndex <= 0) focusSection = tailscale.accountsAccessDenied ? "auth" : "header"
              else accountIndex--
            } else {
              if (accountIndex < tailscale.accounts.length - 1) accountIndex++
              else if (showExitNodes) focusSection = "exitNodes"
              else if (showPeers) focusSection = "peers"
            }
          } else if (focusSection === "exitNodes") {
            if (dy < 0) {
              if (exitNodeIndex <= 0)
                focusSection = tailscale.accounts.length > 1 ? "accounts"
                  : (tailscale.accountsAccessDenied ? "auth" : "header")
              else exitNodeIndex--
            } else if (exitNodeIndex < exitNodes.length - 1) {
              exitNodeIndex++
            } else if (showPeers) {
              focusSection = "peers"
            }
          } else if (focusSection === "peers") {
            if (dy < 0) {
              if (peerIndex <= 0)
                focusSection = showExitNodes ? "exitNodes"
                  : (tailscale.accounts.length > 1 ? "accounts"
                    : (tailscale.accountsAccessDenied ? "auth" : "header"))
              else peerIndex--
            } else if (peerIndex < tailscale.peers.length - 1) {
              peerIndex++
            }
          }
        }
        ensureCursor()
      }

      function activateCursor() {
        ensureCursor()
        if (focusSection === "header")        tailscale.toggleTailscale()
        else if (focusSection === "auth")     tailscale.authorizeTailscaleOperator()
        else if (focusSection === "accounts") {
          const account = selectedAccount()
          if (account) tailscale.switchAccount(account.id)
        }
        else if (focusSection === "exitNodes") chooseExitNode(selectedExitNode())
        else if (focusSection === "peers")     openCopyMenu(peerIndex)
      }

      function setPeerCursor(index)     { cursorActive = true; focusSection = "peers";     peerIndex = index }
      function setExitNodeCursor(index) { cursorActive = true; focusSection = "exitNodes"; exitNodeIndex = index }
      function setAccountCursor(index)  { cursorActive = true; focusSection = "accounts";  accountIndex = index }
      function setAuthCursor()          { cursorActive = true; focusSection = "auth" }
      function setHeaderCursor()        { cursorActive = true; focusSection = "header" }

      // Name, DNS name, IPv6, IPv4 — Omarchy's order, skipping whatever this
      // peer does not have.
      function copyOptionsFor(peer) {
        if (!peer) return []
        const options = []
        const name = String(peer.DisplayName || peer.HostName || "")
        const dns  = String(peer.DNSName || "")
        const ipv6 = peer.TailscaleIPv6 && peer.TailscaleIPv6.length > 0
          ? String(peer.TailscaleIPv6[0] || "") : ""
        const ip   = peer.TailscaleIPs && peer.TailscaleIPs.length > 0
          ? String(peer.TailscaleIPs[0] || "") : ""
        if (name !== "") options.push({ kind: "name", label: name })
        if (dns  !== "") options.push({ kind: "dns",  label: dns })
        if (ipv6 !== "") options.push({ kind: "ipv6", label: ipv6 })
        if (ip   !== "") options.push({ kind: "ip",   label: ip })
        return options
      }

      readonly property var copyMenuOptions:
        copyOptionsFor(copyMenuPeer >= 0 ? tailscale.peers[copyMenuPeer] : null)

      function copyCurrentOption() {
        const options = copyMenuOptions
        if (options.length === 0) return
        const option = options[Math.max(0, Math.min(copyIndex, options.length - 1))]
        const peer = tailscale.peers[copyMenuPeer]
        if (option.kind === "name")      tailscale.copyPeerName(peer)
        else if (option.kind === "dns")  tailscale.copyPeerDnsName(peer)
        else if (option.kind === "ipv6") tailscale.copyToClipboard(option.label)
        else if (option.kind === "ip")   tailscale.copyPeerIp(peer)
        closeCopyMenu()
      }

      function openCopyMenu(index) {
        const peer = tailscale.peers[index]
        if (!peer) return
        copyMenuPeer = copyMenuPeer === index ? -1 : index
        copyIndex = 0
      }

      function closeCopyMenu() { copyMenuPeer = -1; copyIndex = 0 }

      function moveCopyCursor(delta, count) {
        if (count <= 0) return
        copyIndex = Math.max(0, Math.min(count - 1, copyIndex + delta))
      }

      function moveMullvadRegionCursor(delta) {
        if (filteredMullvadRegions.length === 0) return
        cursorActive = true
        mullvadRegionIndex = Math.max(0, Math.min(filteredMullvadRegions.length - 1,
                                                  mullvadRegionIndex + delta))
      }

      // The file picker takes over from here, so get the panel out of the way.
      function sendPeerFile(peer) {
        if (!tailscale.canSendFiles(peer)) return
        tailscale.sendFile(peer)
        shell.openPanel = ""
      }

      function ensureVisible(item) {
        if (!item) return
        Qt.callLater(() => {
          if (!item) return
          const margin = 6
          const top = item.mapToItem(tsFlick.contentItem, 0, 0).y
          const bottom = top + item.height
          const viewTop = tsFlick.contentY
          const viewBottom = viewTop + tsFlick.height
          const maxY = Math.max(0, tsFlick.contentHeight - tsFlick.height)
          if (top < viewTop + margin) tsFlick.contentY = Math.max(0, top - margin)
          else if (bottom > viewBottom - margin)
            tsFlick.contentY = Math.min(maxY, bottom + margin - tsFlick.height)
        })
      }

      onVisibleChanged: {
        if (visible) {
          cursorActive = false
          focusSection = "header"
          closeCopyMenu()
          mullvadPickerOpen = false
          mullvadQuery = ""
          tsFlick.contentY = 0
          tailscale.refresh(true)
          Qt.callLater(() => keyCatcher.forceActiveFocus())
        }
      }

      onShowConnectionsChanged: ensureCursor()
      onShowPeersChanged: ensureCursor()
      onShowExitNodesChanged: ensureCursor()

      Connections {
        target: tailscale
        function onPeersChanged()   { tsPop.ensureCursor() }
        function onAccountsChanged() { tsPop.ensureCursor() }
        function onAccountsAccessDeniedChanged() { tsPop.ensureCursor() }
      }

      Timer {
        id: phraseTimer
        interval: 2800
        running: tsPop.visible && tailscale.active
        repeat: true
        onTriggered: phraseSwap.restart()
      }

      SequentialAnimation {
        id: phraseSwap
        PropertyAnimation {
          target: tsHero; property: "statusOpacity"
          to: 0.0; duration: 180; easing.type: Easing.OutQuad
        }
        ScriptAction {
          script: tsPop.phraseIndex = (tsPop.phraseIndex + 1) % tsPop.activePhrases.length
        }
        PropertyAnimation {
          target: tsHero; property: "statusOpacity"
          to: 1.0; duration: 260; easing.type: Easing.InQuad
        }
      }

      PanelFrame {}

      // Everything below hangs off this so the panel has one keyboard owner.
      // The Mullvad search field takes focus while it is open and hands it back
      // on escape.
      FocusScope {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        Keys.onPressed: event => {
          const copyCount = tsPop.copyMenuOptions.length

          if (event.key === Qt.Key_Escape) {
            if (tsPop.copyMenuPeer >= 0) tsPop.closeCopyMenu()
            else if (tsPop.mullvadPickerOpen) tsPop.mullvadPickerOpen = false
            else shell.openPanel = ""
            event.accepted = true
            return
          }

          // While the copy menu is open it owns the cursor keys.
          if (tsPop.copyMenuPeer >= 0) {
            if (event.key === Qt.Key_Down || event.text === "j") {
              tsPop.moveCopyCursor(1, copyCount); event.accepted = true; return
            }
            if (event.key === Qt.Key_Up || event.text === "k") {
              tsPop.moveCopyCursor(-1, copyCount); event.accepted = true; return
            }
            if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
                || event.key === Qt.Key_Space) {
              tsPop.copyCurrentOption(); event.accepted = true; return
            }
          }

          if (event.key === Qt.Key_Down || event.text === "j") {
            if (!tsPop.cursorActive) tsPop.cursorActive = true
            else tsPop.moveCursor(1)
            event.accepted = true; return
          }
          if (event.key === Qt.Key_Up || event.text === "k") {
            if (!tsPop.cursorActive) tsPop.cursorActive = true
            else tsPop.moveCursor(-1)
            event.accepted = true; return
          }
          if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter
              || event.key === Qt.Key_Space) {
            if (tsPop.cursorActive) tsPop.activateCursor()
            else tsPop.cursorActive = true
            event.accepted = true; return
          }

          const t = event.text.toLowerCase()
          if (t === "t")      { tailscale.toggleTailscale(); event.accepted = true }
          else if (t === "r") { tailscale.refresh(true);     event.accepted = true }
          else if (t === "c") { tailscale.copyPeerIp(tsPop.selectedPeer());      event.accepted = true }
          else if (t === "n") { tailscale.copyPeerName(tsPop.selectedPeer());    event.accepted = true }
          else if (t === "d") { tailscale.copyPeerDnsName(tsPop.selectedPeer()); event.accepted = true }
          else if (t === "s") { tsPop.sendPeerFile(tsPop.selectedPeer());        event.accepted = true }
          else if (t === "q") { shell.openPanel = "";                            event.accepted = true }
        }

        Flickable {
          id: tsFlick
          anchors.fill: parent
          anchors.topMargin: 20
          anchors.bottomMargin: 14
          anchors.leftMargin: 14
          anchors.rightMargin: 14
          contentWidth: width
          contentHeight: tsCol.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds
          flickableDirection: Flickable.VerticalFlick
          interactive: contentHeight > height

          ColumnLayout {
            id: tsCol
            width: tsFlick.width
            spacing: 14

            // ---- hero ------------------------------------------------------
            Item {
              Layout.fillWidth: true
              implicitHeight: tsHero.implicitHeight

              PanelHero {
                id: tsHero
                anchors.left: parent.left
                anchors.right: tsSwitch.left
                anchors.rightMargin: 10
                title: tailscale.installed ? (tailscale.selfName || "Tailscale") : "Tailscale"
                status: tailscale.active
                  ? tsPop.activePhrases[tsPop.phraseIndex % tsPop.activePhrases.length]
                  : (tailscale.installed ? tailscale.statusText : "not installed")
                dimmed: !tailscale.active
                mark: Component {
                  TailscaleIcon {
                    iconSize: shell.fontDisplay
                    color: tailscale.active ? shell.foreground : Qt.darker(shell.foreground, 1.55)
                    badgeColor: shell.urgent
                    badgeTextColor: shell.background
                    crossed: !tailscale.active && !tailscale.needsLogin
                    warning: tailscale.needsLogin
                  }
                }
              }

              // The header's only cursor target. The service flips `active`
              // optimistically, so the knob throws the instant you click it.
              ToggleSwitch {
                id: tsSwitch
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                visible: tailscale.installed
                on: tailscale.active
                onToggled: tailscale.toggleTailscale()

                // The keyboard cursor lands on the switch, not on the hero.
                Rectangle {
                  anchors.fill: parent
                  anchors.margins: -3
                  visible: tsPop.cursorActive && tsPop.focusSection === "header"
                    && tailscale.installed
                  radius: height / 2
                  color: "transparent"
                  border.width: 1
                  border.color: shell.accent
                }

                HoverHandler { onHoveredChanged: if (hovered) tsPop.setHeaderCursor() }
              }
            }

            // ---- status line -----------------------------------------------
            Text {
              Layout.fillWidth: true
              visible: tailscale.actionStatus !== "" || tailscale.lastError !== ""
              text: tailscale.actionStatus !== "" ? tailscale.actionStatus : tailscale.lastError
              color: tailscale.lastError !== "" && tailscale.actionStatus === ""
                ? shell.urgent : Qt.darker(shell.foreground, 1.55)
              font.family: shell.fontFamily
              font.pixelSize: shell.fontBodySmall
              wrapMode: Text.WordWrap
              renderType: Text.NativeRendering
            }

            PanelEmpty {
              visible: !tailscale.installed
              text: "Tailscale CLI is not installed or not on PATH."
            }

            // ---- connections -----------------------------------------------
            PanelSeparator { visible: tsPop.showConnections }

            PanelSectionHeader {
              visible: tsPop.showConnections
              text: "CONNECTIONS"
            }

            TsAuthRow {
              visible: tailscale.accountsAccessDenied
              pop: tsPop
            }

            Repeater {
              model: tsPop.showConnections ? tailscale.accounts : []
              TsAccountRow {
                required property var modelData
                required property int index
                pop: tsPop
                account: modelData
                rowIndex: index
              }
            }

            // ---- exit nodes ------------------------------------------------
            PanelSeparator { visible: tsPop.showExitNodes }

            PanelSectionHeader {
              visible: tsPop.showExitNodes
              text: "EXIT NODES"
            }

            Repeater {
              model: tsPop.showExitNodes ? tsPop.exitNodes : []
              TsExitNodeRow {
                required property var modelData
                required property int index
                pop: tsPop
                peer: modelData
                rowIndex: index
              }
            }

            // The region picker, open only while the "Choose Mullvad region"
            // row is toggled on.
            Rectangle {
              Layout.fillWidth: true
              visible: tsPop.mullvadPickerOpen
              implicitHeight: shell.fontBody + 14
              radius: 5
              color: shell.selection

              TextInput {
                id: mullvadSearch
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                font.family: shell.fontFamily
                font.pixelSize: shell.fontBodySmall
                color: shell.foreground
                selectionColor: shell.accent
                clip: true
                onTextChanged: {
                  tsPop.mullvadQuery = text
                  tsPop.mullvadRegionIndex = 0
                }
                Keys.onEscapePressed: {
                  tsPop.mullvadPickerOpen = false
                  text = ""
                  keyCatcher.forceActiveFocus()
                }
                Keys.onDownPressed: tsPop.moveMullvadRegionCursor(1)
                Keys.onUpPressed: tsPop.moveMullvadRegionCursor(-1)
                Keys.onReturnPressed: tsPop.chooseExitNode(tsPop.selectedMullvadRegion())
                Keys.onEnterPressed:  tsPop.chooseExitNode(tsPop.selectedMullvadRegion())

                Text {
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.left: parent.left
                  visible: mullvadSearch.text.length === 0
                  text: "Search regions"
                  font: mullvadSearch.font
                  color: shell.muted
                  renderType: Text.NativeRendering
                }
              }
            }

            PanelEmpty {
              visible: tsPop.mullvadPickerOpen && tsPop.filteredMullvadRegions.length === 0
              text: "No Mullvad regions found."
            }

            Repeater {
              model: tsPop.mullvadPickerOpen ? tsPop.filteredMullvadRegions : []
              TsMullvadRow {
                required property var modelData
                required property int index
                pop: tsPop
                peer: modelData
                rowIndex: index
              }
            }

            // ---- machines --------------------------------------------------
            PanelSeparator { visible: tailscale.installed && tailscale.active }

            PanelSectionHeader {
              visible: tailscale.installed && tailscale.active
              text: "MACHINES"
            }

            PanelEmpty {
              visible: tailscale.installed && tailscale.active && tailscale.peers.length === 0
              text: "No machines found on this tailnet."
            }

            Repeater {
              model: tsPop.showPeers ? tailscale.peers : []
              TsPeerRow {
                required property var modelData
                required property int index
                pop: tsPop
                peer: modelData
                rowIndex: index
              }
            }
          }
        }
      }
    }
  }

  // Right click toggles the radio. A connected device that reports a battery
  // shows it, which is as close as one module gets to README's AirPods entry:
  // per-bud levels are not something BlueZ exposes.
  // Twingate VPN. Replaces the Waybar custom/twingate module and its
  // Twingate.sh helper: the bar glyph opens a panel built from the same pieces
  // as the Bluetooth and Tailscale ones, instead of a rofi password prompt and
  // notify-send toasts.
  //
  // Starting and stopping the service is plain `systemctl`, which systemd
  // authorizes through polkit. dotfiles/polkit/50-twingate.rules (installed
  // by scripts/install-twingate.sh) allows exactly that unit and those verbs
  // without a password; without the rule the shell's polkit agent asks.
  // Everything else, including `twingate auth` for a locked resource, runs
  // as the user.
  //
  // `twingate status` is only asked while the service is up. Run against a
  // stopped service it spawns twingate-notifier, which finds no auth.sock,
  // posts an urgent "Offline" notification and exits — once per poll. The CLI
  // itself decides "not-running" from systemctl, so that is asked first.
  //
  // Bar: left click opens the panel, right click connects or disconnects.
  // Hidden when the twingate CLI is not installed.
  component Twingate: Text {
    id: tgMod

    property bool   installed: false
    // twingate status, as reported: online | offline | authenticating |
    // connecting | not-running. "" until the first probe lands.
    property string status: ""
    property string authUrl: ""              // printed by status while authenticating
    property var    resources: []            // [{ name, address, alias, auth, locked }]
    property bool   resourcesLoaded: false
    property string busy: ""                 // label of the running action, "" when idle
    property string lastError: ""
    property bool   openedAuth: true         // false only right after our own connect

    readonly property bool serviceUp: status !== "" && status !== "not-running"
    readonly property bool online: status === "online"
    readonly property bool pending: status === "authenticating" || status === "connecting"
      || busy !== ""

    onInstalledChanged: shell.twingateInstalled = installed

    visible: installed
    Layout.preferredHeight: shell.barSize
    Layout.leftMargin: shell.iconGap
    Layout.rightMargin: shell.iconGap
    // Resolved by name out of the font: md-shield_lock, md-shield_sync and
    // md-shield_off_outline. Waybar used U+F0583, which is md-walk.
    text: online && busy === "" ? "󰦝" : pending ? "󱆢" : "󰦜"
    opacity: serviceUp || busy !== "" ? 1 : 0.5
    font.family: shell.fontFamily
    font.pixelSize: shell.iconSize
    color: pending ? shell.accent : shell.foreground
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering

    function statusLabel() {
      if (busy !== "") return busy
      switch (status) {
        case "online":         return "connected"
        case "authenticating": return "sign in required"
        case "connecting":     return "connecting"
        case "offline":        return "disconnected"
        case "not-running":    return "off"
      }
      return status || "checking"
    }

    // `twingate resources` prints a table padded with runs of spaces, so a
    // column is anything between two-or-more-space gaps. The header row and
    // any rule lines are dropped; a resource whose auth column asks for it is
    // marked locked, which is what makes its row start `twingate auth`.
    function parseResources(text) {
      const out = []
      for (const raw of String(text || "").split("\n")) {
        const line = raw.replace(/\x1B\[[0-9;]*[mK]/g, "").trim()
        if (line === "" || /^[-─=+\s|]+$/.test(line)) continue
        const cols = line.split(/\s{2,}/)
        if (/^resource/i.test(cols[0])) continue
        if (cols.length < 2) continue
        const auth = cols.length > 3 ? cols[cols.length - 1] : ""
        out.push({
          name: cols[0],
          address: cols[1] || "",
          alias: cols.length > 3 ? cols[2] : "",
          auth: auth,
          locked: /required|expired|locked|not auth/i.test(auth)
        })
      }
      return out
    }

    function refresh() {
      if (!tgProbe.running) tgProbe.running = true
      if (online && tgPop.visible && !tgRes.running) tgRes.running = true
    }

    function act(label, command) {
      if (tgAction.running) return
      lastError = ""
      busy = label
      tgAction.command = command
      tgAction.running = true
    }

    // The same two commands Twingate.sh ran under sudo. Starting the service is
    // enough to connect; if the network wants a sign-in, status reports
    // "authenticating" with the URL, and the probe opens it once.
    function connect() {
      openedAuth = false
      act("connecting", ["systemctl", "start", "twingate.service"])
    }
    function disconnect() {
      act("disconnecting", ["systemctl", "stop", "twingate.service"])
    }
    function toggle()     { serviceUp ? disconnect() : connect() }
    function authorize(name) { act("authenticating", ["twingate", "auth", name]) }
    function openAuth() { if (authUrl !== "") Quickshell.execDetached(["xdg-open", authUrl]) }

    Process {
      id: tgProbe
      command: ["sh", "-c",
        "command -v twingate >/dev/null 2>&1 || { echo absent; exit 0; }; "
        + "systemctl is-active --quiet twingate.service || { echo not-running; exit 0; }; "
        + "twingate -d status 2>&1"]
      stdout: StdioCollector {
        onStreamFinished: {
          const out = text.trim()
          tgMod.installed = out !== "absent"
          if (!tgMod.installed) return
          const first = (out.split("\n")[0] || "").trim().toLowerCase()
          tgMod.status = /online/.test(first) ? "online"
            : /authenticat/.test(first) ? "authenticating"
            : /connecting/.test(first) ? "connecting"
            : /not.running/.test(first) ? "not-running"
            : /offline|disconnected/.test(first) ? "offline"
            : first
          const url = out.match(/https?:\/\/\S+/)
          tgMod.authUrl = url ? url[0] : ""
          if (tgMod.status === "authenticating" && tgMod.authUrl !== "" && !tgMod.openedAuth) {
            tgMod.openedAuth = true
            tgMod.openAuth()
          }
          if (!tgMod.online) { tgMod.resources = []; tgMod.resourcesLoaded = false }
        }
      }
    }

    Process {
      id: tgRes
      command: ["twingate", "-d", "resources"]
      stdout: StdioCollector {
        onStreamFinished: {
          tgMod.resources = tgMod.parseResources(text)
          tgMod.resourcesLoaded = true
        }
      }
    }

    // Faster while the panel is open, so a connect reads as it lands.
    Timer {
      running: true; repeat: true; triggeredOnStart: true
      interval: tgPop.visible ? 2000 : 5000
      onTriggered: tgMod.refresh()
    }

    Process {
      id: tgAction
      stdout: StdioCollector { id: tgActOut; waitForEnd: true }
      stderr: StdioCollector { id: tgActErr; waitForEnd: true }
      onExited: code => {
        // systemctl prints "Access denied" when polkit said no — no rule
        // installed and the prompt dismissed, or no agent to ask at all.
        if (code !== 0) {
          const msg = String(tgActErr.text || tgActOut.text || "").trim().split("\n").pop()
          tgMod.lastError = /access denied|authentication/i.test(msg)
            ? "Not authorized — run scripts/install-twingate.sh"
            : msg || ("twingate exited with " + code)
        }
        tgMod.busy = ""
        tgMod.refresh()
      }
    }

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: mouse => {
        if (mouse.button === Qt.RightButton) tgMod.toggle()
        else shell.togglePanel("twingate", tgMod)
      }
    }

    PopupWindow {
      id: tgPop
      visible: shell.openPanel === "twingate" && shell.onActiveScreen(tgMod)
      grabFocus: true
      onClosed: shell.notePanelClosed()
      onVisibleChanged: if (visible) tgMod.refresh()
      color: "transparent"
      implicitWidth: 380
      implicitHeight: Math.min(tgCol.implicitHeight + 34, 560)
      anchor.item: tgMod
      anchor.rect: shell.floatPanels
        ? shell.centerRect(tgMod, tgPop.implicitWidth, tgPop.implicitHeight)
        : Qt.rect(0, 0, tgMod.width, tgMod.height)
      anchor.edges:   shell.floatPanels ? (Edges.Top | Edges.Left) : Edges.Bottom
      anchor.gravity: shell.floatPanels ? (Edges.Bottom | Edges.Right) : Edges.Bottom

      PanelFrame {}

      ColumnLayout {
        id: tgCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 20
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 14

        Item {
          Layout.fillWidth: true
          implicitHeight: tgHero.implicitHeight

          PanelHero {
            id: tgHero
            anchors.left: parent.left
            anchors.right: tgSwitch.left
            anchors.rightMargin: 10
            glyph: tgMod.text
            title: "Twingate"
            status: tgMod.statusLabel()
            dimmed: !tgMod.serviceUp && tgMod.busy === ""
          }

          ToggleSwitch {
            id: tgSwitch
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            on: tgMod.busy === "connecting" || (tgMod.serviceUp && tgMod.busy !== "disconnecting")
            opacity: tgMod.busy !== "" ? 0.5 : 1
            onToggled: tgMod.toggle()
          }
        }

        PanelSeparator {}

        PanelEmpty {
          visible: tgMod.lastError !== ""
          text: tgMod.lastError
          color: shell.urgent
        }

        PanelEmpty {
          visible: !tgMod.serviceUp && tgMod.busy === ""
          text: "Twingate is off."
        }

        // Sign-in: the one state that needs the browser.
        PanelRow {
          visible: tgMod.status === "authenticating"
          text: "Sign in to your Twingate network"
          trailing: tgMod.authUrl !== "" ? "open browser" : "waiting…"
          current: true
          onClicked: tgMod.openAuth()
        }

        ColumnLayout {
          visible: tgMod.serviceUp
          Layout.fillWidth: true
          spacing: 6
          PanelKV { key: "State";   value: tgMod.statusLabel() }
          PanelKV {
            key: "Resources"
            value: tgMod.online ? String(tgMod.resources.length) : "—"
          }
        }

        PanelSectionHeader {
          visible: tgMod.online
          text: "RESOURCES"
        }

        PanelEmpty {
          visible: tgMod.online && tgMod.resourcesLoaded && tgMod.resources.length === 0
          text: "No resources authorized for this account."
        }
        PanelEmpty {
          visible: tgMod.online && !tgMod.resourcesLoaded
          text: "Loading resources…"
        }

        // A locked resource authenticates on click; any other copies its
        // address, which is the thing you go and paste somewhere.
        Flickable {
          visible: tgMod.online && tgMod.resources.length > 0
          Layout.fillWidth: true
          Layout.preferredHeight: Math.min(contentHeight, 300)
          contentHeight: tgList.implicitHeight
          clip: true
          boundsBehavior: Flickable.StopAtBounds

          ColumnLayout {
            id: tgList
            width: parent.width
            spacing: 2

            Repeater {
              model: tgMod.resources
              PanelRow {
                required property var modelData
                text: modelData.alias || modelData.name
                trailing: modelData.locked ? "󰌾 authenticate" : modelData.address
                current: !modelData.locked
                onClicked: modelData.locked
                  ? tgMod.authorize(modelData.name)
                  : Quickshell.execDetached(["sh", "-c",
                      'printf %s "$1" | wl-copy', "sh", modelData.address])
              }
            }
          }
        }

        Item { implicitHeight: 2 }
      }
    }
  }

  component BluetoothStatus: Text {
    id: btMod
    // defaultAdapter can still be null seconds after login — the adapter shows
    // up on BlueZ's bus after the shell has already started, and this module
    // used to hide itself for as long as that took, which read as "Bluetooth
    // is gone". The model is the more reliable of the two, so fall back to it,
    // and let the probe's hardware check decide visibility instead.
    readonly property var adapter: Bluetooth.defaultAdapter
      ?? (Bluetooth.adapters.values.length > 0 ? Bluetooth.adapters.values[0] : null)
    readonly property bool radioOn: adapter ? adapter.enabled : false
    readonly property var linked: {
      for (const d of Bluetooth.devices.values) if (d.connected) return d
      return null
    }

    visible: !!adapter || shell.btPresent
    Layout.preferredHeight: shell.barSize
    Layout.leftMargin: shell.iconGap
    Layout.rightMargin: shell.iconGap
    text: {
      if (!radioOn) return "󰂲"
      if (!linked) return "󰂯"
      return linked.batteryAvailable
        ? "󰂱 " + Math.round(linked.battery * 100) + "%"
        : "󰂱"
    }
    opacity: radioOn ? 1 : 0.5
    font.family: shell.fontFamily
    font.pixelSize: shell.iconSize
    color: shell.foreground
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: mouse => {
        if (mouse.button === Qt.RightButton) {
          if (btMod.adapter) btMod.adapter.enabled = !btMod.adapter.enabled
        } else {
          shell.togglePanel("bluetooth", btMod)
        }
      }
    }

    PopupWindow {
      id: btPop
      visible: shell.openPanel === "bluetooth" && shell.onActiveScreen(btMod)
      grabFocus: true                       // dismiss on any outside click
      onClosed: shell.notePanelClosed()
      color: "transparent"
      implicitWidth: 380
      implicitHeight: btCol.implicitHeight + 34
      anchor.item: btMod
      anchor.rect: shell.floatPanels
        ? shell.centerRect(btMod, btPop.implicitWidth, btPop.implicitHeight)
        : Qt.rect(0, 0, btMod.width, btMod.height)
      anchor.edges:   shell.floatPanels ? (Edges.Top | Edges.Left)
                                          : Edges.Bottom
      anchor.gravity: shell.floatPanels ? (Edges.Bottom | Edges.Right)
                                          : Edges.Bottom

      // Omarchy scans while its panel is open and stops when it closes, which
      // is what lets its empty state say "Scanning for devices…" and mean it.
      onVisibleChanged: if (btMod.adapter) btMod.adapter.discovering = visible

      // hasHumanName: BlueZ hands back plenty of entries named after their own
      // MAC or a bare UUID. Omarchy drops those; a list of hex strings is worse
      // than a short list.
      function human(d) {
        const n = (d.name || d.deviceName || "").trim()
        if (n === "") return false
        if (/^([0-9A-Fa-f]{2}[:-]){5}[0-9A-Fa-f]{2}$/.test(n)) return false
        if (/^[0-9A-Fa-f-]{16,}$/.test(n)) return false
        return true
      }
      function label(d) { return d.name || d.deviceName || d.address || "Device" }
      function byLabel(a, b) { return btPop.label(a).localeCompare(btPop.label(b)) }

      // deviceLists: connected / known / discovered, each sorted by label.
      readonly property var devConnected: {
        const o = []
        for (const d of Bluetooth.devices.values) if (human(d) && d.connected) o.push(d)
        return o.sort(byLabel)
      }
      readonly property var devKnown: {
        const o = []
        for (const d of Bluetooth.devices.values)
          if (human(d) && !d.connected && (d.paired || d.bonded || d.trusted)) o.push(d)
        return o.sort(byLabel)
      }
      readonly property var devFound: {
        const o = []
        for (const d of Bluetooth.devices.values)
          if (human(d) && !d.connected && !(d.paired || d.bonded || d.trusted)) o.push(d)
        return o.sort(byLabel)
      }

      readonly property string heroStatus: {
        if (!btMod.adapter) return "no adapter"
        if (!btMod.radioOn) return "off"
        if (devConnected.length > 0) return label(devConnected[0])
        return btMod.adapter.discovering ? "scanning" : "on"
      }

      PanelFrame {}

      ColumnLayout {
        id: btCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 20
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 14

        Item {
          Layout.fillWidth: true
          implicitHeight: btHero.implicitHeight

          PanelHero {
            id: btHero
            anchors.left: parent.left
            anchors.right: btSwitch.left
            anchors.rightMargin: 10
            glyph: btMod.radioOn
              ? (btPop.devConnected.length > 0 ? "󰂱" : "󰂯")
              : "󰂲"
            title: "Bluetooth"
            status: btPop.heroStatus
            dimmed: !btMod.radioOn
          }

          ToggleSwitch {
            id: btSwitch
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            on: btMod.radioOn
            onToggled: if (btMod.adapter) btMod.adapter.enabled = !btMod.adapter.enabled
          }
        }

        PanelSeparator { visible: btMod.radioOn }

        PanelEmpty {
          visible: !btMod.adapter
          text: "No Bluetooth adapter."
        }
        PanelEmpty {
          visible: !!btMod.adapter && !btMod.radioOn
          text: "Turn Bluetooth on to scan."
        }
        PanelEmpty {
          visible: btMod.radioOn && btPop.devConnected.length === 0
                   && btPop.devKnown.length === 0 && btPop.devFound.length === 0
          text: "Scanning for devices…"
        }

        PanelSectionHeader {
          visible: btPop.devConnected.length > 0
          text: "Connected"
        }
        Repeater {
          model: btPop.devConnected
          BtRow { required property var modelData; dev: modelData; section: "connected" }
        }

        PanelSeparator {
          visible: btPop.devConnected.length > 0
                   && (btPop.devKnown.length > 0 || btPop.devFound.length > 0)
        }

        PanelSectionHeader {
          visible: btPop.devKnown.length > 0
          text: "Paired"
        }
        Repeater {
          model: btPop.devKnown
          BtRow { required property var modelData; dev: modelData; section: "known" }
        }

        PanelSectionHeader {
          visible: btPop.devFound.length > 0
          text: "Available"
        }
        Repeater {
          model: btPop.devFound
          BtRow { required property var modelData; dev: modelData; section: "found" }
        }
      }
    }
  }

  // Omarchy's wifiIconFor: index = ceil(strength / 20) - 1, clamped 0-4, so the
  // bands are 1-20 / 21-40 / 41-60 / 61-80 / 81-100.
  component Network: Text {
    id: netMod
    readonly property var wifiLadder: ["󰤯","󰤟","󰤢","󰤥","󰤨"]

    Layout.preferredHeight: shell.barSize
    Layout.leftMargin: shell.iconGap
    Layout.rightMargin: shell.iconGap
    text: {
      if (shell.linkKind === "wifi")
        return wifiLadder[Math.max(0, Math.min(4, Math.ceil(shell.linkStrength / 20) - 1))]
      return shell.linkKind === "ethernet" ? "󰈀" : "󰤮"
    }
    opacity: shell.linkKind === "off" ? 0.5 : 1
    font.family: shell.fontFamily
    font.pixelSize: shell.iconSize
    color: shell.foreground
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: shell.togglePanel("network", netMod)
    }

    PopupWindow {
      id: netPop
      visible: shell.openPanel === "network" && shell.onActiveScreen(netMod)
      color: "transparent"
      implicitWidth: 380
      implicitHeight: netCol.implicitHeight + 34
      anchor.item: netMod
      anchor.rect: shell.floatPanels
        ? shell.centerRect(netMod, netPop.implicitWidth, netPop.implicitHeight)
        : Qt.rect(0, 0, netMod.width, netMod.height)
      anchor.edges:   shell.floatPanels ? (Edges.Top | Edges.Left)
                                          : Edges.Bottom
      anchor.gravity: shell.floatPanels ? (Edges.Bottom | Edges.Right)
                                          : Edges.Bottom

      // grabFocus makes this an xdg_popup with a grab, so the compositor
      // dismisses it when you click anywhere else — including into another
      // window — and hands us `closed`. It also gives the passphrase field a
      // keyboard without a separate focus dance.
      grabFocus: true
      onClosed: shell.notePanelClosed()

      property string iface: ""
      property string ip: ""
      property string gateway: ""
      property var    nets: []
      property int    rxRate: 0
      property int    txRate: 0
      property real   rxTotal: 0
      property real   txTotal: 0
      property string ping: "-"
      property int    loss: 0

      property string askSsid: ""       // network awaiting a passphrase
      property string busySsid: ""      // network currently being joined
      property string failSsid: ""      // last network that refused us
      property string failText: ""

      readonly property bool nmcliMode: shell.nmReady

      function human(bytes) {
        if (bytes < 1024) return Math.round(bytes) + " B"
        if (bytes < 1024 * 1024) return (bytes / 1024).toFixed(1) + " KB"
        if (bytes < 1024 * 1024 * 1024) return (bytes / 1048576).toFixed(1) + " MB"
        return (bytes / 1073741824).toFixed(2) + " GB"
      }

      // Rows in display order: the live one first, then grouped by band with a
      // section header when the band changes, strongest first inside a band.
      readonly property var rows: {
        const list = nets.slice().sort((a, b) => {
          if (a.conn !== b.conn) return a.conn ? -1 : 1
          if (a.band !== b.band) return a.band.localeCompare(b.band)
          return b.signal - a.signal
        })
        const out = []
        let band = null
        for (const n of list) {
          if (!n.conn && n.band !== band) {
            band = n.band
            if (band) out.push({ header: true, name: band })
          }
          out.push({ header: false, net: n })
        }
        return out
      }

      function glyphFor(signal) {
        const ladder = ["󰤯", "󰤟", "󰤢", "󰤥", "󰤨"]
        return ladder[Math.max(0, Math.min(4, Math.ceil(signal / 20) - 1))]
      }

      // ---- actions ---------------------------------------------------------
      // Every one of these is argv-only except the passphrase, which goes in on
      // stdin. Omarchy does the same: a secret in argv is readable by any
      // process that can run ps.
      Process {
        id: netAct
        stdout: StdioCollector { onStreamFinished: {} }
        stderr: StdioCollector {
          onStreamFinished: {
            if (text.trim() !== "") netPop.failText = netPop.reason(text)
          }
        }
        onExited: (code, status) => {
          const ssid = netPop.busySsid
          netPop.busySsid = ""
          if (code === 0) {
            netPop.failSsid = ""
            netPop.failText = ""
            netPop.askSsid = ""
          } else {
            netPop.failSsid = ssid
            if (netPop.failText === "") netPop.failText = "Connection failed"
            // Wrong or missing secret: put the prompt back up, as Omarchy's
            // shouldRepromptPassphrase does.
            if (/secret|password|passphrase|auth/i.test(netPop.failText))
              netPop.askSsid = ssid
          }
          if (!scan.running) scan.running = true
        }
      }

      // networkFailureReason: nmcli's wording is not for humans.
      function reason(err) {
        const e = err.toLowerCase()
        if (e.indexOf("secrets were required") !== -1
            || e.indexOf("no secrets") !== -1) return "Wrong password"
        if (e.indexOf("timeout") !== -1) return "Timed out"
        if (e.indexOf("not authorized") !== -1) return "Not authorized"
        if (e.indexOf("no network with ssid") !== -1) return "Network lost"
        return "Connection failed"
      }

      function join(net, psk) {
        busySsid = net.name
        failText = ""
        if (psk !== undefined && psk !== "") {
          // --ask makes nmcli read the secret from stdin instead of argv.
          netAct.command = ["nmcli", "--ask", "device", "wifi", "connect", net.name]
          netAct.stdinEnabled = true
          netAct.running = true
          netAct.write(psk + "\n")
          netAct.stdinEnabled = false          // closing stdin lets nmcli proceed
        } else if (net.saved) {
          netAct.command = ["nmcli", "connection", "up", "id", net.name]
          netAct.running = true
        } else {
          netAct.command = ["nmcli", "device", "wifi", "connect", net.name]
          netAct.running = true
        }
      }

      function leave(net) {
        busySsid = net.name
        netAct.command = ["nmcli", "connection", "down", "id", net.name]
        netAct.running = true
      }

      function forget(net) {
        netAct.command = ["nmcli", "connection", "delete", "id", net.name]
        netAct.running = true
      }

      function activate(net) {
        if (net.conn) { leave(net); return }
        if (net.saved) { join(net); return }
        if (net.sec === "" || net.sec === "--" || /open|none/i.test(net.sec)) { join(net); return }
        askSsid = (askSsid === net.name) ? "" : net.name    // toggle the prompt
      }

      Process {
        id: scan
        command: ["sh", "-c", shell.scanScript]
        stdout: StdioCollector {
          onStreamFinished: {
            const out = []
            const saved = {}
            for (const line of text.split("\n")) {
              const f = line.trim().split("|")
              if (f[0] === "IFACE") netPop.iface = f[1] || ""
              else if (f[0] === "IP") netPop.ip = f[1] || ""
              else if (f[0] === "SAVED") saved[f[1]] = true
              else if (f[0] === "GW") netPop.gateway = f[1] || ""
              else if (f[0] === "RATE") {
                netPop.rxRate = parseInt(f[1]) || 0
                netPop.txRate = parseInt(f[2]) || 0
              }
              else if (f[0] === "TOTAL") {
                netPop.rxTotal = parseFloat(f[1]) || 0
                netPop.txTotal = parseFloat(f[2]) || 0
              }
              else if (f[0] === "PING") {
                netPop.ping = f[1] || "-"
                netPop.loss = parseInt(f[2]) || 0
              }
              else if (f[0] === "NET" && f.length >= 5) {
                const mhz = parseInt(f[5]) || 0
                out.push({
                  conn: f[1] === "1",
                  name: f[2],
                  signal: parseInt(f[3]) || 0,
                  sec: f[4] || "",
                  saved: saved[f[2]] === true,
                  band: mhz === 0 ? "" : (mhz < 3000 ? "2.4 GHz" : (mhz < 6000 ? "5 GHz" : "6 GHz"))
                })
              }
            }
            netPop.nets = out
          }
        }
      }

      Timer {
        running: netPop.visible
        repeat: true
        interval: 8000
        triggeredOnStart: true
        onTriggered: if (!scan.running) scan.running = true
      }

      onVisibleChanged: {
        if (!visible) { askSsid = ""; failText = ""; failSsid = "" }
        else if (shell.nmReady && !rescan.running) rescan.running = true
      }

      PanelFrame {}

      ColumnLayout {
        id: netCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 20
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 14

        Item {
          Layout.fillWidth: true
          implicitHeight: netHero.implicitHeight

          PanelHero {
            id: netHero
            anchors.left: parent.left
            anchors.right: netActions.left
            anchors.rightMargin: 10
            glyph: shell.linkKind === "wifi" ? netPop.glyphFor(shell.linkStrength)
                 : shell.linkKind === "ethernet" ? "󰈀" : "󰤮"
            title: {
              if (shell.linkKind === "ethernet") return "Ethernet"
              for (const n of netPop.nets) if (n.conn) return n.name
              return "Disconnected"
            }
            status: {
              if (shell.linkKind === "off") return "no link"
              for (const n of netPop.nets)
                if (n.conn) return (n.band ? n.band + " · " : "") + shell.linkStrength + "%"
              return shell.linkKind
            }
            dimmed: shell.linkKind === "off"
          }

          RowLayout {
            id: netActions
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8

            PanelActionButton {
              glyph: "󰑐"
              onClicked: {
                if (shell.nmReady) rescan.running = true
                else if (!scan.running) scan.running = true
              }
            }
            Process { id: rescan; command: ["nmcli", "device", "wifi", "rescan"] }

            ToggleSwitch {
              on: shell.nmReady ? Networking.wifiEnabled : true
              onToggled: if (shell.nmReady) Networking.wifiEnabled = !Networking.wifiEnabled
            }
          }
        }

        PanelSeparator {}

        // Stats grid: two label/value pairs per line, four visual columns.
        GridLayout {
          Layout.fillWidth: true
          columns: 2
          columnSpacing: 20
          rowSpacing: 3
          visible: shell.linkKind !== "off"

          PanelStat { key: "Ping";       value: netPop.ping === "-" ? "—" : netPop.ping + " ms" }
          PanelStat { key: "Loss";       value: netPop.loss + "%" }
          PanelStat { key: "Receiving";  value: netPop.human(netPop.rxRate) + "/s" }
          PanelStat { key: "Sending";    value: netPop.human(netPop.txRate) + "/s" }
          PanelStat { key: "Downloaded"; value: netPop.human(netPop.rxTotal) }
          PanelStat { key: "Uploaded";   value: netPop.human(netPop.txTotal) }
          PanelStat { key: "Address";    value: netPop.ip || "—" }
          PanelStat { key: "Gateway";    value: netPop.gateway || "—" }
        }

        PanelSeparator {}

        PanelEmpty {
          visible: netPop.nets.length === 0
          text: "Scanning for networks…"
        }

        PanelStat {
          key: "Backend"
          value: netPop.nmcliMode ? "NetworkManager" : "iwd"
        }

        Repeater {
          model: netPop.rows

          // Either a band header or a network row, so one flat model can carry
          // the sectioning Omarchy shows above each band.
          Item {
            required property var modelData
            Layout.fillWidth: true
            implicitHeight: modelData.header
              ? bandHeader.implicitHeight + 6
              : netRow.implicitHeight

            PanelSectionHeader {
              id: bandHeader
              visible: parent.modelData.header
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              text: parent.modelData.header ? parent.modelData.name : ""
            }

            NetRow {
              id: netRow
              visible: !parent.modelData.header
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              net: parent.modelData.header ? null : parent.modelData.net
              pop: netPop
            }
          }
        }
      }
    }
  }

  // Scroll = volume, right = mute (Omarchy's bindings). The headphone test is
  // Omarchy's too: match the device blob rather than trust one property, since
  // PipeWire spells the same headset differently per profile.
  component AudioOut: Text {
    id: audioMod
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var pa: sink ? sink.audio : null
    readonly property bool muted: pa ? pa.muted : false
    readonly property bool headphones: {
      if (!sink) return false
      const p = sink.properties || {}
      const blob = [sink.name, sink.description, sink.nickname,
                    p["device.icon-name"] || "", p["device.product.name"] || ""]
                   .join(" ").toLowerCase()
      return ["headphone", "headset", "earbud", "earphone", "airpod"]
             .some(k => blob.indexOf(k) !== -1)
    }
    // media.class is the only field that reliably says what a node is: filtering
    // on isSink/isStream also lets in Dummy-Driver, Freewheel-Driver and the
    // MIDI bridges, which are not devices anyone wants in a picker.
    function mediaClass(n) {
      const p = n.properties || {}
      return p["media.class"] || ""
    }
    readonly property var sinks: {
      const out = []
      for (const n of Pipewire.nodes.values)
        if (mediaClass(n) === "Audio/Sink") out.push(n)
      return out
    }
    readonly property var streams: {
      const out = []
      for (const n of Pipewire.nodes.values)
        if (mediaClass(n).indexOf("Stream/Output") === 0 && n.audio) out.push(n)
      return out
    }

    visible: !!sink
    Layout.preferredHeight: shell.barSize
    Layout.leftMargin: shell.iconGap
    Layout.rightMargin: shell.iconGap
    text: shell.volumeGlyph(pa ? pa.volume : 0, muted)
    opacity: muted ? 0.5 : 1
    font.family: shell.fontFamily
    font.pixelSize: shell.iconSize
    color: shell.foreground
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: mouse => {
        if (mouse.button === Qt.RightButton) {
          if (audioMod.pa) audioMod.pa.muted = !audioMod.pa.muted
        } else {
          shell.togglePanel("audio", audioMod)
        }
      }
      onWheel: wheel => {
        if (!audioMod.pa) return
        const step = wheel.angleDelta.y > 0 ? 0.05 : -0.05
        audioMod.pa.volume = Math.max(0, Math.min(1, audioMod.pa.volume + step))
      }
    }

    PopupWindow {
      id: audioPop
      visible: shell.openPanel === "audio" && shell.onActiveScreen(audioMod)
      grabFocus: true                       // dismiss on any outside click
      onClosed: shell.notePanelClosed()
      color: "transparent"
      implicitWidth: 380
      implicitHeight: Math.min(audioCol.implicitHeight + 34, 560)
      anchor.item: audioMod
      anchor.rect: shell.floatPanels
        ? shell.centerRect(audioMod, audioPop.implicitWidth,
                           audioPop.implicitHeight)
        : Qt.rect(0, 0, audioMod.width, audioMod.height)
      anchor.edges:   shell.floatPanels ? (Edges.Top | Edges.Left)
                                          : Edges.Bottom
      anchor.gravity: shell.floatPanels ? (Edges.Bottom | Edges.Right)
                                          : Edges.Bottom

      readonly property var source: Pipewire.defaultAudioSource
      readonly property var srcAudio: source ? source.audio : null
      readonly property var sources: {
        const o = []
        for (const n of Pipewire.nodes.values)
          if (audioMod.mediaClass(n) === "Audio/Source") o.push(n)
        return o
      }

      // Omarchy's outputVolumeName, thresholds and wording intact. It is the
      // one place this shell is allowed to be whimsical, and dropping it would
      // lose something people recognise.
      function moodName(vol, muted) {
        if (muted) return "muted"
        const p = Math.round(vol * 100)
        if (p <= 0) return "silent"
        if (p >= 100) return "concert hall"
        if (p >= 85) return "party mode"
        if (p >= 70) return "cranked up"
        if (p >= 50) return "steady groove"
        if (p >= 30) return "easy listening"
        if (p >= 15) return "murmur"
        return "whisper"
      }

      // Everything the panel draws a level for has to be held open, or PipeWire
      // never populates its volume.
      PwObjectTracker {
        objects: audioMod.sinks.concat(audioMod.streams)
                              .concat(audioPop.sources)
                              .concat(audioPop.source ? [audioPop.source] : [])
      }

      PwNodePeakMonitor {
        id: micPeak
        node: audioPop.source
        enabled: audioPop.visible && !!audioPop.source
      }

      PanelFrame {}

      ColumnLayout {
        id: audioCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 20
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 14

        Item {
          Layout.fillWidth: true
          implicitHeight: audioHero.implicitHeight

          PanelHero {
            id: audioHero
            anchors.left: parent.left
            anchors.right: muteSwitch.left
            anchors.rightMargin: 10
            glyph: shell.volumeGlyph(audioMod.pa ? audioMod.pa.volume : 0, audioMod.muted)
            title: "Audio"
            status: audioPop.moodName(audioMod.pa ? audioMod.pa.volume : 0, audioMod.muted)
            dimmed: audioMod.muted
          }

          ToggleSwitch {
            id: muteSwitch
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            on: !audioMod.muted
            onToggled: if (audioMod.pa) audioMod.pa.muted = !audioMod.pa.muted
          }
        }

        PanelSeparator {}

        // ---- output --------------------------------------------------------
        RowLayout {
          Layout.fillWidth: true
          PanelSectionHeader { text: "Output" }
          Text {
            text: (audioMod.pa ? Math.round(audioMod.pa.volume * 100) : 0) + "%"
            font.family: shell.fontFamily
            font.pixelSize: shell.fontCaption
            font.bold: true
            color: Qt.darker(shell.foreground, 1.4)
            renderType: Text.NativeRendering
          }
        }

        Item {
          Layout.fillWidth: true
          implicitHeight: 22
          opacity: audioMod.muted ? 0.5 : 1

          PanelSlider {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            value: audioMod.pa ? audioMod.pa.volume : 0
            onMoved: v => {
              if (!audioMod.pa) return
              audioMod.pa.volume = Math.round(v / 0.05) * 0.05   // Omarchy's step
            }
          }

          MouseArea {          // right-click on the slider toggles mute
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: if (audioMod.pa) audioMod.pa.muted = !audioMod.pa.muted
          }
        }

        Repeater {
          model: audioMod.sinks
          AudioDeviceRow {
            required property var modelData
            node: modelData
            active: Pipewire.defaultAudioSink === modelData
            onPicked: Pipewire.preferredDefaultAudioSink = modelData
          }
        }

        // ---- input ---------------------------------------------------------
        PanelSeparator { visible: !!audioPop.source }

        RowLayout {
          Layout.fillWidth: true
          visible: !!audioPop.source
          PanelSectionHeader { text: "Input" }
          Text {
            text: (audioPop.srcAudio ? Math.round(audioPop.srcAudio.volume * 100) : 0) + "%"
            font.family: shell.fontFamily
            font.pixelSize: shell.fontCaption
            font.bold: true
            color: Qt.darker(shell.foreground, 1.4)
            renderType: Text.NativeRendering
          }
        }

        ColumnLayout {
          Layout.fillWidth: true
          visible: !!audioPop.source
          spacing: 4
          opacity: audioPop.srcAudio && audioPop.srcAudio.muted ? 0.5 : 1

          PanelSlider {
            value: audioPop.srcAudio ? audioPop.srcAudio.volume : 0
            onMoved: v => {
              if (audioPop.srcAudio)
                audioPop.srcAudio.volume = Math.round(v / 0.05) * 0.05
            }
          }

          // Live peak meter, so you can see the mic is actually hearing you.
          Rectangle {
            Layout.fillWidth: true
            implicitHeight: 5
            radius: 2
            color: shell.selection
            Rectangle {
              width: parent.width * Math.max(0, Math.min(1, micPeak.peak))
              height: parent.height
              radius: 2
              color: shell.accent
              Behavior on width { NumberAnimation { duration: 60 } }
            }
          }
        }

        Repeater {
          model: audioPop.sources
          AudioDeviceRow {
            required property var modelData
            node: modelData
            input: true
            active: Pipewire.defaultAudioSource === modelData
            onPicked: Pipewire.preferredDefaultAudioSource = modelData
          }
        }

        // ---- per-app streams ----------------------------------------------
        PanelSeparator { visible: audioMod.streams.length > 0 }

        PanelSectionHeader {
          visible: audioMod.streams.length > 0
          text: "Sources"
        }

        Repeater {
          model: audioMod.streams

          RowLayout {
            required property var modelData
            Layout.fillWidth: true
            spacing: 8

            Text {
              Layout.preferredWidth: 22
              horizontalAlignment: Text.AlignHCenter
              text: modelData.audio && modelData.audio.muted ? "󰝟" : "󰕾"
              opacity: modelData.audio && modelData.audio.muted ? 0.5 : 1
              font.family: shell.fontFamily
              font.pixelSize: shell.fontBody
              color: shell.foreground
              renderType: Text.NativeRendering

              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: if (modelData.audio) modelData.audio.muted = !modelData.audio.muted
              }
            }

            ColumnLayout {
              Layout.fillWidth: true
              spacing: 2

              RowLayout {
                Layout.fillWidth: true
                Text {
                  Layout.fillWidth: true
                  text: modelData.description || modelData.name || ""
                  elide: Text.ElideRight
                  font.family: shell.fontFamily
                  font.pixelSize: shell.fontBodySmall
                  color: shell.foreground
                  renderType: Text.NativeRendering
                }
                Text {
                  text: (modelData.audio ? Math.round(modelData.audio.volume * 100) : 0) + "%"
                  font.family: shell.fontFamily
                  font.pixelSize: shell.fontCaption
                  color: Qt.darker(shell.foreground, 1.4)
                  renderType: Text.NativeRendering
                }
              }

              // Omarchy allows boosting a single app past 100%, to 150%.
              PanelSlider {
                value: modelData.audio ? modelData.audio.volume / 1.5 : 0
                onMoved: v => {
                  if (modelData.audio)
                    modelData.audio.volume = Math.round((v * 1.5) / 0.05) * 0.05
                }
              }
            }
          }
        }
      }
    }
  }

  // Reading the backlight is free; writing it is not — /sys is root-owned and
  // this user is not in the video group, so the slider needs brightnessctl,
  // which talks to logind. Without it the panel says so instead of lying.
  component Brightness: Text {
    id: brightMod
    visible: shell.backlight >= 0
    Layout.preferredHeight: shell.barSize
    Layout.leftMargin: shell.iconGap
    Layout.rightMargin: shell.iconGap
    text: "󰍹"
    font.family: shell.fontFamily
    font.pixelSize: shell.iconSize
    color: shell.foreground
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering

    MouseArea {
      anchors.fill: parent
      cursorShape: Qt.PointingHandCursor
      onClicked: shell.togglePanel("brightness", brightMod)
    }

    PopupWindow {
      id: displayPop
      visible: shell.openPanel === "brightness" && shell.onActiveScreen(brightMod)
      grabFocus: true                       // dismiss on any outside click
      onClosed: shell.notePanelClosed()
      color: "transparent"
      implicitWidth: 380
      implicitHeight: brightCol.implicitHeight + 34
      anchor.item: brightMod
      anchor.rect: shell.floatPanels
        ? shell.centerRect(brightMod, displayPop.implicitWidth,
                           displayPop.implicitHeight)
        : Qt.rect(0, 0, brightMod.width, brightMod.height)
      anchor.edges:   shell.floatPanels ? (Edges.Top | Edges.Left)
                                          : Edges.Bottom
      anchor.gravity: shell.floatPanels ? (Edges.Bottom | Edges.Right)
                                          : Edges.Bottom

      // The output the panel is showing: the screen it opened on, until a
      // monitor chip picks another. Not Hyprland's focused monitor, which
      // stays put while the pointer is only over another screen's bar. Every
      // open starts from its own screen again.
      property string pick: ""
      onVisibleChanged: if (!visible) pick = ""
      readonly property var mon: shell.monitors.find(m => m.name === pick)
        || shell.monitors.find(m => m.name === shell.screenOf(brightMod))
        || shell.monitors.find(m => m.name === shell.monName)
        || { name: shell.monName, width: shell.monWidth, height: shell.monHeight,
             scale: shell.monScale, refresh: 0, modes: [] }

      // Rates the output offers at its current resolution, highest first.
      // availableModes repeats a rate once per timing variant, hence the set.
      readonly property var rateOptions: {
        const m = displayPop.mon, seen = {}, out = []
        for (const mode of m.modes || []) {
          const r = /^(\d+)x(\d+)@([\d.]+)Hz$/.exec(mode)
          if (!r || parseInt(r[1]) !== m.width || parseInt(r[2]) !== m.height) continue
          const hz = parseFloat(r[3]), key = hz.toFixed(2)
          if (!seen[key]) { seen[key] = true; out.push(hz) }
        }
        return out.sort((a, b) => b - a)
      }

      // Set one output's mode and scale. The hl.monitor() line is written into
      // monitors.lua (one line per output, required by hyprland.lua) before it is
      // sent with `hyprctl eval`, not after: Hyprland reloads on the file change,
      // and a reload that wins the race against a late write puts the previous
      // value back. The output keeps the position already recorded for it, so a
      // multi-monitor layout survives a scale change. The mode is always written
      // out in full, so changing the scale keeps a chosen refresh rate and the
      // other way round.
      function applyMonitor(name, width, height, hz, scale) {
        const mode = width + "x" + height + "@" + hz.toFixed(3)
        const exact = scale.toFixed(6)
        setScale.command = ["sh", "-c",
          'f="$HOME/.config/hypr/monitors.lua"; touch "$f"; '
          + 'pos=$(grep -F "output = \\"$1\\"" "$f" | sed -n \'s/.*position = "\\([^"]*\\)".*/\\1/p\' | head -n 1); '
          + '[ -n "$pos" ] || pos=auto; '
          + 'l="hl.monitor({ output = \\"$1\\", mode = \\"$2\\", position = \\"$pos\\", scale = $3 })"; '
          + '{ grep -vF "output = \\"$1\\"" "$f"; echo "$l"; } > "$f.tmp" '
          + '&& cat "$f.tmp" > "$f" && rm -f "$f.tmp" && hyprctl eval "$l"',
          "sh", name, mode, exact]
        setScale.running = true
        if (name === shell.monName) shell.monScale = scale
        shell.monitors = shell.monitors.map(m => m.name === name
          ? Object.assign({}, m, { scale: scale, refresh: hz }) : m)
      }

      // Hyprland refuses a scale whose logical size is not a whole number of
      // pixels ("Invalid scale passed to monitor"), so the ladder is filtered
      // against this panel's real resolution rather than offered blindly.
      // 2560x1600 keeps 1, 1.25, 1.33, 1.6, 1.67, 2 and 2.5; it drops 1.5 and
      // 1.75, which would land on 1706.67 and 1462.86.
      readonly property var scaleOptions: {
        const w = displayPop.mon.width, h = displayPop.mon.height
        if (!w || !h) return []
        const out = []
        for (const c of [1, 1.25, 4 / 3, 1.5, 1.6, 5 / 3, 1.75, 1.8, 2, 2.5]) {
          const lw = w / c, lh = h / c
          if (Math.abs(lw - Math.round(lw)) < 0.002 && Math.abs(lh - Math.round(lh)) < 0.002)
            out.push(c)
        }
        return out
      }

      readonly property int kbdPct: shell.kbdBacklight

      Process { id: setBright }
      Process { id: setKbd }
      Process { id: setScale }

      PanelFrame {}

      ColumnLayout {
        id: brightCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 20
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 14

        Item {
          Layout.fillWidth: true
          implicitHeight: dispHero.implicitHeight

          PanelHero {
            id: dispHero
            anchors.left: parent.left
            anchors.right: dispPercent.left
            anchors.rightMargin: 10
            glyph: "󰍹"
            title: "Display"
            status: displayPop.mon.width
              ? Math.round(displayPop.mon.width / displayPop.mon.scale) + "x"
                + Math.round(displayPop.mon.height / displayPop.mon.scale)
                + " · " + displayPop.mon.scale + "x"
              : "unknown"
          }

          Text {
            id: dispPercent
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: shell.backlight >= 0 ? shell.backlight + "%" : "—"
            font.family: shell.fontFamily
            font.pixelSize: shell.fontTitle
            font.bold: true
            color: shell.foreground
            renderType: Text.NativeRendering
          }
        }

        PanelSeparator {}

        RowLayout {
          Layout.fillWidth: true
          PanelSectionHeader { text: "Brightness" }
        }

        RowLayout {
          Layout.fillWidth: true
          spacing: 8
          opacity: shell.haveBrightnessctl ? 1 : 0.4

          Text {
            text: "󰃠"
            font.family: shell.fontFamily
            font.pixelSize: shell.fontBody
            color: Qt.darker(shell.foreground, 1.4)
            renderType: Text.NativeRendering
          }
          PanelSlider {
            enabled: shell.haveBrightnessctl
            value: shell.backlight / 100
            onMoved: v => {
              const pct = Math.max(5, Math.round(v * 100))
              shell.backlight = pct
              setBright.command = ["brightnessctl", "set", pct + "%"]
              setBright.running = true
            }
          }
        }

        PanelEmpty {
          visible: !shell.haveBrightnessctl
          text: "Read-only: install brightnessctl to change it."
        }

        RowLayout {
          Layout.fillWidth: true
          visible: shell.kbdBacklight >= 0
          spacing: 8

          Text {
            text: "󰌌"
            font.family: shell.fontFamily
            font.pixelSize: shell.fontBody
            color: Qt.darker(shell.foreground, 1.4)
            renderType: Text.NativeRendering
          }
          PanelSlider {
            value: shell.kbdBacklight / 100
            onMoved: v => {
              const pct = Math.round(v * 100)
              shell.kbdBacklight = pct
              setKbd.command = ["brightnessctl", "-d", "spi::kbd_backlight",
                                "-c", "leds", "set", pct + "%"]
              setKbd.running = true
            }
          }
          Text {
            text: shell.kbdBacklight + "%"
            font.family: shell.fontFamily
            font.pixelSize: shell.fontCaption
            color: Qt.darker(shell.foreground, 1.4)
            renderType: Text.NativeRendering
          }
        }

        PanelSeparator {}

        PanelSectionHeader {
          visible: shell.monitors.length > 1
          text: "Monitors"
        }

        Flow {
          Layout.fillWidth: true
          visible: shell.monitors.length > 1
          spacing: 5

          Repeater {
            model: shell.monitors

            PanelChip {
              required property var modelData
              text: modelData.name
              active: displayPop.mon.name === modelData.name
              onClicked: displayPop.pick = modelData.name
            }
          }
        }

        GridLayout {
          Layout.fillWidth: true
          columns: 2
          columnSpacing: 20
          rowSpacing: 3

          PanelStat { key: "Monitor";    value: displayPop.mon.name || "—" }
          PanelStat {
            key: "Resolution"
            value: displayPop.mon.width
              ? displayPop.mon.width + "x" + displayPop.mon.height : "—"
          }
        }

        PanelSectionHeader { text: "Scale" }

        Flow {
          Layout.fillWidth: true
          spacing: 5

          Repeater {
            model: displayPop.scaleOptions

            PanelChip {
              required property real modelData
              text: (Math.round(modelData * 100) / 100) + "x"
              active: Math.abs(displayPop.mon.scale - modelData) < 0.01
              onClicked: {
                // The label is rounded for reading; the command is not.
                // Hyprland snaps scale to 1/120, and 1.33 would resolve to a
                // fractional 1924.8px logical width and be rejected, while
                // 1.333333 resolves to exactly 1920.
                const m = displayPop.mon
                if (!m.name) return
                displayPop.applyMonitor(m.name, m.width, m.height, m.refresh, modelData)
              }
            }
          }
        }

        PanelEmpty {
          text: "Scales landing on a fractional pixel size are not offered."
        }

        PanelSectionHeader {
          visible: displayPop.rateOptions.length > 1
          text: "Refresh rate"
        }

        Flow {
          Layout.fillWidth: true
          visible: displayPop.rateOptions.length > 1
          spacing: 5

          Repeater {
            model: displayPop.rateOptions

            PanelChip {
              required property real modelData
              // 59.94 and 60 are different rates; rounding would label both 60.
              text: (Math.abs(modelData - Math.round(modelData)) < 0.01
                       ? Math.round(modelData) : modelData.toFixed(2)) + " Hz"
              active: Math.abs(displayPop.mon.refresh - modelData) < 0.01
              onClicked: {
                const m = displayPop.mon
                if (!m.name) return
                displayPop.applyMonitor(m.name, m.width, m.height, modelData, m.scale)
              }
            }
          }
        }
      }
    }
  }

  // Omarchy's batteryIcon: index = floor(percentage * 10) clamped 0-9, against
  // a separate charging ladder. UPower's percentage is 0.0-1.0 here, which is
  // what makes the *10 land on 0-9 instead of saturating at 9.
  //
  // Right click reveals the number (Omarchy: "right = toggle percentage").
  // `state` is taken by Item, hence battState.
  component Power: Text {
    id: powerMod
    readonly property var  dev: UPower.displayDevice
    readonly property bool present: dev ? dev.isPresent : false
    readonly property real pct: present ? dev.percentage : 0
    readonly property int  battState: present ? dev.state : UPowerDeviceState.Unknown
    readonly property bool charging: battState === UPowerDeviceState.Charging
                                     || battState === UPowerDeviceState.PendingCharge
    readonly property bool low: present && !charging && pct <= 0.2
    readonly property var idleLadder: ["󰁺","󰁻","󰁼","󰁽","󰁾","󰁿","󰂀","󰂁","󰂂","󰁹"]
    readonly property var chargeLadder: ["󰢜","󰂆","󰂇","󰂈","󰢝","󰂉","󰢞","󰂊","󰂋","󰂅"]
    property bool showPercent: false

    function hhmm(seconds) {
      if (!seconds || seconds <= 0) return "—"
      const h = Math.floor(seconds / 3600)
      const m = Math.floor((seconds % 3600) / 60)
      return h > 0 ? h + "h " + m + "m" : m + "m"
    }

    visible: present
    Layout.preferredHeight: shell.barSize
    Layout.leftMargin: shell.iconGap
    Layout.rightMargin: shell.iconGap
    text: {
      const g = battState === UPowerDeviceState.FullyCharged
        ? "󰂅"
        : (charging ? chargeLadder : idleLadder)[Math.max(0, Math.min(9, Math.floor(pct * 10)))]
      return showPercent ? g + " " + Math.round(pct * 100) + "%" : g
    }
    // The one place hue is earned: a low battery has to read instantly.
    color: low ? shell.urgent : shell.foreground
    font.family: shell.fontFamily
    font.pixelSize: shell.iconSize
    verticalAlignment: Text.AlignVCenter
    renderType: Text.NativeRendering

    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton | Qt.RightButton
      cursorShape: Qt.PointingHandCursor
      onClicked: mouse => {
        if (mouse.button === Qt.RightButton) powerMod.showPercent = !powerMod.showPercent
        else shell.togglePanel("power", powerMod)
      }
    }

    PopupWindow {
      id: powerPop
      visible: shell.openPanel === "power" && shell.onActiveScreen(powerMod)
      grabFocus: true                       // dismiss on any outside click
      onClosed: shell.notePanelClosed()
      color: "transparent"
      implicitWidth: 380
      implicitHeight: powerCol.implicitHeight + 34
      anchor.item: powerMod
      anchor.rect: shell.floatPanels
        ? shell.centerRect(powerMod, powerPop.implicitWidth,
                           powerPop.implicitHeight)
        : Qt.rect(0, 0, powerMod.width, powerMod.height)
      anchor.edges:   shell.floatPanels ? (Edges.Top | Edges.Left)
                                          : Edges.Bottom
      anchor.gravity: shell.floatPanels ? (Edges.Bottom | Edges.Right)
                                          : Edges.Bottom

      readonly property var dev: powerMod.dev

      PanelFrame {}

      ColumnLayout {
        id: powerCol
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: 20
        anchors.leftMargin: 14
        anchors.rightMargin: 14
        spacing: 14

        // Hero: glyph, "Battery" over a caps status, and the percentage large
        // and bold on the right, as Omarchy's heroPercent.
        Item {
          Layout.fillWidth: true
          implicitHeight: powerHero.implicitHeight

          PanelHero {
            id: powerHero
            anchors.left: parent.left
            anchors.right: heroPercent.left
            anchors.rightMargin: 10
            glyph: powerMod.text.split(" ")[0]
            title: "Battery"
            status: powerMod.charging ? "charging"
                  : powerMod.battState === UPowerDeviceState.FullyCharged ? "full"
                  : powerMod.low ? "running low" : "on battery"
            dimmed: false
          }

          Text {
            id: heroPercent
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: powerMod.present ? Math.round(powerMod.pct * 100) + "%" : "—"
            font.family: shell.fontFamily
            font.pixelSize: shell.fontTitle
            font.bold: true
            color: powerMod.low ? shell.urgent : shell.foreground
            renderType: Text.NativeRendering
          }
        }

        // 8px track at 12% foreground, fill pulsing while charging.
        Rectangle {
          Layout.fillWidth: true
          implicitHeight: 8
          radius: 4
          color: Qt.rgba(shell.foreground.r, shell.foreground.g, shell.foreground.b, 0.12)

          Rectangle {
            width: parent.width * Math.max(0, Math.min(1, powerMod.pct))
            height: parent.height
            radius: 4
            color: powerMod.low ? shell.urgent : shell.foreground
            Behavior on width { NumberAnimation { duration: 240; easing.type: Easing.OutQuint } }

            SequentialAnimation on opacity {
              running: powerMod.charging
              loops: Animation.Infinite
              NumberAnimation { to: 0.55; duration: 900; easing.type: Easing.InOutQuad }
              NumberAnimation { to: 1.0;  duration: 900; easing.type: Easing.InOutQuad }
            }
            onOpacityChanged: if (!powerMod.charging && opacity !== 1) opacity = 1
          }
        }

        GridLayout {
          Layout.fillWidth: true
          columns: 2
          columnSpacing: 20
          rowSpacing: 3

          PanelStat {
            key: "Battery size"
            value: powerPop.dev && powerPop.dev.energyCapacity > 0
              ? powerPop.dev.energyCapacity.toFixed(1) + " Wh" : "—"
          }
          PanelStat {
            key: powerMod.charging ? "Time to full" : "Time left"
            value: powerMod.hhmm(powerMod.charging
              ? (powerPop.dev ? powerPop.dev.timeToFull : 0)
              : (powerPop.dev ? powerPop.dev.timeToEmpty : 0))
          }
          PanelStat {
            key: "Battery state"
            value: powerMod.battState === UPowerDeviceState.Charging ? "Charging"
                 : powerMod.battState === UPowerDeviceState.Discharging ? "Discharging"
                 : powerMod.battState === UPowerDeviceState.FullyCharged ? "Full"
                 : powerMod.battState === UPowerDeviceState.Empty ? "Empty" : "—"
          }
          PanelStat {
            key: "Draw"
            value: powerPop.dev ? powerPop.dev.changeRate.toFixed(1) + " W" : "—"
          }
          PanelStat {
            key: "Health"
            value: powerPop.dev && powerPop.dev.healthSupported
              ? Math.round(powerPop.dev.healthPercentage) + "%" : "—"
          }
          PanelStat {
            key: "Charge cycles"
            value: "—"          // UPower exposes this only on some firmware
          }
        }

        PanelSeparator {}

        PanelSectionHeader { text: "Power profile" }

        RowLayout {
          Layout.fillWidth: true
          spacing: 6

          // Glyph names verified against the font's post table: md-leaf,
          // md-scale_balance, md-speedometer. Picking F0xxx codepoints by eye
          // is how the launcher ended up with a letter E in a box.
          ProfilePill {
            Layout.fillWidth: true
            glyph: "󰌪"; label: "Saver"
            active: PowerProfiles.profile === PowerProfile.PowerSaver
            onPicked: PowerProfiles.profile = PowerProfile.PowerSaver
          }
          ProfilePill {
            Layout.fillWidth: true
            glyph: "󰗑"; label: "Balanced"
            active: PowerProfiles.profile === PowerProfile.Balanced
            onPicked: PowerProfiles.profile = PowerProfile.Balanced
          }
          ProfilePill {
            Layout.fillWidth: true
            visible: PowerProfiles.hasPerformanceProfile
            glyph: "󰓅"; label: "Performance"
            active: PowerProfiles.profile === PowerProfile.Performance
            onPicked: PowerProfiles.profile = PowerProfile.Performance
          }
        }
      }
    }
  }
}
