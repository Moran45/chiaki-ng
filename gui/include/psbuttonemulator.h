// Emulación del botón PS para controles que no lo tienen (ROG Ally y demás mandos tipo Xbox
// en modo XInput, donde el botón Guide no existe).
//
// Combinación: View + Menu (Create + Options en PlayStation) presionados juntos = botón PS.
//   - Toque corto  -> PS corto (centro de control).
//   - Mantener     -> PS mantenido (la consola decide, igual que con un DualSense).
//
// Para que al hacer la combinación no se "escape" un Create u Options suelto, cada uno se
// retiene unos milisegundos (HOLD_MS) antes de mandarse a la consola. Si llega el otro dentro
// de esa ventana, es la combinación. Si se suelta antes, se manda un toque corto sintético.
// Solo afecta a esos dos botones; el resto pasa sin ningún retraso.
#ifndef CHIAKI_PSBUTTONEMULATOR_H
#define CHIAKI_PSBUTTONEMULATOR_H

#include <chiaki/controller.h>

#include <cstdint>

class PsButtonEmulator
{
public:
	static constexpr uint32_t VIEW = CHIAKI_CONTROLLER_BUTTON_SHARE;
	static constexpr uint32_t MENU = CHIAKI_CONTROLLER_BUTTON_OPTIONS;
	static constexpr uint32_t COMBO = VIEW | MENU;
	static constexpr uint32_t PS = CHIAKI_CONTROLLER_BUTTON_PS;
	static constexpr int64_t HOLD_MS = 80;  // ventana para detectar la combinación
	static constexpr int64_t TAP_MS = 60;   // duración del toque sintético

	// Recibe los botones reales y devuelve los que hay que mandar a la consola.
	// now_ms debe ser un reloj monotónico.
	uint32_t Apply(uint32_t raw, int64_t now_ms)
	{
		if(!enabled)
		{
			Reset();
			return raw;
		}

		const uint32_t combo_raw = raw & COMBO;

		if(tap && now_ms >= tap_until)
			tap = 0;

		// Combinación activa: se mantiene hasta soltar los dos botones.
		if(combo_active)
		{
			if(!combo_raw)
				combo_active = false;
			else
				return (raw & ~COMBO) | PS;
		}

		// Botón retenido: ¿llegó el otro, se soltó, o ya pasó la ventana?
		if(pending)
		{
			const uint32_t other = COMBO & ~pending;
			if(raw & other)
			{
				pending = 0;
				combo_active = true;
				return (raw & ~COMBO) | PS;
			}
			if(!(raw & pending))
			{
				// Se soltó antes de la ventana: toque corto sintético.
				tap = pending;
				tap_until = now_ms + TAP_MS;
				pending = 0;
			}
			else if(now_ms - pending_since >= HOLD_MS)
			{
				passthrough |= pending;
				pending = 0;
			}
		}

		// Botones ya confirmados como sueltos (sin combinación) siguen pasando mientras estén presionados.
		passthrough &= combo_raw;

		// Pulsación nueva de View o Menu sin el otro: se retiene.
		const uint32_t fresh = combo_raw & ~passthrough & ~tap;
		if(!pending && fresh && fresh != COMBO)
		{
			pending = fresh;
			pending_since = now_ms;
		}
		else if(!pending && fresh == COMBO)
		{
			// Los dos en el mismo instante.
			combo_active = true;
			return (raw & ~COMBO) | PS;
		}

		return (raw & ~COMBO) | (combo_raw & passthrough) | tap;
	}

	// Milisegundos hasta que hace falta volver a llamar a Apply (aunque no cambie nada), o -1.
	int64_t NextDeadline(int64_t now_ms) const
	{
		int64_t d = -1;
		if(pending)
			d = pending_since + HOLD_MS - now_ms;
		if(tap)
		{
			const int64_t t = tap_until - now_ms;
			d = (d < 0 || t < d) ? t : d;
		}
		if(d < 0 && (pending || tap))
			d = 0;
		return d;
	}

	void Reset()
	{
		combo_active = false;
		pending = passthrough = tap = 0;
	}

	bool enabled = true;

private:
	bool combo_active = false;
	uint32_t pending = 0;
	int64_t pending_since = 0;
	uint32_t passthrough = 0;
	uint32_t tap = 0;
	int64_t tap_until = 0;
};

#endif // CHIAKI_PSBUTTONEMULATOR_H
