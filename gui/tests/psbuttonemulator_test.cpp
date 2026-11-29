// Prueba de PsButtonEmulator (sin dependencias de Qt). Compilar y correr desde la raíz del repo:
//   c++ -std=c++17 -Igui/include -Ilib/include -Ibuild/lib/include -o /tmp/test_ps gui/tests/psbuttonemulator_test.cpp && /tmp/test_ps
#include "psbuttonemulator.h"
#include <cstdio>
#include <cstdlib>
using E = PsButtonEmulator;
static int fails = 0;
#define CHECK(cond, msg) do { if(!(cond)) { std::printf("FALLA: %s (linea %d)\n", msg, __LINE__); fails++; } else std::printf("ok   %s\n", msg); } while(0)
const uint32_t A = CHIAKI_CONTROLLER_BUTTON_CROSS;
int main() {
  { E e; // combinación simultánea -> PS, sin fuga de View/Menu
    CHECK(e.Apply(E::VIEW, 0) == 0, "View sola se retiene");
    uint32_t o = e.Apply(E::COMBO, 20);
    CHECK(o == E::PS, "View+Menu dentro de la ventana = PS");
    CHECK(e.Apply(E::MENU, 300) == E::PS, "soltar View con Menu aun presionado sigue PS (sin fuga)");
    CHECK(e.Apply(0, 400) == 0, "soltar todo suelta PS");
    CHECK(e.NextDeadline(400) == -1, "sin temporizadores pendientes");
  }
  { E e; // View sola mantenida -> pasa tras la ventana
    CHECK(e.Apply(E::VIEW, 0) == 0, "View retenida al inicio");
    CHECK(e.NextDeadline(0) == E::HOLD_MS, "pide reevaluar al cerrar la ventana");
    CHECK(e.Apply(E::VIEW, E::HOLD_MS) == E::VIEW, "tras la ventana View pasa a la consola");
    CHECK(e.Apply(E::VIEW, 500) == E::VIEW, "sigue presionada");
    CHECK(e.Apply(0, 600) == 0, "se suelta");
  }
  { E e; // toque rápido de Menu -> toque sintético
    e.Apply(E::MENU, 0);
    uint32_t o = e.Apply(0, 30);
    CHECK(o == E::MENU, "toque corto: se manda Options sintético");
    CHECK(e.NextDeadline(30) == E::TAP_MS, "agenda soltar el toque");
    CHECK(e.Apply(0, 30 + E::TAP_MS) == 0, "el toque sintético se suelta");
  }
  { E e; // otros botones nunca se retrasan
    CHECK(e.Apply(A, 0) == A, "Cruz pasa sin retraso");
    CHECK(e.Apply(A | E::VIEW, 10) == A, "Cruz pasa aunque View esté retenida");
  }
  { E e; // segundo botón fuera de la ventana: no es combinación
    e.Apply(E::VIEW, 0); e.Apply(E::VIEW, E::HOLD_MS);
    uint32_t o = e.Apply(E::COMBO, 200);
    CHECK(!(o & E::PS), "Menu tardío no dispara PS");
    CHECK(o == E::VIEW, "Menu tardío se retiene su propia ventana");
  }
  { E e; e.enabled = false; // con DualSense conectado
    CHECK(e.Apply(E::COMBO, 0) == E::COMBO, "desactivado: pasa todo tal cual");
  }
  { E e; // pulsación exactamente simultánea
    CHECK(e.Apply(E::COMBO | A, 0) == (E::PS | A), "View+Menu en el mismo instante = PS (y Cruz pasa)");
  }
  { E e; // volver a presionar durante el toque sintético
    e.Apply(E::VIEW, 0); e.Apply(0, 10); // toque sintético hasta 70
    e.Apply(E::VIEW, 40);
    uint32_t o = e.Apply(E::VIEW, 70);
    CHECK(o == 0, "re-presión tras el toque queda retenida, no perdida");
    CHECK(e.NextDeadline(70) == E::HOLD_MS, "y se reevalúa");
    CHECK(e.Apply(E::VIEW, 70 + E::HOLD_MS) == E::VIEW, "luego pasa");
  }
  std::printf(fails ? "\n%d FALLAS\n" : "\nTODO OK\n", fails);
  return fails ? 1 : 0;
}
