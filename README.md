# EL PAQUETE

> *"El mundo se acaba. Tu turno, no."*

Juego 3D cooperativo (1-4 jugadores) en Godot 4.7 + Jolt. Ver [ROADMAP.md](ROADMAP.md).

**Estado:** v2 terminada (repartidor + coger, llevar y lanzar el paquete).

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
| Agarrar / soltar el paquete | E / clic izq. | RB |
| Lanzar el paquete (suave) | F / clic der. | X / Cuadrado |
| Soltar ratón | Esc (clic para recapturar) | — |

## Ajustar el movimiento
Selecciona `Player` en `scenes/player/player.tscn` (o la instancia del nivel). Todos los valores
están en el Inspector, agrupados: Movimiento, Salto, Stamina, Escalones, Empujar objetos,
Cargar, Animación. La cámara se ajusta en el nodo `CameraRig`.

El paquete (`scenes/package/package.tscn`) tiene la masa en el propio `RigidBody3D` y la
sujeción (rigidez, balanceo, cuándo se suelta) en el grupo "Sujeción".

## Herramientas (`tools/`)
- `generate_audio.py`: regenera los efectos de sonido sintetizados (`python3 tools/generate_audio.py`).
- `generate_textures.py`: regenera la textura de cartón.
- `build_scenes.gd`: generó el Input Map, `player.tscn`, `package.tscn` y `test_level.tscn`.
  **No lo vuelvas a ejecutar** si has tocado esas escenas en el editor, porque las sobrescribe.
- `tests/test_movement.gd` y `tests/test_package.gd`: tests automáticos, p. ej.
  `godot --headless -s tools/tests/test_package.gd`
- `screenshots.gd`: saca capturas del nivel de pruebas.
