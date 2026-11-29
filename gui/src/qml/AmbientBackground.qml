// Fondo ambiental del rediseño handheld: gradiente profundo, auras que respiran, partículas de
// luz que suben despacio y una línea de luz que late. Se usa en el inicio y mientras se conecta,
// y se apaga por completo (sin animaciones) cuando no está visible, para no gastar en el juego.
import QtQuick
import QtQuick.Particles
import QtQuick.Shapes

Item {
    id: amb
    property bool active: visible
    // Color de la segunda aura (por ejemplo, el del estado de la consola).
    property color secondaryColor: "#6a3cff"
    clip: true

    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: "#0b1430" }
            GradientStop { position: 0.6; color: root.ui.bg }
            GradientStop { position: 1.0; color: "#030409" }
        }
    }

    Repeater {
        model: [
            { c: root.ui.accent, x: 0.72, y: 0.32, r: 0.55, d: 9000, second: false },
            { c: "#6a3cff", x: 0.18, y: 0.78, r: 0.42, d: 12000, second: true }
        ]
        delegate: Shape {
            id: aura
            required property var modelData
            width: amb.width * modelData.r * 2
            height: width
            x: amb.width * modelData.x - width / 2
            y: amb.height * modelData.y - height / 2
            opacity: 0.20
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                fillGradient: RadialGradient {
                    centerX: aura.width / 2; centerY: aura.height / 2
                    focalX: centerX; focalY: centerY
                    centerRadius: aura.width / 2
                    GradientStop { position: 0.0; color: aura.modelData.second ? amb.secondaryColor : aura.modelData.c }
                    GradientStop { position: 1.0; color: "transparent" }
                }
                PathAngleArc {
                    centerX: aura.width / 2; centerY: aura.height / 2
                    radiusX: aura.width / 2; radiusY: aura.height / 2
                    startAngle: 0; sweepAngle: 360
                }
            }
            SequentialAnimation on scale {
                running: amb.active
                loops: Animation.Infinite
                NumberAnimation { from: 0.85; to: 1.1; duration: aura.modelData.d; easing.type: Easing.InOutSine }
                NumberAnimation { from: 1.1; to: 0.85; duration: aura.modelData.d; easing.type: Easing.InOutSine }
            }
        }
    }

    // Partículas: polvo de luz que sube despacio con un leve vaivén, y halos grandes y tenues.
    ParticleSystem { id: particles; running: amb.active }
    ImageParticle {
        system: particles
        groups: ["dust"]
        source: "qrc:/icons/particle-glow.png"
        color: "#9cc2ff"
        colorVariation: 0.15
        alpha: 0.55
        entryEffect: ImageParticle.Fade
    }
    ImageParticle {
        system: particles
        groups: ["orbs"]
        source: "qrc:/icons/particle-soft.png"
        color: "#2a4bd6"
        alpha: 0.35
        entryEffect: ImageParticle.Fade
    }
    Emitter {
        system: particles
        group: "dust"
        anchors.fill: parent
        emitRate: 14
        lifeSpan: 14000
        lifeSpanVariation: 5000
        size: 10
        sizeVariation: 8
        endSize: 4
        velocity: AngleDirection { angle: 270; angleVariation: 20; magnitude: 16; magnitudeVariation: 10 }
    }
    Emitter {
        system: particles
        group: "orbs"
        anchors.fill: parent
        emitRate: 0.5
        lifeSpan: 20000
        lifeSpanVariation: 6000
        size: 360
        sizeVariation: 140
        velocity: AngleDirection { angle: 270; angleVariation: 40; magnitude: 6; magnitudeVariation: 4 }
    }
    Wander { system: particles; groups: ["dust"]; xVariance: 30; pace: 25; affectedParameter: Wander.Velocity }

    // Línea de luz que late, con un destello que la recorre de vez en cuando.
    Item {
        id: lightLine
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; verticalCenterOffset: parent.height * 0.12 }
        height: 40
        opacity: 0.35
        SequentialAnimation on opacity {
            running: amb.active
            loops: Animation.Infinite
            NumberAnimation { from: 0.20; to: 0.55; duration: 3200; easing.type: Easing.InOutSine }
            NumberAnimation { from: 0.55; to: 0.20; duration: 3200; easing.type: Easing.InOutSine }
        }
        Rectangle { // halo
            anchors.centerIn: parent
            width: parent.width * 0.9; height: 26; radius: 13
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: Qt.rgba(0.25, 0.45, 1.0, 0.18) }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
        Rectangle { // núcleo
            anchors.centerIn: parent
            width: parent.width * 0.8; height: 2
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: "#8fb4ff" }
                GradientStop { position: 1.0; color: "transparent" }
            }
        }
        Rectangle { // destello
            id: sweep
            width: 220; height: 4; radius: 2
            anchors.verticalCenter: parent.verticalCenter
            x: -width
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: "transparent" }
                GradientStop { position: 0.5; color: "white" }
                GradientStop { position: 1.0; color: "transparent" }
            }
            SequentialAnimation on x {
                running: amb.active
                loops: Animation.Infinite
                NumberAnimation { from: -sweep.width; to: lightLine.width; duration: 2600; easing.type: Easing.InOutQuad }
                PauseAnimation { duration: 5400 }
            }
        }
    }

    Rectangle { // viñeta inferior
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        height: parent.height * 0.5
        gradient: Gradient {
            GradientStop { position: 0.0; color: "transparent" }
            GradientStop { position: 1.0; color: "#e6000000" }
        }
    }
}
