# EL PAQUETE

> *"El mundo se acaba. Tu turno, no."*

Juego 3D cooperativo (1-4 jugadores) en Godot 4.7 + Jolt. Ver [ROADMAP.md](ROADMAP.md).

**Estado:** v1 terminada (repartidor + zona de pruebas).

## Abrir
1. Godot 4.7 → *Importar* → elige `project.godot`.
2. **F5** para jugar (arranca en `scenes/levels/test_level.tscn`).

## Controles
| Acción | Teclado / ratón | Mando |
|---|---|---|
| Moverse | WASD / flechas | Stick izq. / cruceta |
| Cámara | Ratón | Stick der. |
| Saltar (mantén = más alto) | Espacio | A / Cruz |
| Correr | Shift | L3 o LB |
| Agarrar *(v2)* | E / clic izq. | RB |
| Interactuar *(v2)* | F / clic der. | X / Cuadrado |
| Soltar ratón | Esc (clic para recapturar) | — |

## Ajustar el movimiento
Selecciona `Player` en `scenes/player/player.tscn` (o la instancia del nivel). Todos los valores
están en el Inspector, agrupados: Movimiento, Salto, Stamina, Escalones, Empujar objetos,
Animación. La cámara se ajusta en el nodo `CameraRig`.

## Herramientas (`tools/`)
- `generate_audio.py`: regenera los efectos de sonido sintetizados (`python3 tools/generate_audio.py`).
- `build_v1.gd`: generó el Input Map, `player.tscn` y `test_level.tscn`. **No lo vuelvas a ejecutar**
  si has tocado esas escenas en el editor, porque las sobrescribe.
- `tests/test_movement.gd`: test automático del movimiento:
  `godot --headless -s tools/tests/test_movement.gd`
- `screenshots.gd`: saca capturas del nivel de pruebas.
