# EL PAQUETE

> *"El mundo se acaba. Tu turno, no."*

Juego 3D cooperativo (1-4 jugadores) en Godot 4.7 + Jolt. Ver [ROADMAP.md](ROADMAP.md).

**Estado:** v3 terminada (repartidor, llevar el paquete, integridad, explosión y "¡DESPEDIDOS!").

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

El paquete (`scenes/package/package.tscn`) tiene la masa en el propio `RigidBody3D`, la
sujeción (rigidez, balanceo, cuándo se suelta) en el grupo "Sujeción" y lo frágil que es en
"Integridad" (`damage_threshold`, `damage_per_speed`).

## Modelos 3D
`assets/models/*.glb` (lo que usa Godot) y `arte/blender/*.blend` (para editar en Blender).
Se generan con `tools/blender/build_models.py` siguiendo las hojas de `referencias/modelos/`:
```
python tools/blender/build_models.py assets/models arte/blender
```
(o `blender --background --python tools/blender/build_models.py -- assets/models arte/blender`).
`tools/render_models.tscn` + `tools/blender/contact_sheet.py` sacan las hojas de 4 vistas.

## Herramientas (`tools/`)
- `generate_audio.py`: regenera los efectos de sonido sintetizados (`python3 tools/generate_audio.py`).
- `generate_textures.py`: regenera la textura de cartón.
- `generate_audio.py` también genera la explosión, el grito y el trombón triste.
- `build_scenes.gd`: generó el Input Map, el autoload y todas las escenas (`godot --headless -s tools/build_scenes.gd`).
  **No lo vuelvas a ejecutar** si has tocado escenas en el editor, porque las sobrescribe.
- `tests/`: tests automáticos como escenas, p. ej. `godot --headless res://tools/tests/test_integrity.tscn`
  (también se pueden abrir en el editor y lanzar con F6).
- `screenshots.tscn`: saca capturas del nivel de pruebas.
