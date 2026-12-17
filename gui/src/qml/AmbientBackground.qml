// Fondo «Portal» de ATENEA: negro, dos líneas de luz que laten y unas pocas chispas.
// Con boot: true corre antes el arranque: una nube de chispas cálidas cae hacia las puntas de
// las líneas mientras estas suben desde abajo y se encienden, aparece el nombre y después queda
// el pulso. Inspirado en el reposo de la PS5, dibujado desde cero: las líneas son las texturas
// gui/res/portal-core.png y portal-glow.png (las genera scripts/portal_textures.py).
// Se congela cuando no está visible, para no gastar mientras se juega.
import QtQuick
import QtQuick.Particles

Item {
    id: amb
    property bool active: visible
    // Correr el arranque al aparecer (el inicio lo pide solo la primera vez).
    property bool boot: false
    property string bootTitle: ""
    property string bootSubtitle: ""
    readonly property bool booting: bootAnim.running
    property bool bootDone: true
    // Se emite cuando la interfaz ya puede aparecer (antes de que termine el arranque).
    signal bootFinished()

    // Encuadre del portal, en fracciones de la pantalla.
    property real portalX: 0.78
    property real portalTop: 0.16

    // Geometría de las texturas (la misma que usa scripts/portal_textures.py).
    readonly property real texW: 672
    readonly property real texH: 1240
    readonly property real texTip: 40
    readonly property real texLen: 1200
    readonly property real texGapTop: 388
    readonly property real texGapBottom: 190

    readonly property real cx: width * portalX
    readonly property real topY: height * portalTop
    readonly property real s: Math.max(0.01, (height - topY) / texLen)
    // Punta de las líneas mientras suben (reveal 0 = abajo, 1 = arriba).
    readonly property real tipY: height - (height - topY) * reveal

    // x de una línea (side -1 izquierda, 1 derecha) a la altura y.
    function lineX(side, y) {
        const t = Math.max(0, Math.min(1, (y - topY) / Math.max(1, height - topY)));
        return cx + side * (texGapTop + (texGapBottom - texGapTop) * t) * s / 2;
    }

    property real energy: 1      // brillo de las líneas (más de 1 = destello)
    property real reveal: 1      // cuánto han subido
    property real breath: 0      // 0..1, el pulso
    property real pull: 0        // velocidad con que la nube cae a las puntas (px/s)
    property real titleOpacity: 0
    clip: true

    function maybeStartBoot() {
        if (boot && !bootDone && active && width > 0 && height > 0 && !bootAnim.running)
            bootAnim.start();
    }
    function endBoot() {
        pull = 0;
        energy = 1;
        reveal = 1;
        titleOpacity = 0;
        swarmFade.enabled = true;
        bootDone = true;
    }
    function skipBoot() {
        if (!bootAnim.running)
            return;
        bootAnim.stop();
        endBoot();
        bootFinished();
    }

    Component.onCompleted: {
        if (boot) {
            bootDone = false;
            energy = 0;
            reveal = 0;
            Qt.callLater(maybeStartBoot);
        }
    }
    onActiveChanged: {
        if (active)
            maybeStartBoot();
        else if (bootAnim.running)
            skipBoot();
    }
    onWidthChanged: maybeStartBoot()
    onHeightChanged: maybeStartBoot()
    // Seguro: si el arranque no pudo empezar (sin tamaño o sin mostrarse), no se espera más.
    Timer {
        interval: 2500
        running: amb.boot && !amb.bootDone && !bootAnim.running
        onTriggered: {
            amb.endBoot();
            amb.bootFinished();
        }
    }

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#03040a" }
            GradientStop { position: 1.0; color: "#000000" }
        }
    }

    // ---------- Las dos líneas ----------
    Item {
        id: portal
        width: amb.texW * amb.s
        height: amb.texH * amb.s
        x: amb.cx - width / 2
        y: amb.topY - amb.texTip * amb.s

        Item { // recorte: las líneas suben desde abajo durante el arranque
            id: revealClip
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: amb.reveal >= 1 ? parent.height : (amb.height - amb.tipY) + amb.texTip * amb.s * amb.reveal
            clip: amb.reveal < 1

            Image { // resplandor: es lo que más respira
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: portal.height
                source: "qrc:/icons/portal-glow.png"
                smooth: true
                opacity: Math.min(1, amb.energy) * (0.45 + 0.55 * amb.breath)
            }
            Image { // núcleo
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: portal.height
                source: "qrc:/icons/portal-core.png"
                smooth: true
                opacity: Math.min(1, amb.energy) * (0.72 + 0.28 * amb.breath)
            }
            Image { // destello del arranque (energy > 1)
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: portal.height
                source: "qrc:/icons/portal-glow.png"
                smooth: true
                visible: opacity > 0
                opacity: Math.max(0, Math.min(1, (amb.energy - 1) * 2.2))
            }
        }
    }

    // Puntas brillantes mientras las líneas suben
    Repeater {
        model: [-1, 1]
        delegate: Image {
            required property int modelData
            source: "qrc:/icons/particle-glow.png"
            width: Math.max(24, 70 * amb.s); height: width
            x: amb.lineX(modelData, amb.tipY) - width / 2
            y: amb.tipY - height / 2
            visible: opacity > 0
            opacity: amb.booting && amb.reveal > 0.02 && amb.reveal < 0.995 ? 0.95 : 0
            Behavior on opacity { NumberAnimation { duration: 280 } }
        }
    }

    // ---------- Chispas ----------
    ParticleSystem { id: sys; paused: !amb.active }

    ImageParticle { // la nube del arranque: cálida
        system: sys
        groups: ["swarm"]
        source: "qrc:/icons/particle-glow.png"
        color: "#ffdcae"
        colorVariation: 0.10
        alpha: 0.9
        alphaVariation: 0.35
        entryEffect: ImageParticle.Fade
    }
    ImageParticle { // las que flotan junto a las líneas
        system: sys
        groups: ["specks"]
        source: "qrc:/icons/particle-glow.png"
        color: "#fff2e2"
        colorVariation: 0.05
        alpha: 0.5
        alphaVariation: 0.3
        entryEffect: ImageParticle.Fade
    }

    Emitter {
        id: swarm
        system: sys
        group: "swarm"
        enabled: false
        // Elipse que se sale por la derecha y por arriba: la nube no tiene bordes rectos.
        x: amb.width * 0.40
        y: -amb.height * 0.12
        width: amb.width * 0.72
        height: amb.height * 0.86
        shape: EllipseShape { fill: true }
        lifeSpan: 4800
        lifeSpanVariation: 700
        size: Math.max(5, 11 * amb.s)
        sizeVariation: Math.max(4, 9 * amb.s)
        endSize: Math.max(3, 6 * amb.s)
        velocity: AngleDirection { angle: 90; angleVariation: 180; magnitude: 12; magnitudeVariation: 10 }
    }

    // La nube cae hacia la punta de cada línea: la mitad izquierda a la izquierda y viceversa.
    Attractor {
        system: sys
        groups: ["swarm"]
        x: 0; y: 0
        width: amb.cx; height: amb.height
        pointX: amb.lineX(-1, amb.tipY)
        pointY: amb.tipY
        strength: amb.pull
        affectedParameter: Attractor.Position
        proportionalToDistance: Attractor.Constant
    }
    Attractor {
        system: sys
        groups: ["swarm"]
        x: amb.cx; y: 0
        width: amb.width - amb.cx; height: amb.height
        pointX: amb.lineX(1, amb.tipY) - amb.cx
        pointY: amb.tipY
        strength: amb.pull
        affectedParameter: Attractor.Position
        proportionalToDistance: Attractor.Constant
    }
    // Al llegar a la punta, la chispa se apaga (la absorbe la línea).
    Repeater {
        model: [-1, 1]
        delegate: Age {
            required property int modelData
            system: sys
            groups: ["swarm"]
            width: Math.max(30, 60 * amb.s); height: width
            x: amb.lineX(modelData, amb.tipY) - width / 2
            y: amb.tipY - height / 2
            lifeLeft: 160
            once: true
            enabled: amb.booting
        }
    }
    Age { // al terminar, las que quedan se desvanecen
        id: swarmFade
        system: sys
        groups: ["swarm"]
        anchors.fill: parent
        lifeLeft: 600
        once: true
        enabled: false
    }

    // Pulso: unas pocas chispas suben despacio desde las líneas.
    Repeater {
        model: [-1, 1]
        delegate: Emitter {
            id: speckEmitter
            required property int modelData
            readonly property real y0: amb.topY + (amb.height - amb.topY) * 0.15
            readonly property real xa: amb.lineX(modelData, y0)
            readonly property real xb: amb.lineX(modelData, amb.height)
            system: sys
            group: "specks"
            x: Math.min(xa, xb)
            y: y0
            width: Math.max(1, Math.abs(xa - xb))
            height: amb.height - y0
            shape: LineShape { mirrored: speckEmitter.modelData > 0 }
            enabled: amb.bootDone && amb.active
            emitRate: 1.4
            lifeSpan: 4500
            lifeSpanVariation: 1500
            size: Math.max(3, 6 * amb.s)
            sizeVariation: 2
            endSize: 2
            velocity: AngleDirection { angle: 270; angleVariation: 25; magnitude: 14; magnitudeVariation: 8 }
        }
    }
    Wander { system: sys; groups: ["specks"]; xVariance: 20; pace: 20; affectedParameter: Wander.Velocity }

    // ---------- Nombre durante el arranque ----------
    Column {
        x: amb.width * 0.36 - width / 2
        y: amb.height * 0.5 - height / 2
        spacing: Math.round(amb.height * 0.012)
        opacity: amb.titleOpacity
        visible: opacity > 0
        scale: 0.96 + 0.04 * amb.titleOpacity
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: amb.bootTitle
            color: "#f7f4ef"
            font.pixelSize: Math.round(amb.height * 0.085)
            font.weight: Font.Bold
            font.letterSpacing: Math.round(amb.height * 0.012)
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            text: amb.bootSubtitle
            color: "#9aa0ad"
            font.pixelSize: Math.round(amb.height * 0.032)
            font.weight: Font.Light
            font.letterSpacing: Math.round(amb.height * 0.014)
        }
    }

    // ---------- Animaciones ----------
    SequentialAnimation on breath {
        running: amb.active && amb.bootDone
        loops: Animation.Infinite
        NumberAnimation { from: 0; to: 1; duration: 2600; easing.type: Easing.InOutSine }
        NumberAnimation { from: 1; to: 0; duration: 2600; easing.type: Easing.InOutSine }
    }

    SequentialAnimation {
        id: bootAnim
        ScriptAction {
            script: {
                amb.energy = 0;
                amb.reveal = 0;
                amb.pull = 0;
                amb.titleOpacity = 0;
                swarm.burst(Math.round(700 + amb.width * amb.height / 6000));
            }
        }
        ParallelAnimation {
            SequentialAnimation { // las líneas suben y se encienden, con un destello al final
                PauseAnimation { duration: 700 }
                ParallelAnimation {
                    NumberAnimation { target: amb; property: "reveal"; from: 0; to: 1; duration: 2600; easing.type: Easing.InOutSine }
                    NumberAnimation { target: amb; property: "energy"; from: 0.4; to: 1.0; duration: 2600; easing.type: Easing.OutQuad }
                }
                NumberAnimation { target: amb; property: "energy"; to: 1.45; duration: 260; easing.type: Easing.OutQuad }
                NumberAnimation { target: amb; property: "energy"; to: 1.0; duration: 900; easing.type: Easing.InOutSine }
            }
            SequentialAnimation { // la nube cae cada vez más rápido
                PauseAnimation { duration: 500 }
                NumberAnimation { target: amb; property: "pull"; from: 0; to: 1400; duration: 2900; easing.type: Easing.InQuad }
            }
            SequentialAnimation { // el nombre, y luego la interfaz
                PauseAnimation { duration: 1900 }
                NumberAnimation { target: amb; property: "titleOpacity"; from: 0; to: 1; duration: 800; easing.type: Easing.OutCubic }
                PauseAnimation { duration: 1000 }
                ScriptAction { script: amb.bootFinished() }
                NumberAnimation { target: amb; property: "titleOpacity"; to: 0; duration: 600; easing.type: Easing.InCubic }
            }
        }
        ScriptAction { script: amb.endBoot() }
    }
}
