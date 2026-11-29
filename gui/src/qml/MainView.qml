// Pantalla de inicio rediseñada para portátiles (ROG Ally / Steam Deck): estilo consola,
// todo navegable con el control. Solo muestra tus consolas; lo demás (búsqueda, agregar por IP,
// PSN, Steam, ajustes, salir) vive en un menú interno que se abre con ☰.
// Las acciones llaman a las mismas funciones de Chiaki que la versión original.
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Controls.impl

import org.streetpea.chiaking

Pane {
    id: consolePane
    padding: 0
    background: Rectangle { color: root.ui.bg }

    // ---------- Modelo ----------
    readonly property var consoles: {
        let a = [];
        const hosts = Chiaki.hosts;
        for (let i = 0; i < hosts.length; ++i) {
            if (hosts[i].display)
                a.push({ idx: i, h: hosts[i] });
        }
        return a;
    }
    readonly property bool hasConsoles: consoles.length > 0
    readonly property var current: hasConsoles && tilesView.currentIndex >= 0 && tilesView.currentIndex < consoles.length ? consoles[tilesView.currentIndex] : null
    readonly property var currentHost: current ? current.h : null

    readonly property var menuItems: {
        let a = [];
        a.push({ id: "discover", icon: "qrc:/icons/discover-" + (Chiaki.discoveryEnabled ? "" : "off-") + "24px.svg",
                 title: qsTr("Búsqueda de consolas"), detail: Chiaki.discoveryEnabled ? qsTr("Activada") : qsTr("Apagada") });
        a.push({ id: "manual", icon: "qrc:/icons/add-24px.svg", title: qsTr("Agregar consola por IP"), detail: "" });
        if (Chiaki.settings.psnAuthToken)
            a.push({ id: "psn", icon: "qrc:/icons/discover-24px.svg", title: qsTr("Actualizar consolas de PSN"), detail: "" });
        if (typeof Chiaki.createSteamShortcut === "function")
            a.push({ id: "steam", icon: "qrc:/icons/chiaking-logo-white.svg", title: qsTr("Acceso en Steam"), detail: "" });
        a.push({ id: "settings", icon: "qrc:/icons/settings-20px.svg", title: qsTr("Ajustes"), detail: "" });
        a.push({ id: "quit", icon: "", title: qsTr("Salir"), detail: "" });
        return a;
    }
    property bool menuOpen: false

    // ---------- Textos de estado ----------
    function stateText(h) {
        if (!h) return "";
        if (h.duid) return h.discovered ? qsTr("Registro automático disponible") : qsTr("Conexión remota vía PSN");
        if (h.state === "ready") return qsTr("Encendida");
        if (h.state === "standby") return qsTr("En reposo");
        return h.discovered ? qsTr("Detectada") : qsTr("Sin respuesta");
    }
    function stateColor(h) {
        if (!h) return root.ui.muted;
        if (h.duid) return root.ui.psn;
        if (h.state === "ready") return root.ui.ok;
        if (h.state === "standby") return root.ui.warn;
        return root.ui.muted;
    }
    function detailText(h) {
        if (!h) return "";
        let parts = [];
        if (h.address) parts.push(Chiaki.settings.streamerMode ? qsTr("IP oculta") : h.address);
        if (h.mac !== undefined && h.mac !== "") parts.push(h.registered ? qsTr("Registrada") : qsTr("Sin registrar"));
        if (!h.duid) parts.push(h.manual ? (h.discovered ? qsTr("Detectada + manual") : qsTr("Manual")) : qsTr("En tu red"));
        return parts.join("   ·   ");
    }
    // Brillo de la miniatura del fondo en la tarjeta: encendida, en reposo o sin respuesta.
    function portalLevel(h) {
        if (!h) return 0.3;
        if (h.duid || h.state === "ready") return 1.0;
        if (h.state === "standby") return 0.6;
        return 0.3;
    }
    function consoleName(h) {
        return h.name || (h.ps5 ? "PlayStation 5" : "PlayStation 4");
    }

    // ---------- Acciones ----------
    function play() {
        if (!current) {
            if (!Chiaki.discoveryEnabled) Chiaki.discoveryEnabled = true;
            else root.showManualHostDialog();
            return;
        }
        if (current.h.discovered) Chiaki.connectToHost(current.idx, current.h.name);
        else Chiaki.connectToHost(current.idx);
    }
    function canWake(h) { return h && h.registered && !h.duid && !h.discovered; }
    // Lo que hace A ahora mismo; lo comparten el botón grande y la barra de ayuda
    function primaryLabel() {
        const h = currentHost;
        if (h) return h.registered || h.duid ? qsTr("Jugar") : qsTr("Registrar");
        return Chiaki.discoveryEnabled ? qsTr("Agregar por IP") : qsTr("Activar búsqueda");
    }
    function canRemove(h) { return h && (h.manual || (h.discovered && !h.registered)); }
    function wakeUp() {
        if (canWake(currentHost)) Chiaki.wakeUpHost(current.idx);
    }
    function removeHost() {
        const h = currentHost;
        if (!canRemove(h)) return;
        const idx = current.idx;
        if (h.manual)
            root.showConfirmDialog(qsTr("Eliminar consola"), qsTr("¿Seguro que quieres eliminar esta consola?"), () => Chiaki.deleteHost(idx));
        else
            root.showConfirmDialog(qsTr("Ocultar consola"), qsTr("¿Seguro que quieres ocultar esta consola?") + "\n\n" + qsTr("Puedes volver a mostrarla en Ajustes → Consolas → Consolas ocultas."), () => Chiaki.hideHost(h.mac, h.name));
    }
    function askQuit() {
        root.showConfirmDialog(qsTr("Salir"), qsTr("¿Cerrar %1?").arg(root.ui.appName), () => root.playPowerOff(qsTr("Hasta luego"), () => Qt.quit()));
    }
    function openMenu() { menuList.currentIndex = 0; menuOpen = true; }
    function closeMenu() { menuOpen = false; }
    function runMenuItem(item) {
        if (!item) return;
        switch (item.id) {
        case "discover": Chiaki.discoveryEnabled = !Chiaki.discoveryEnabled; return; // el menú sigue abierto
        case "manual": closeMenu(); root.showManualHostDialog(); break;
        case "psn": closeMenu(); Chiaki.refreshPsnToken(); break;
        case "steam": closeMenu(); root.showSteamShortcutDialog(false); break;
        case "settings": closeMenu(); root.showSettingsDialog(); break;
        case "quit": closeMenu(); askQuit(); break;
        }
    }

    // ---------- Arranque (igual que el original) ----------
    StackView.onActivated: {
        forceActiveFocus(Qt.TabFocusReason);
        if (!Chiaki.autoConnect && !root.initialAsk && !Chiaki.window.directStream) {
            root.initialAsk = true;
            if (Chiaki.settings.addSteamShortcutAsk && (typeof Chiaki.createSteamShortcut === "function"))
                root.showRemindDialog(qsTr("Portada y controles oficiales de Steam"), qsTr("¿Quieres crear o actualizar el acceso en Steam\ncon la portada y la configuración de control oficiales?") + "\n\n" + qsTr("(Si dices que no, puedes hacerlo después desde el menú ☰ o con L3.)"), false, () => root.showSteamShortcutDialog(true));
            else if (Chiaki.settings.remotePlayAsk) {
                if (!Chiaki.settings.psnRefreshToken || !Chiaki.settings.psnAuthToken || !Chiaki.settings.psnAuthTokenExpiry || !Chiaki.settings.psnAccountId)
                    root.showRemindDialog(qsTr("Remote Play vía PSN"), qsTr("¿Quieres conectar tu cuenta de PSN?\nPermite:\n- Registro automático de la consola\n- Jugar fuera de casa sin abrir puertos") + "\n\n" + qsTr("(Si dices que no, puedes hacerlo después en Ajustes → Config.)"), true, () => root.showPSNTokenDialog(false));
                else
                    Chiaki.settings.remotePlayAsk = false;
            }
        }
    }

    // ---------- Control ----------
    Keys.onLeftPressed: if (!bootGuard() && !menuOpen) tilesView.decrementCurrentIndex()
    Keys.onRightPressed: if (!bootGuard() && !menuOpen) tilesView.incrementCurrentIndex()
    Keys.onUpPressed: if (!bootGuard() && menuOpen) menuList.decrementCurrentIndex()
    Keys.onDownPressed: if (!bootGuard() && menuOpen) menuList.incrementCurrentIndex()
    Keys.onReturnPressed: if (!bootGuard()) menuOpen ? runMenuItem(menuItems[menuList.currentIndex]) : play()
    Keys.onYesPressed: if (!bootGuard() && !menuOpen) wakeUp()
    Keys.onNoPressed: if (!bootGuard() && !menuOpen) removeHost()
    Keys.onMenuPressed: if (!bootGuard()) menuOpen ? closeMenu() : openMenu()
    Keys.onEscapePressed: if (!bootGuard()) menuOpen ? closeMenu() : askQuit()
    Keys.onPressed: (event) => {
        if (bootGuard()) {
            event.accepted = true;
            return;
        }
        if (event.modifiers || menuOpen)
            return;
        switch (event.key) {
        case Qt.Key_PageUp:
            if (currentHost && currentHost.registered) root.showConsolePinDialog(current.idx);
            event.accepted = true;
            break;
        case Qt.Key_PageDown:
            if (Chiaki.settings.psnAuthToken) Chiaki.refreshPsnToken();
            event.accepted = true;
            break;
        case Qt.Key_F1:
            if (typeof Chiaki.createSteamShortcut === "function") root.showSteamShortcutDialog(false);
            event.accepted = true;
            break;
        case Qt.Key_F2:
            root.showManualHostDialog();
            event.accepted = true;
            break;
        }
    }

    // Fondo «Portal» (AmbientBackground.qml): la primera vez corre el arranque y luego queda el
    // pulso, que persiste en el inicio hasta que te conectas. La interfaz aparece al terminar.
    AmbientBackground {
        id: ambient
        anchors.fill: parent
        boot: !root.bootDone
        bootTitle: root.ui.appShortName
        bootSubtitle: root.ui.appProduct
        onBootFinished: root.bootDone = true
    }
    property real uiReveal: root.bootDone ? 1 : 0
    Timer { // seguro: la interfaz nunca se queda oculta
        interval: 9000
        running: !root.bootDone
        onTriggered: root.bootDone = true
    }
    Behavior on uiReveal { NumberAnimation { duration: 700; easing.type: Easing.OutCubic } }
    // Durante el arranque cualquier botón o toque lo salta.
    function bootGuard() {
        if (root.bootDone)
            return false;
        ambient.skipBoot();
        root.bootDone = true;
        return true;
    }
    MouseArea {
        anchors.fill: parent
        z: 1000
        enabled: !root.bootDone
        visible: enabled
        onPressed: consolePane.bootGuard()
    }

    // ---------- Barra superior ----------
    RowLayout {
        id: topBar
        opacity: consolePane.uiReveal
        anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: 28; leftMargin: 56; rightMargin: 56 }
        height: 48
        spacing: 24

        // Marca: «ATENEA» marcado y «: Portal» más ligero
        Row {
            Layout.alignment: Qt.AlignVCenter
            Label {
                text: root.ui.appShortName
                font.pixelSize: 30
                font.weight: Font.Bold
                font.letterSpacing: 3
                color: root.ui.text
            }
            Label {
                text: ": " + root.ui.appProduct
                font.pixelSize: 30
                font.weight: Font.Light
                font.letterSpacing: 1
                color: root.ui.muted
            }
        }
        Item { Layout.fillWidth: true }
        Row {
            spacing: 10
            visible: Chiaki.discoveryEnabled
            Rectangle {
                width: 12; height: 12; radius: 6
                anchors.verticalCenter: parent.verticalCenter
                color: root.ui.ok
                SequentialAnimation on opacity {
                    loops: Animation.Infinite
                    NumberAnimation { from: 1; to: 0.3; duration: 900 }
                    NumberAnimation { from: 0.3; to: 1; duration: 900 }
                }
            }
            Label { text: qsTr("Buscando"); color: root.ui.muted; font.pixelSize: 20 }
        }
        Label {
            visible: !!Chiaki.settings.psnAuthToken
            text: "PSN"
            color: root.ui.psn
            font.pixelSize: 20
            font.weight: Font.DemiBold
        }
        Label {
            id: clock
            color: root.ui.text
            font.pixelSize: 26
            font.weight: Font.Medium
            text: Qt.formatTime(new Date(), "hh:mm")
            Timer {
                interval: 10000; running: true; repeat: true
                onTriggered: clock.text = Qt.formatTime(new Date(), "hh:mm")
            }
        }
        // Botón de menú para toque o mouse.
        Rectangle {
            Layout.preferredWidth: 48; Layout.preferredHeight: 48
            radius: 24
            color: menuMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
            IconImage {
                anchors.centerIn: parent
                width: 26; height: 26
                sourceSize: Qt.size(width, height)
                source: "qrc:/icons/options.svg"
                color: root.ui.text
            }
            MouseArea { id: menuMouse; anchors.fill: parent; hoverEnabled: true; onClicked: consolePane.menuOpen ? consolePane.closeMenu() : consolePane.openMenu() }
        }
    }

    // ---------- Héroe ----------
    Item {
        id: hero
        opacity: consolePane.uiReveal
        anchors { top: topBar.bottom; left: parent.left; right: parent.right; bottom: tilesView.top; leftMargin: 80; rightMargin: 80 }

        // A la derecha no hay imagen de la consola: ahí están las líneas del fondo «Portal».
        ColumnLayout {
            anchors { left: parent.left; verticalCenter: parent.verticalCenter; right: parent.right; rightMargin: parent.width * 0.38 }
            spacing: 14

            Rectangle { // chip de estado
                visible: !!consolePane.currentHost
                Layout.preferredHeight: 40
                Layout.preferredWidth: chipText.implicitWidth + 48
                radius: 20
                color: Qt.rgba(1, 1, 1, 0.08)
                border.color: Qt.rgba(1, 1, 1, 0.12)
                Row {
                    anchors.centerIn: parent
                    spacing: 10
                    Rectangle {
                        width: 12; height: 12; radius: 6
                        anchors.verticalCenter: parent.verticalCenter
                        color: consolePane.stateColor(consolePane.currentHost)
                    }
                    Label {
                        id: chipText
                        text: consolePane.stateText(consolePane.currentHost)
                        color: root.ui.text
                        font.pixelSize: 20
                    }
                }
            }
            Label {
                Layout.fillWidth: true
                text: consolePane.currentHost ? consolePane.consoleName(consolePane.currentHost) : qsTr("Encuentra tu PS5")
                color: root.ui.text
                font.pixelSize: 72
                font.weight: Font.Bold
                elide: Text.ElideRight
            }
            Label {
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                text: consolePane.currentHost ? consolePane.detailText(consolePane.currentHost)
                      : (Chiaki.discoveryEnabled
                         ? qsTr("Buscando en tu red… La PS5 debe estar encendida o en reposo y en la misma red.")
                         : qsTr("La búsqueda está apagada. Actívala para encontrar tu consola."))
                color: root.ui.muted
                font.pixelSize: 24
            }
            Label {
                Layout.fillWidth: true
                visible: !!(consolePane.currentHost && consolePane.currentHost.app)
                text: consolePane.currentHost && consolePane.currentHost.app ? qsTr("Jugando: %1").arg(consolePane.currentHost.app) : ""
                color: root.ui.text
                font.pixelSize: 24
                elide: Text.ElideRight
            }
            Rectangle { // botón principal
                Layout.topMargin: 18
                Layout.preferredHeight: 68
                Layout.preferredWidth: primaryRow.implicitWidth + 64
                radius: 34
                color: root.ui.accent
                Row {
                    id: primaryRow
                    anchors.centerIn: parent
                    spacing: 14
                    Image {
                        width: 36; height: 36
                        anchors.verticalCenter: parent.verticalCenter
                        sourceSize: Qt.size(width, height)
                        source: root.controllerButton("cross")
                    }
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: consolePane.primaryLabel()
                        color: "white"
                        font.pixelSize: 28
                        font.weight: Font.DemiBold
                    }
                }
                MouseArea { anchors.fill: parent; onClicked: consolePane.play() }
            }
        }
    }

    // ---------- Carrusel: solo tus consolas ----------
    ListView {
        id: tilesView
        opacity: consolePane.uiReveal
        anchors { left: parent.left; right: parent.right; bottom: hintBar.top; bottomMargin: 30 }
        height: consolePane.hasConsoles ? 230 : 0
        visible: consolePane.hasConsoles
        orientation: ListView.Horizontal
        spacing: 24
        leftMargin: 80
        rightMargin: 80
        model: consolePane.consoles
        highlightMoveDuration: 220
        currentIndex: 0
        onCountChanged: if (currentIndex < 0 || currentIndex >= count) currentIndex = 0

        delegate: Item {
            id: tile
            required property var modelData
            required property int index
            readonly property bool isCurrent: ListView.isCurrentItem
            width: 340
            height: tilesView.height

            Rectangle {
                anchors.centerIn: parent
                width: parent.width
                height: parent.height - 20
                radius: 22
                scale: tile.isCurrent ? 1.06 : 1.0
                color: tile.isCurrent ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                border.width: tile.isCurrent ? 4 : 1
                border.color: tile.isCurrent ? "white" : Qt.rgba(1, 1, 1, 0.10)
                Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
                Behavior on color { ColorAnimation { duration: 180 } }

                ColumnLayout {
                    anchors { fill: parent; margins: 22 }
                    spacing: 8
                    // Miniatura del fondo «Portal» en lugar del dibujo de la consola; late en la elegida.
                    Rectangle {
                        id: thumb
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: 14
                        color: "#000000"
                        clip: true
                        property real breath: 0
                        SequentialAnimation on breath {
                            running: tile.isCurrent && consolePane.visible
                            loops: Animation.Infinite
                            NumberAnimation { from: 0; to: 1; duration: 2600; easing.type: Easing.InOutSine }
                            NumberAnimation { from: 1; to: 0; duration: 2600; easing.type: Easing.InOutSine }
                        }
                        Image {
                            height: parent.height * 0.92
                            width: height * 336 / 620
                            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                            source: "qrc:/icons/portal-thumb.png"
                            smooth: true
                            mipmap: true
                            opacity: consolePane.portalLevel(tile.modelData.h) * (0.78 + 0.22 * thumb.breath)
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        text: consolePane.consoleName(tile.modelData.h)
                        color: root.ui.text
                        font.pixelSize: 22
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Row {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8
                        Rectangle {
                            width: 10; height: 10; radius: 5
                            anchors.verticalCenter: parent.verticalCenter
                            color: consolePane.stateColor(tile.modelData.h)
                        }
                        Label {
                            text: consolePane.stateText(tile.modelData.h)
                            color: root.ui.muted
                            font.pixelSize: 17
                        }
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        if (tilesView.currentIndex === tile.index) consolePane.play();
                        else tilesView.currentIndex = tile.index;
                        consolePane.forceActiveFocus();
                    }
                }
            }
        }
    }

    // ---------- Barra de botones del control ----------
    Rectangle {
        id: hintBar
        opacity: consolePane.uiReveal
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: 76
        // Opaca: las líneas del fondo se apoyan en ella como en un piso, con un degradado.
        color: "#000000"
        Rectangle {
            anchors { left: parent.left; right: parent.right; bottom: parent.top }
            height: 30
            gradient: Gradient {
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 1.0; color: "#000000" }
            }
        }
        Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Qt.rgba(1, 1, 1, 0.08) }

        component Hint: Row {
            property string glyph
            property url icon
            property string label
            spacing: 10
            Image {
                visible: !!parent.glyph
                width: 34; height: 34
                anchors.verticalCenter: parent.verticalCenter
                sourceSize: Qt.size(width, height)
                source: parent.glyph ? root.controllerButton(parent.glyph) : ""
            }
            IconImage {
                visible: !parent.glyph
                width: 34; height: 34
                anchors.verticalCenter: parent.verticalCenter
                sourceSize: Qt.size(width, height)
                source: parent.glyph ? "" : parent.icon
                color: root.ui.text
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: parent.label
                color: root.ui.text
                font.pixelSize: 21
            }
        }

        Label {
            anchors { left: parent.left; leftMargin: 56; verticalCenter: parent.verticalCenter }
            visible: consolePane.hasConsoles && consolePane.consoles.length > 1 && !consolePane.menuOpen
            text: "◀ ▶  " + qsTr("Cambiar consola")
            color: root.ui.muted
            font.pixelSize: 21
        }

        Row {
            anchors { right: parent.right; rightMargin: 56; verticalCenter: parent.verticalCenter }
            spacing: 40
            visible: !consolePane.menuOpen
            Hint { glyph: "cross"; label: consolePane.primaryLabel() }
            Hint { glyph: "pyramid"; label: qsTr("Despertar"); visible: consolePane.canWake(consolePane.currentHost) }
            Hint { glyph: "box"; label: consolePane.currentHost && consolePane.currentHost.manual ? qsTr("Eliminar") : qsTr("Ocultar"); visible: consolePane.canRemove(consolePane.currentHost) }
            Hint { icon: "qrc:/icons/l1.svg"; label: qsTr("PIN"); visible: !!(consolePane.currentHost && consolePane.currentHost.registered) }
            Hint { icon: "qrc:/icons/options.svg"; label: qsTr("Menú") }
        }
        Row {
            anchors { right: parent.right; rightMargin: 56; verticalCenter: parent.verticalCenter }
            spacing: 40
            visible: consolePane.menuOpen
            Hint { glyph: "cross"; label: qsTr("Elegir") }
            Hint { glyph: "moon"; label: qsTr("Cerrar") }
        }
    }

    // =====================================================================
    // Menú interno (☰): búsqueda, agregar por IP, PSN, Steam, ajustes, salir.
    // =====================================================================
    Rectangle { // velo
        anchors.fill: parent
        color: "black"
        opacity: consolePane.menuOpen ? 0.5 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 200 } }
        MouseArea { anchors.fill: parent; enabled: consolePane.menuOpen; onClicked: consolePane.closeMenu() }
    }
    Rectangle {
        id: menuPanel
        width: 600
        anchors { top: parent.top; bottom: hintBar.top }
        x: consolePane.menuOpen ? parent.width - width : parent.width
        Behavior on x { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
        visible: x < parent.width
        color: root.ui.surface
        Rectangle { anchors { left: parent.left; top: parent.top; bottom: parent.bottom } width: 1; color: Qt.rgba(1, 1, 1, 0.08) }

        Label {
            id: menuTitle
            anchors { top: parent.top; left: parent.left; topMargin: 40; leftMargin: 40 }
            text: qsTr("Menú")
            color: root.ui.text
            font.pixelSize: 40
            font.weight: Font.Bold
        }

        ListView {
            id: menuList
            anchors { top: menuTitle.bottom; left: parent.left; right: parent.right; bottom: parent.bottom; topMargin: 30; leftMargin: 24; rightMargin: 24 }
            model: consolePane.menuItems
            spacing: 8
            clip: true
            interactive: false
            delegate: Rectangle {
                id: row
                required property var modelData
                required property int index
                readonly property bool sel: ListView.isCurrentItem
                width: ListView.view.width
                height: 84
                radius: 16
                color: sel ? Qt.rgba(1, 1, 1, 0.12) : "transparent"
                border.width: sel ? 3 : 0
                border.color: "white"
                RowLayout {
                    anchors { fill: parent; leftMargin: 22; rightMargin: 22 }
                    spacing: 20
                    Item {
                        Layout.preferredWidth: 36; Layout.preferredHeight: 36
                        IconImage {
                            anchors.fill: parent
                            visible: row.modelData.icon !== ""
                            sourceSize: Qt.size(width, height)
                            source: row.modelData.icon
                            color: root.ui.text
                        }
                        Label {
                            anchors.centerIn: parent
                            visible: row.modelData.icon === ""
                            text: "⏻"
                            font.pixelSize: 30
                            color: root.ui.text
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        text: row.modelData.title
                        color: root.ui.text
                        font.pixelSize: 26
                        elide: Text.ElideRight
                    }
                    Label {
                        visible: row.modelData.detail !== ""
                        text: row.modelData.detail
                        color: row.modelData.id === "discover" && Chiaki.discoveryEnabled ? root.ui.ok : root.ui.muted
                        font.pixelSize: 22
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: { menuList.currentIndex = row.index; consolePane.runMenuItem(row.modelData); }
                }
            }
        }
    }

    Label {
        anchors { right: parent.right; bottom: hintBar.top; rightMargin: 24; bottomMargin: 8 }
        text: "v" + Qt.application.version
        opacity: consolePane.uiReveal
        color: Qt.rgba(1, 1, 1, 0.22)
        font.pixelSize: 15
    }
}
