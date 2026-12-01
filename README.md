# EL PAQUETE

> *"El mundo se acaba. Tu turno, no."*

Juego 3D cooperativo (1-4 jugadores) en Godot 4.7 + Jolt. Ver [ROADMAP.md](ROADMAP.md).

**Estado:** v6 terminada: primer nivel real, **La Ciudad · Tramo 1** (llevar el paquete de la estación al Punto de Relevo).

## Abrir
1. Godot 4.7 → *Importar* → elige `project.godot`.
2. **F5** para jugar: arranca en el menú (Jugar solo / Crear partida / Unirse). Se juega en La
   Ciudad; el botón pequeño "Nivel de pruebas" abre el campo de pruebas de antes.

## Jugar con amigos
- Uno pulsa **Crear partida**; arriba a la izquierda verá su IP.
- Los demás escriben esa IP y pulsan **Unirse** (misma red, o una VPN tipo Tailscale/ZeroTier;
  por Internet sin VPN hay que abrir el puerto UDP 7777 en el router del host).
- **Probar en tu PC**: Godot → *Debug → Customize Run Instances…* → activa varias instancias y pon
  en *Launch Arguments* `-- --host` en la primera y `-- --join=127.0.0.1` en las otras.

## Controles
| Acción | Teclado / ratón | Mando |
|---|---|---|
| Moverse | WASD / flechas | Stick izq. / cruceta |
| Cámara | Ratón | Stick der. |
| Saltar (mantén = más alto) | Espacio | A / Cruz |
| Correr | Shift | L3 o LB |
| Agarrar / soltar el paquete | E / clic izq. | RB |
| Lanzar el paquete (suave, solo si lo llevas tú solo) | F / clic der. | X / Cuadrado |
| Gritar (mantén, elige dirección, suelta) | Q | Y / Triángulo |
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
  (también se pueden abrir en el editor y lanzar con F6). El de red necesita dos procesos:
  `-- --role=host` y `-- --role=client` (ver cabecera de `test_network.gd`).
- `screenshots.tscn`: saca capturas del nivel de pruebas.
- `build_city.gd`: genera La Ciudad (`scenes/levels/city_01.tscn`), los peligros de `scenes/hazards/`,
  la zona de entrega y la pantalla de tramo completado (`godot --headless -s tools/build_city.gd`).
  Igual que `build_scenes.gd`, sobrescribe esas escenas. Los modelos de la ciudad salen de
  `tools/blender/build_city.py` (`python tools/blender/build_city.py assets/models/city arte/blender/city`).
- `city_shots.tscn`: capturas de La Ciudad (vistas fijas y con la cámara del jugador).
