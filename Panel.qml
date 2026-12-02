import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.Commons
// Quickshell's own Color value type shadows the Commons singleton when it is
// imported unqualified, so colours are addressed through this alias, as
// Omarchy's own shell plugins do.
import qs.Commons as Commons
import qs.Ui as Ui
import "lib/Model.js" as Model

Ui.Panel {
    id: root
    moduleName: "kokd.remote-desktop"
    manageIpc: false
    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight
    readonly property var backend: bar && bar.shell ? bar.shell.serviceFor(moduleName) : null
    readonly property var snapshot: backend ? backend.snapshot : ({ state: "Setup required", settings: {}, configured: false })
    readonly property bool busy: backend ? backend.busy : true
    readonly property bool serving: Model.active(snapshot.state)
    readonly property var capabilities: backend ? backend.capabilities : ({ environment: { outputs: [], addresses: [] } })
    property bool editing: false
    property bool instructions: false
    property bool confirmRemove: false
    property bool counted: false
    // Text fields accept typing only while the form is in front of the user. They are
    // never writable to Qt itself; see GuardedField.
    readonly property bool formActive: opened && (editing || !snapshot.configured)
    property var pasteTarget: null
    property string chosenOutput: ""
    property string chosenAddress: ""
    property string chosenMode: "monitor"
    property string chosenResolution: "2560x1440"
    property string chosenScale: "1"
    property string chosenFps: "30"
    readonly property bool virtualDisplay: chosenMode === "virtual"

    function restoreChoices() {
        if (!chosenOutput && monitor.options.length) chosenOutput = monitor.options[0].value
        if (!chosenAddress && network.options.length) chosenAddress = network.options[0].value
    }

    function fillSettings() {
        var config = snapshot.settings || {}
        username.text = config.username || Quickshell.env("USER") || "user"
        password.text = ""
        port.text = String(config.port || 3389)
        audio.checked = config.audio === true
        chosenOutput = config.output || ""
        chosenAddress = config.address || ""
        chosenMode = config.mode || "monitor"
        chosenResolution = config.resolution || "2560x1440"
        chosenScale = String(config.scale || 1)
        chosenFps = String(config.fps || 30)
        restoreChoices()
    }

    function pasteInto(field) {
        if (!backend || !field || !field.active) return
        pasteTarget = field
        backend.readClipboard()
    }

    // Insert where native paste would have: over the selection, within maximumLength.
    function insertPasted(text) {
        var field = pasteTarget
        pasteTarget = null
        if (!field || !field.active || !formActive) return
        field.replaceSelection(text)
    }

    function save(enable) {
        backend.configure({
            output: monitor.value || "", address: network.value || "",
            mode: displayMode.value || "monitor",
            resolution: resolution.value || "", scale: Number(displayScale.value || 1),
            fps: Number(frameRate.value || 30),
            username: username.text, password: password.text, port: parseInt(port.text, 10),
            audio: audio.checked
        }, enable)
        password.text = ""
    }

    onOpenedChanged: {
        if (backend && opened && !counted) {
            backend.viewers++
            counted = true
            backend.execute("check")
            fillSettings()
        } else if (backend && !opened && counted) {
            backend.viewers = Math.max(0, backend.viewers - 1)
            counted = false
            password.text = ""
            confirmRemove = false
            editing = false
            instructions = false
        }
    }
    Component.onDestruction: if (backend && counted) backend.viewers = Math.max(0, backend.viewers - 1)

    Connections {
        target: root.backend
        function onPasswordGenerated(value) { password.text = value; showPassword.checked = true }
        function onClipboardRead(text) { root.insertPasted(text) }
        function onConfigurationSaved() { root.editing = false; password.text = "" }
    }

    Ui.BarIconButton {
        id: button
        anchors.fill: parent
        bar: root.bar
        text: "󰢹"
        active: root.serving
        activeColor: Commons.Color.accent
        tooltipText: "Remote Desktop · " + root.snapshot.state
        onPressed: root.toggle()
    }

    Ui.KeyboardPanel {
        id: popup
        anchorItem: button
        owner: root
        bar: root.bar
        open: root.opened
        focusTarget: panelBody
        contentWidth: popup.fittedContentWidth(Style.space(360))
        // Settings grew a display mode, size, scale and frame rate; the cap still
        // yields to the panel's own available height on a short screen.
        contentHeight: popup.fittedContentHeight(column.implicitHeight, Style.space(820))

        Pane {
            id: panelBody
            objectName: "remoteDesktopContent"
            anchors.fill: parent
            padding: 0
            background: null
            palette.window: Commons.Color.background
            palette.windowText: Commons.Color.foreground
            palette.base: Commons.Color.background
            palette.text: Commons.Color.foreground
            palette.button: Qt.lighter(Commons.Color.background, 1.5)
            palette.buttonText: Commons.Color.foreground
            palette.highlight: Commons.Color.accent
            palette.highlightedText: Commons.Color.background
            Keys.onEscapePressed: root.close()

            ScrollView {
                anchors.fill: parent
                clip: true
                contentWidth: availableWidth
                ColumnLayout {
                    id: column
                    width: panelBody.width
                    spacing: Style.space(10)

                    RowLayout {
                        Layout.fillWidth: true
                        Caption {
                            text: root.editing ? "Remote Desktop settings" : "Remote Desktop"
                            textFormat: Text.PlainText
                            color: Commons.Color.foreground
                            font.bold: true
                            font.pixelSize: Style.font.subtitle
                            Layout.fillWidth: true
                        }
                        Ui.ToggleSwitch {
                            id: access
                            visible: !root.editing
                            Accessible.name: "Enable Remote Desktop and resume after desktop login"
                            checked: root.serving
                            enabled: !root.busy && root.snapshot.configured
                            onToggled: root.backend.execute(checked ? "disable" : "enable")
                        }
                    }
                    Caption {
                        Layout.fillWidth: true
                        visible: !root.editing
                        text: root.snapshot.state === "Connected" ? "Connected"
                            : root.snapshot.state === "Ready" ? "Ready to connect"
                            : root.snapshot.state === "Off" ? "Remote access is off" : root.snapshot.state
                        textFormat: Text.PlainText
                        color: Commons.Color.foreground
                        opacity: 0.7
                    }
                    Caption {
                        Layout.fillWidth: true
                        visible: !root.editing
                        text: "When on, resumes after desktop login."
                        opacity: 0.6
                        wrapMode: Text.Wrap
                    }
                    Caption {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: (root.backend ? root.backend.error : "") || root.snapshot.error || ""
                        textFormat: Text.PlainText
                        wrapMode: Text.Wrap
                        color: Commons.Color.urgent
                    }
                    Caption {
                        Layout.fillWidth: true
                        visible: text !== ""
                        text: root.backend ? root.backend.notice : ""
                        textFormat: Text.PlainText
                        wrapMode: Text.WrapAnywhere
                        color: Commons.Color.foreground
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: !root.capabilities.compatible
                        Caption {
                            Layout.fillWidth: true
                            text: root.capabilities.message || "Checking compatibility…"
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Commons.Color.foreground
                        }
                        RowLayout {
                            DesktopButton {
                                text: "Install RDP backend"
                                enabled: !root.busy
                                // Earlier versions of this plugin built their own backend package, which
                                // declares that it provides hypr-rdp. Omarchy's AUR helper then treats
                                // hypr-rdp as installed and silently does nothing, leaving a backend
                                // check_backend refuses. Drop that plugin-owned package first; on a fresh
                                // machine the drop matches nothing. The command is a fixed string.
                                onClicked: Quickshell.execDetached(["omarchy", "launch", "terminal", "--", "sh", "-c",
                                    "omarchy pkg drop omarchy-remote-desktop-backend && omarchy pkg aur add hypr-rdp"])
                            }
                            DesktopButton { text: "Check again"; enabled: !root.busy; onClicked: root.backend.execute("check") }
                        }
                    }

                    Ui.PanelSeparator { Layout.fillWidth: true }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: Style.space(8)
                        visible: root.snapshot.configured && !root.editing
                        Caption {
                            text: "CONNECT TO THIS COMPUTER"
                            font.pixelSize: Style.font.caption
                            opacity: 0.6
                            textFormat: Text.PlainText
                            color: Commons.Color.foreground
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Caption {
                                Layout.fillWidth: true
                                text: root.snapshot.address || ""
                                textFormat: Text.PlainText
                                color: Commons.Color.foreground
                                font.bold: true
                                wrapMode: Text.WrapAnywhere
                            }
                            DesktopButton {
                                id: copyAddress
                                text: copied ? "Copied" : "Copy address"
                                property bool copied: false
                                onClicked: { Quickshell.clipboardText = root.snapshot.address || ""; copied = true; copyReset.restart() }
                                Timer { id: copyReset; interval: 1800; onTriggered: copyAddress.copied = false }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Caption {
                                Layout.fillWidth: true
                                text: "Username: " + (root.snapshot.settings.username || "")
                                textFormat: Text.PlainText
                                color: Commons.Color.foreground
                            }

                        }
                        Caption {
                            Layout.fillWidth: true
                            text: root.snapshot.settings.mode === "virtual"
                                ? "Virtual display " + (root.snapshot.settings.resolution || "")
                                : "Sharing " + (root.snapshot.settings.output || "")
                            visible: root.serving
                            opacity: 0.6
                        }
                        Caption {
                            Layout.fillWidth: true
                            visible: root.snapshot.state === "Connected"
                            text: "Disconnect ends the current session. Remote Desktop stays on and briefly restarts before accepting a new connection."
                            wrapMode: Text.Wrap
                            opacity: 0.6
                        }
                        RowLayout {
                            DesktopButton {
                                visible: root.snapshot.state === "Connected"
                                text: "Disconnect"
                                enabled: !root.busy
                                Accessible.name: "Disconnect the current RDP session and keep Remote Desktop on"
                                onClicked: root.backend.execute("disconnect")
                            }
                            DesktopButton { text: root.instructions ? "Hide connection help" : "How to connect"; onClicked: root.instructions = !root.instructions }
                            DesktopButton {
                                text: "Settings"
                                enabled: !root.busy
                                onClicked: { root.fillSettings(); root.editing = true; root.backend.execute("check") }
                            }
                        }
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        visible: !root.snapshot.configured || root.editing
                        enabled: !root.busy
                        Caption { text: "Share this desktop"; textFormat: Text.PlainText; color: Commons.Color.foreground }
                        Ui.Dropdown {
                            id: displayMode
                            Layout.fillWidth: true
                            label: "Display"
                            options: [{ value: "monitor", label: "Share a monitor" },
                                      { value: "virtual", label: "Virtual display" }]
                            value: root.chosenMode
                            onChanged: function(value) { root.chosenMode = value }
                        }
                        Ui.Dropdown {
                            id: monitor
                            visible: !root.virtualDisplay
                            Layout.fillWidth: true
                            label: "Monitor"
                            options: (root.capabilities.environment.outputs || []).map(function(item) { return { value: item.name, label: item.name } })
                            value: root.chosenOutput
                            onChanged: function(value) { root.chosenOutput = value }
                            onOptionsChanged: Qt.callLater(root.restoreChoices)
                        }
                        Ui.Dropdown {
                            id: resolution
                            visible: root.virtualDisplay
                            Layout.fillWidth: true
                            label: "Size"
                            options: [{ value: "1366x768", label: "1366 × 768" },
                                      { value: "1920x1080", label: "1920 × 1080" },
                                      { value: "1920x1200", label: "1920 × 1200" },
                                      { value: "2560x1440", label: "2560 × 1440" },
                                      { value: "2560x1600", label: "2560 × 1600" },
                                      { value: "2880x1800", label: "2880 × 1800" },
                                      { value: "3840x2160", label: "3840 × 2160" }]
                            value: root.chosenResolution
                            onChanged: function(value) { root.chosenResolution = value }
                        }
                        Ui.Dropdown {
                            id: displayScale
                            visible: root.virtualDisplay
                            Layout.fillWidth: true
                            label: "Scale"
                            options: [{ value: "1", label: "1× (standard)" },
                                      { value: "1.5", label: "1.5×" },
                                      { value: "2", label: "2× (HiDPI)" }]
                            value: root.chosenScale
                            onChanged: function(value) { root.chosenScale = value }
                        }
                        Ui.Dropdown {
                            id: frameRate
                            Layout.fillWidth: true
                            label: "Frame rate"
                            options: [{ value: "24", label: "24 fps" },
                                      { value: "30", label: "30 fps (default)" },
                                      { value: "45", label: "45 fps" },
                                      { value: "60", label: "60 fps" }]
                            value: root.chosenFps
                            onChanged: function(value) { root.chosenFps = value }
                        }
                        Caption {
                            Layout.fillWidth: true
                            text: "Higher rates ask more of this computer's video encoder. Lower it if the picture stutters."
                            wrapMode: Text.Wrap
                            opacity: 0.6
                        }
                        Caption {
                            Layout.fillWidth: true
                            visible: root.virtualDisplay
                            text: "A separate screen on this computer, sized to match the device you connect from. Nothing on the local monitors is shared."
                            wrapMode: Text.Wrap
                            opacity: 0.6
                        }
                        Ui.Dropdown {
                            id: network
                            Layout.fillWidth: true
                            label: "Network address"
                            options: (root.capabilities.environment.addresses || []).map(function(item) { return { value: item.address, label: item.address } })
                            value: root.chosenAddress
                            onChanged: function(value) { root.chosenAddress = value }
                            onOptionsChanged: Qt.callLater(root.restoreChoices)
                        }
                        Caption {
                            Layout.fillWidth: true
                            visible: (monitor.options.length === 0 && !root.virtualDisplay) || network.options.length === 0
                            text: "Connect a physical monitor and a private LAN or VPN, and they will appear here."
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Commons.Color.foreground
                        }
                        Caption { text: root.snapshot.configured ? "Login details" : "Create login details"; textFormat: Text.PlainText; color: Commons.Color.foreground }
                        GuardedField {
                            id: username
                            active: root.formActive
                            onPasteRequested: function(field) { root.pasteInto(field) }
                            Layout.fillWidth: true
                            placeholderText: "Username"
                            maximumLength: 64
                            Accessible.name: "RDP username"
                        }
                        GuardedField {
                            id: password
                            active: root.formActive
                            onPasteRequested: function(field) { root.pasteInto(field) }
                            Layout.fillWidth: true
                            placeholderText: root.snapshot.configured ? "New password (blank keeps current)" : "Password · at least 8 characters"
                            maximumLength: 256
                            echoMode: showPassword.checked ? TextInput.Normal : TextInput.Password
                            inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
                            Accessible.name: "RDP password"
                        }
                        RowLayout {
                            DesktopButton { text: "Generate password"; onClicked: root.backend.execute("generate-password") }
                            Ui.Toggle { id: showPassword; label: "Show"; Accessible.name: "Show password"; Layout.fillWidth: true; onClicked: checked = !checked }
                        }
                        Caption {
                            Layout.fillWidth: true
                            visible: !root.snapshot.configured
                            text: "Save these credentials before enabling. They are separate from your Linux login."
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Commons.Color.foreground
                            opacity: 0.7
                        }
                        ColumnLayout {
                            Layout.fillWidth: true
                            RowLayout {
                                Caption { text: "Port"; textFormat: Text.PlainText; color: Commons.Color.foreground }
                                GuardedField {
                                    id: port
                                    active: root.formActive
                                    pasteAllowed: false
                                    text: "3389"
                                    maximumLength: 5
                                    accepts: /[0-9]/
                                    inputMethodHints: Qt.ImhDigitsOnly
                                    Layout.preferredWidth: Style.space(110)
                                    Accessible.name: "RDP port"
                                }
                            }
                            Ui.Toggle { id: audio; label: "Share audio"; description: "Play on this computer and the remote device"; Layout.fillWidth: true; onClicked: checked = !checked }
                        }
                        Caption {
                            Layout.fillWidth: true
                            visible: !root.snapshot.configured
                            text: "Your screen and clipboard are shared. Locking and sleep still apply."
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Commons.Color.foreground
                        }
                        Caption {
                            Layout.fillWidth: true
                            visible: root.editing
                            text: root.serving ? "Saving restarts sharing and disconnects the current session." : "Saving keeps remote access off."
                            wrapMode: Text.Wrap
                            opacity: 0.7
                        }
                        RowLayout {
                            DesktopButton {
                                text: root.editing ? "Save settings" : "Enable Remote Desktop"
                                enabled: root.capabilities.compatible === true && network.options.length > 0
                                         && (root.virtualDisplay || monitor.options.length > 0)
                                onClicked: root.save(root.editing ? root.serving : true)
                            }
                            DesktopButton { visible: root.editing; text: "Cancel"; onClicked: { password.text = ""; root.editing = false } }
                        }
                    }

                    ColumnLayout {
                        visible: root.instructions && !root.editing
                        Layout.fillWidth: true
                        DesktopButton { text: "Save connection file (.rdp)"; enabled: !root.busy; onClicked: root.backend.execute("export") }
                        Caption {
                            Layout.fillWidth: true
                            text: "Android: connect Tailscale when using a Tailscale address, then add this PC in Windows App.\n\nWindows: open Remote Desktop Connection (mstsc), enter the address above and your RDP credentials. You can also open the exported connection file.\n\nMac: in Microsoft Windows App, import the .rdp file or choose Add PC and enter the address and RDP credentials.\n\nLinux: install freerdp, then run xfreerdp3 /v:<address> /u:<username> /f. Use that client rather than the Wayland or SDL ones.\n\nConnect both computers to the same LAN or private VPN. Do not forward the RDP port on your router. A sleeping or logged-out computer cannot be reached. Server Mode is an optional companion for sleep protection.\n\nIf Omarchy is locked, its normal unlock is still required after RDP authentication."
                            textFormat: Text.PlainText
                            wrapMode: Text.Wrap
                            color: Commons.Color.foreground
                        }
                        Caption {
                            Layout.fillWidth: true
                            text: "Before accepting the first certificate, compare its SHA-256 fingerprint:\n" + (root.snapshot.fingerprint || "Available after setup")
                            textFormat: Text.PlainText
                            wrapMode: Text.WrapAnywhere
                            color: Commons.Color.foreground
                        }
                    }

                    RowLayout {
                        visible: root.editing
                        DesktopButton {
                            visible: root.editing
                            text: root.confirmRemove ? "Confirm removal" : "Remove setup"
                            enabled: !root.busy
                            onClicked: {
                                if (!root.confirmRemove) { root.confirmRemove = true; return }
                                root.backend.execute("remove")
                                root.editing = false
                                root.confirmRemove = false
                            }
                        }
                    }
                }
            }
        }
    }
    // Qt reads the clipboard synchronously inside the shell process shared by every
    // plugin, with no limit on size or time, so a hostile clipboard owner could
    // stall the whole shell. Explicit paste is one way in: paste shortcuts,
    // middle-click primary selection and the context menu are all closed here, and
    // fields that allow pasting ask the helper's bounded, out-of-process reader
    // instead. The other way in needs no paste at all: on every clipboard change Qt
    // fetches the whole payload for any writable text input, just to decide whether
    // pasting is possible (until qtdeclarative 6.12.1). A read-only input never
    // makes that read on any Qt release, so these fields are never writable to Qt;
    // keystrokes are applied through Model.replaceRange and Model.eraseRange.
    component GuardedField: Ui.TextField {
        id: guarded
        property bool active: false
        property bool pasteAllowed: true
        // Characters this field takes, tested one at a time; null takes any.
        property var accepts: null
        signal pasteRequested(var field)
        readOnly: true
        ContextMenu.menu: null
        // Qt never paints a caret in a read-only input, but it keeps cursorRectangle
        // current as the cursor moves, so the field draws its own there.
        Rectangle {
            objectName: "caret"
            x: guarded.cursorRectangle.x
            y: guarded.cursorRectangle.y
            width: 2
            height: guarded.cursorRectangle.height
            color: Commons.Color.foreground
            visible: guarded.active && guarded.activeFocus
        }

        function adopt(result) {
            if (!result) return
            guarded.text = result.text
            guarded.cursorPosition = result.cursor
        }
        function replaceSelection(fragment) {
            guarded.adopt(Model.replaceRange(guarded.text, guarded.selectionStart, guarded.selectionEnd,
                                             fragment, guarded.maximumLength, guarded.accepts))
        }
        function eraseSelection(forward) {
            guarded.adopt(Model.eraseRange(guarded.text, guarded.selectionStart, guarded.selectionEnd, forward))
        }

        Keys.onPressed: function(event) {
            if (event.matches(StandardKey.Paste)) {
                event.accepted = true
                if (guarded.pasteAllowed && guarded.active) guarded.pasteRequested(guarded)
            } else if (event.key === Qt.Key_Menu) {
                event.accepted = true
            } else if (!guarded.active) {
                return
            } else if (event.key === Qt.Key_Backspace || event.key === Qt.Key_Delete) {
                event.accepted = true
                guarded.eraseSelection(event.key === Qt.Key_Delete)
            } else if (event.matches(StandardKey.Cut)) {
                event.accepted = true
                // Copying writes the clipboard, which is harmless; Qt refuses it for passwords.
                if (guarded.echoMode === TextInput.Normal && guarded.selectedText.length) {
                    guarded.copy()
                    guarded.eraseSelection(false)
                }
            } else if (Model.isTyped(event.text) && !(event.modifiers & (Qt.ControlModifier | Qt.MetaModifier))) {
                event.accepted = true
                guarded.replaceSelection(event.text)
            }
            // Anything else (arrows, Home/End, selection, Tab, Enter, Escape) is
            // left to Qt, which still navigates and selects in a read-only input.
        }
        MouseArea {
            anchors.fill: parent
            z: 2
            acceptedButtons: Qt.MiddleButton | Qt.RightButton
            onPressed: function(mouse) { mouse.accepted = true }
        }
    }

    component DesktopButton: Ui.Button {
        focusable: true
        bordered: false
    }

    component Caption: Label {
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        textFormat: Text.PlainText
        color: Commons.Color.foreground
    }

}
