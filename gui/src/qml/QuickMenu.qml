// Menú rápido en juego del rediseño handheld (estilo consola).
// Fila de mosaicos grandes que se recorre con la cruceta:
//   ◀ ▶ moverse · A elegir · ▲ ▼ ajustar (volumen / zoom) · B o ☰ cerrar.
// Lo usan el menú integrado de StreamView (Vulkan) y StreamMenuWindow (OpenGL).
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Controls.Material
import QtQuick.Controls.impl

import org.streetpea.chiaking

FocusScope {
    id: qm

    signal closeRequested()
    signal displaySettingsRequested()
    signal placeboSettingsRequested()

    // Lo que hay que enfocar al abrir (lo usa view.grabInput).
    property Item initialFocusItem: tiles

    readonly property int psButton: 1 << 15        // CHIAKI_CONTROLLER_BUTTON_PS
    readonly property int touchpadButton: 1 << 14  // CHIAKI_CONTROLLER_BUTTON_TOUCHPAD
    readonly property bool connected: !!Chiaki.session && Chiaki.session.connected

    // Acción peligrosa que espera una segunda pulsación ("rest" o "disconnect").
    property string armed: ""

    readonly property var presets: [
        { v: ChiakiWindow.VideoPreset.Fast, n: qsTr("Rápido") },
        { v: ChiakiWindow.VideoPreset.Default, n: qsTr("Equilibrado") },
        { v: ChiakiWindow.VideoPreset.HighQuality, n: qsTr("Alta calidad") },
        { v: ChiakiWindow.VideoPreset.HighQualitySpatial, n: qsTr("Alta + espacial") },
        { v: ChiakiWindow.VideoPreset.HighQualityAdvancedSpatial, n: qsTr("Alta + espacial avanzado") },
        { v: ChiakiWindow.VideoPreset.Custom, n: qsTr("Personalizado") }
    ]

    readonly property var items: {
        let a = [
            { id: "resume", icon: "qrc:/icons/hh-play.svg", title: qsTr("Volver al juego") },
            { id: "ps", icon: "", title: qsTr("Botón PS") },
            { id: "touchpad", icon: "qrc:/icons/hh-touchpad.svg", title: qsTr("Panel táctil") },
            { id: "mic", icon: "", title: qsTr("Micrófono") },
            { id: "volume", icon: "qrc:/icons/hh-volume.svg", title: qsTr("Volumen") },
            { id: "rumble", icon: "qrc:/icons/hh-vibration.svg", title: qsTr("Vibración") },
            { id: "view", icon: "qrc:/icons/hh-aspect.svg", title: qsTr("Imagen") },
            { id: "quality", icon: "qrc:/icons/hh-quality.svg", title: qsTr("Calidad") },
            { id: "display", icon: "qrc:/icons/hh-display.svg", title: qsTr("Pantalla") }
        ];
        if (Chiaki.frameGenerationAvailable)
            a.push({ id: "framegen", icon: "qrc:/icons/hh-framegen.svg", title: qsTr("Fluidez") });
        if (Chiaki.window.videoPreset == ChiakiWindow.VideoPreset.Custom)
            a.push({ id: "placebo", icon: "qrc:/icons/hh-tune.svg", title: qsTr("Ajuste fino") });
        a.push({ id: "rest", icon: "qrc:/icons/hh-moon.svg", title: qsTr("Reposo de la PS5") });
        a.push({ id: "disconnect", icon: "qrc:/icons/hh-power.svg", title: qsTr("Desconectar") });
        return a;
    }

    // Fuerza de la vibración, en el orden de RumbleHapticsIntensity.
    readonly property var rumbleLevels: [qsTr("Apagada"), qsTr("Muy suave"), qsTr("Suave"), qsTr("Normal"), qsTr("Fuerte"), qsTr("Máxima")]

    // ---------- Estado de cada mosaico ----------
    function presetIndex() {
        for (let i = 0; i < presets.length; ++i)
            if (presets[i].v == Chiaki.window.videoPreset)
                return i;
        return -1;
    }
    function zoomText() {
        const v = Chiaki.window.ZoomFactor;
        if (v === -1) return qsTr("Sin barras negras");
        return qsTr("Zoom %1x").arg((v >= 0 ? v + 1 : v).toFixed(2));
    }
    function detail(id) {
        switch (id) {
        case "mic":
            if (!connected) return qsTr("Sin conexión");
            return Chiaki.session.muted ? qsTr("Silenciado") : qsTr("Activado");
        case "volume": return Math.round(Chiaki.settings.audioVolume / 128 * 100) + " %";
        case "rumble": return rumbleLevels[Math.max(0, Math.min(5, Chiaki.settings.rumbleHapticsIntensity))];
        case "view":
            if (Chiaki.window.videoMode == ChiakiWindow.VideoMode.Zoom) return zoomText();
            if (Chiaki.window.videoMode == ChiakiWindow.VideoMode.Stretch) return qsTr("Estirada");
            return qsTr("Normal");
        case "quality": { const i = presetIndex(); return i >= 0 ? presets[i].n : ""; }
        case "framegen":
            if (!Chiaki.settings.frameGeneration) return qsTr("Original");
            return Chiaki.frameGenerationSession ? qsTr("30 → 60 fps") : qsTr("Al reconectar");
        case "rest": return armed === "rest" ? qsTr("Pulsa A otra vez") : qsTr("Desconecta y duerme la consola");
        case "disconnect": return armed === "disconnect" ? qsTr("Pulsa A otra vez") : qsTr("La consola sigue encendida");
        case "ps": return qsTr("Centro de control");
        case "touchpad": return qsTr("Clic del panel");
        }
        return "";
    }
    function adjustHint(id) {
        if (id === "volume" || id === "rumble") return true;
        if (id === "view" && Chiaki.window.videoMode == ChiakiWindow.VideoMode.Zoom) return true;
        return false;
    }

    // ---------- Acciones ----------
    function tapLater(button) {
        // El menú bloquea la entrada a la consola; se cierra primero y el toque va después.
        qm.closeRequested();
        tapTimer.button = button;
        tapTimer.restart();
    }
    function activate(id) {
        if (armed !== "" && armed !== id)
            armed = "";
        switch (id) {
        case "resume": qm.closeRequested(); break;
        case "ps": tapLater(psButton); break;
        case "touchpad": tapLater(touchpadButton); break;
        case "mic": if (connected) Chiaki.session.muted = !Chiaki.session.muted; break;
        case "volume": break;
        case "rumble": setRumble((Chiaki.settings.rumbleHapticsIntensity + 1) % rumbleLevels.length); break;
        case "view": {
            const m = Chiaki.window.videoMode;
            Chiaki.window.videoMode = m == ChiakiWindow.VideoMode.Normal ? ChiakiWindow.VideoMode.Zoom
                                    : m == ChiakiWindow.VideoMode.Zoom ? ChiakiWindow.VideoMode.Stretch
                                    : ChiakiWindow.VideoMode.Normal;
            break;
        }
        case "quality": {
            const next = presets[(presetIndex() + 1) % presets.length].v;
            Chiaki.window.videoPreset = next;
            Chiaki.settings.videoPreset = next;
            break;
        }
        case "framegen": Chiaki.settings.frameGeneration = !Chiaki.settings.frameGeneration; break;
        case "display": qm.displaySettingsRequested(); break;
        case "placebo": qm.placeboSettingsRequested(); break;
        case "rest":
        case "disconnect":
            if (armed === id) {
                armed = "";
                if (Chiaki.session) {
                    Chiaki.stopSession(id === "rest");
                    if (id === "rest")
                        root.playPowerOff(qsTr("Poniendo la PS5 en reposo"));
                } else {
                    qm.closeRequested();
                }
            } else {
                armed = id;
                disarmTimer.restart();
            }
            break;
        }
    }
    // Guarda la fuerza, la aplica a la sesión en curso y da un pulso corto para sentirla.
    function setRumble(level) {
        Chiaki.settings.rumbleHapticsIntensity = level;
        if (Chiaki.session) {
            Chiaki.session.SetRumbleIntensity(level);
            Chiaki.session.PreviewRumble();
        }
    }
    function adjust(id, up) {
        if (id === "rumble") {
            setRumble(Math.max(0, Math.min(rumbleLevels.length - 1, Chiaki.settings.rumbleHapticsIntensity + (up ? 1 : -1))));
        } else if (id === "volume") {
            Chiaki.settings.audioVolume = Math.max(0, Math.min(128, Chiaki.settings.audioVolume + (up ? 8 : -8)));
        } else if (id === "view" && Chiaki.window.videoMode == ChiakiWindow.VideoMode.Zoom) {
            const v = Math.max(-1, Math.min(4, Math.round((Chiaki.window.ZoomFactor + (up ? 0.05 : -0.05)) * 100) / 100));
            Chiaki.window.ZoomFactor = v;
            Chiaki.settings.sZoomFactor = v;
        }
    }

    Timer {
        id: tapTimer
        property int button
        interval: 350
        onTriggered: {
            if (!Chiaki.session) return;
            Chiaki.session.SetVirtualButton(button, true);
            releaseTimer.button = button;
            releaseTimer.restart();
        }
    }
    Timer {
        id: releaseTimer
        property int button
        interval: 120
        onTriggered: if (Chiaki.session) Chiaki.session.SetVirtualButton(button, false)
    }
    Timer { id: disarmTimer; interval: 3500; onTriggered: qm.armed = "" }

    onVisibleChanged: if (!visible) armed = ""

    // ---------- Fondo del panel ----------
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(0.03, 0.04, 0.08, 0.80) }
            GradientStop { position: 1.0; color: Qt.rgba(0.02, 0.03, 0.06, 0.95) }
        }
        Rectangle { anchors { left: parent.left; right: parent.right; top: parent.top } height: 1; color: Qt.rgba(1, 1, 1, 0.12) }
    }

    // ---------- Encabezado: conexión y estadísticas ----------
    RowLayout {
        id: header
        anchors { top: parent.top; left: parent.left; right: parent.right; topMargin: 18; leftMargin: 40; rightMargin: 40 }
        spacing: 26
        Rectangle {
            width: 12; height: 12; radius: 6
            color: qm.connected ? root.ui.ok : root.ui.warn
        }
        Label {
            text: {
                if (!Chiaki.session) return "";
                const host = Chiaki.settings.streamerMode ? qsTr("tu consola") : Chiaki.session.host;
                return qm.connected ? qsTr("Conectado a %1").arg(host) : qsTr("Conectando a %1").arg(host);
            }
            color: root.ui.text
            font.pixelSize: 20
            font.weight: Font.DemiBold
        }
        Item { Layout.fillWidth: true }
        Label {
            visible: !!Chiaki.session
            text: Chiaki.session ? qsTr("%1 Mbps").arg(Chiaki.session.measuredBitrate.toFixed(1)) : ""
            color: root.ui.psn
            font.pixelSize: 20
            font.weight: Font.DemiBold
        }
        Label {
            visible: !!Chiaki.session
            text: qsTr("pérdida %1 %").arg((((Chiaki.session && isFinite(Chiaki.session.averagePacketLoss)) ? Chiaki.session.averagePacketLoss : 0) * 100).toFixed(1))
            color: root.ui.muted
            font.pixelSize: 18
        }
        Label {
            visible: Chiaki.window.droppedFrames > 0
            text: qsTr("%1 cuadros perdidos").arg(Chiaki.window.droppedFrames)
            color: "#ef9a9a"
            font.pixelSize: 18
        }
    }

    // ---------- Mosaicos ----------
    ListView {
        id: tiles
        anchors { left: parent.left; right: parent.right; top: header.bottom; bottom: hints.top; topMargin: 14; bottomMargin: 6 }
        orientation: ListView.Horizontal
        spacing: 16
        leftMargin: 40
        rightMargin: 40
        model: qm.items
        focus: true
        highlightMoveDuration: 160
        highlightRangeMode: ListView.ApplyRange
        preferredHighlightBegin: 40
        preferredHighlightEnd: width - 200
        keyNavigationEnabled: false

        Keys.onLeftPressed: { qm.armed = ""; decrementCurrentIndex(); }
        Keys.onRightPressed: { qm.armed = ""; incrementCurrentIndex(); }
        Keys.onUpPressed: if (currentItem) qm.adjust(qm.items[currentIndex].id, true)
        Keys.onDownPressed: if (currentItem) qm.adjust(qm.items[currentIndex].id, false)
        Keys.onReturnPressed: if (currentItem) qm.activate(qm.items[currentIndex].id)
        Keys.onEscapePressed: qm.closeRequested()
        Keys.onMenuPressed: qm.closeRequested()

        delegate: Item {
            id: tile
            required property var modelData
            required property int index
            readonly property bool sel: ListView.isCurrentItem
            readonly property bool danger: modelData.id === "rest" || modelData.id === "disconnect"
            readonly property bool isArmed: qm.armed === modelData.id
            width: 168
            height: ListView.view.height

            Rectangle {
                anchors.centerIn: parent
                width: parent.width
                height: parent.height - 12
                radius: 20
                scale: tile.sel ? 1.05 : 1.0
                color: tile.isArmed ? Qt.rgba(0.76, 0.23, 0.23, 0.85)
                     : tile.sel ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.06)
                border.width: tile.sel ? 3 : 1
                border.color: tile.sel ? "white" : Qt.rgba(1, 1, 1, 0.10)
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                Behavior on color { ColorAnimation { duration: 140 } }

                ColumnLayout {
                    anchors { fill: parent; margins: 14 }
                    spacing: 4
                    Item {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        IconImage {
                            anchors.centerIn: parent
                            width: 40; height: 40
                            sourceSize: Qt.size(width, height)
                            visible: tile.modelData.icon !== ""
                            source: tile.modelData.icon
                            color: tile.danger && !tile.isArmed ? "#ffb4a8" : root.ui.text
                        }
                        IconImage { // micrófono: cambia según el estado
                            anchors.centerIn: parent
                            width: 40; height: 40
                            sourceSize: Qt.size(width, height)
                            visible: tile.modelData.id === "mic"
                            source: Chiaki.session && Chiaki.session.muted ? "qrc:/icons/hh-mic-off.svg" : "qrc:/icons/hh-mic.svg"
                            color: qm.connected ? root.ui.text : root.ui.muted
                        }
                        Label { // botón PS
                            anchors.centerIn: parent
                            visible: tile.modelData.id === "ps"
                            text: "PS"
                            color: root.ui.text
                            font.pixelSize: 30
                            font.weight: Font.Black
                        }
                    }
                    Label {
                        Layout.fillWidth: true
                        text: tile.modelData.title
                        color: root.ui.text
                        font.pixelSize: 18
                        font.weight: Font.DemiBold
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }
                    Label {
                        Layout.fillWidth: true
                        text: qm.detail(tile.modelData.id)
                        visible: text !== ""
                        color: tile.isArmed ? "white" : root.ui.muted
                        font.pixelSize: 14
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        tiles.currentIndex = tile.index;
                        tiles.forceActiveFocus();
                        qm.activate(tile.modelData.id);
                    }
                }
            }
        }
    }

    // ---------- Ayuda de botones ----------
    Row {
        id: hints
        anchors { right: parent.right; bottom: parent.bottom; rightMargin: 40; bottomMargin: 14 }
        spacing: 30
        height: 34

        component Hint: Row {
            property string glyph
            property string label
            spacing: 8
            Image {
                visible: !!parent.glyph
                width: 28; height: 28
                anchors.verticalCenter: parent.verticalCenter
                sourceSize: Qt.size(width, height)
                source: parent.glyph ? root.controllerButton(parent.glyph) : ""
            }
            Label {
                anchors.verticalCenter: parent.verticalCenter
                text: parent.label
                color: root.ui.text
                font.pixelSize: 18
            }
        }
        Label {
            anchors.verticalCenter: parent.verticalCenter
            visible: tiles.currentItem ? qm.adjustHint(qm.items[tiles.currentIndex].id) : false
            text: "▲ ▼  " + qsTr("Ajustar")
            color: root.ui.text
            font.pixelSize: 18
        }
        Hint { glyph: "cross"; label: qsTr("Elegir") }
        Hint { glyph: "moon"; label: qsTr("Cerrar") }
    }
}
