# EL PAQUETE — Roadmap de desarrollo

> *"El mundo se acaba. Tu turno, no."*

Juego 3D cooperativo (1-4 jugadores) en **Godot 4**, roguelite de aventura con físicas caóticas.
Los jugadores son repartidores de **Envíos Rayo S.L.** que deben llevar un paquete enorme y frágil
a través de un mundo que se está destruyendo, hasta el **Sr. Gómez, Último Refugio, Fin del Mapa**.
Si morís todos o el paquete explota, se vuelve a empezar desde el almacén.

---

## Instrucciones para Claude Code

- Trabaja **una versión cada vez**, en orden. No empieces la siguiente hasta que se cumplan
  todos los puntos de "Hecho cuando" de la actual.
- Al terminar una versión, marca sus casillas `[x]` en este archivo y resume qué se ha hecho.
- No implementes cosas de versiones futuras aunque parezca fácil ("Fuera de alcance" es una regla).
- Usa **GDScript con tipado estático** (`var velocidad: float = 5.0`).
- Motor de físicas: **Jolt** (Project Settings → Physics → 3D → Physics Engine).
- Placeholders permitidos: cápsulas, cajas y colores planos. El arte llega al final.
- Todo valor ajustable (velocidad, fuerza, vida del paquete...) va en `@export` para tocarlo desde el editor.
- **Pensar en multijugador desde el principio:** la lógica de juego importante (paquete, daño,
  victoria, derrota) la decide el **servidor/host**, los clientes solo envían input.

### Estructura de carpetas
```
res://
├── scenes/
│   ├── player/        # Jugador
│   ├── package/       # Paquete y tipos de paquete
│   ├── levels/        # Niveles sueltos (tramos)
│   ├── zones/         # Agrupaciones de niveles por zona
│   ├── hazards/       # Peligros reutilizables
│   ├── ui/            # Menús y HUD
│   └── main/          # Escena principal, almacén, gasolinera
├── scripts/
│   ├── autoload/      # GameManager, NetworkManager, SaveManager, RunManager
│   └── ...
├── assets/            # Modelos, sonidos, texturas
└── ROADMAP.md
```

---

## v1 — Proyecto base y repartidor

**Objetivo:** un personaje que se mueve bien en 3D.

- [x] Proyecto Godot 4 con Jolt activado y la estructura de carpetas creada
- [x] Escena `Player` (`CharacterBody3D`) con cápsula placeholder y "gorra" para ver hacia dónde mira
- [x] Andar, correr (con stamina), saltar, con algo de inercia (no movimiento robótico)
- [x] Cámara en tercera persona con ratón/mando (`SpringArm3D` para que no atraviese paredes)
- [x] Input Map: `move_*`, `jump`, `sprint`, `grab`, `interact` (teclado + mando)
- [x] Escena de pruebas `TestLevel` con suelo, rampas, escalones y cajas físicas

**Hecho cuando:** se puede pasear por el nivel de pruebas y el movimiento se siente bien.
**Fuera de alcance:** paquete, multijugador, UI.

> ✅ **v1 completada (2026-11-30).** Resumen:
> - Proyecto Godot 4.7 con **Jolt**, interpolación de físicas y capas de colisión con nombre
>   (`world`, `player`, `props`, `package`).
> - `scenes/player/player.tscn` + `scripts/player/player.gd`: aceleración/frenada con inercia,
>   giro ágil al cambiar de sentido, sprint con stamina (se agota y hay que recuperar 35 para volver
>   a correr), salto con altura y tiempos configurables, *coyote time*, *jump buffer*, salto variable,
>   subida automática de escalones (hasta 42 cm), empuje de objetos físicos según su masa.
>   Feedback: squash & stretch, inclinación al correr, barra de stamina flotante, pasos/salto/aterrizaje con sonido.
>   La entrada está aislada en `_gather_input()` y `is_local` para preparar la v4.
> - `scripts/player/camera_rig.gd`: tercera persona con `SpringArm3D`, ratón y stick derecho,
>   suavizado distinto en horizontal y vertical, FOV que se abre al esprintar.
> - Input Map completo (teclado + ratón + mando): `move_*`, `look_*`, `jump`, `sprint`, `grab`, `interact`.
> - `scenes/levels/test_level.tscn`: rampas 15°/30°/44°/55°, escaleras de 20/35/50 cm, parkour de saltos,
>   túnel y columnas para la cámara, cajas de 4/15/60 kg, pirámide, barriles y pelotas.
> - Test automático `tools/tests/test_movement.gd` (18 comprobaciones, todas OK).

---

## v2 — El paquete (cargar en solitario)

**Objetivo:** coger, llevar y soltar el paquete con física.

- [x] Escena `Package` (`RigidBody3D`, caja grande ~1.2 m) con masa configurable
- [x] Puntos de agarre (`Marker3D`) en los lados del paquete
- [x] Al pulsar `grab` cerca de un punto de agarre, el jugador lo sujeta
- [x] Sujeción **basada en fuerzas** (muelle hacia la posición de las manos), NO reparentando el nodo.
      Así el paquete se balancea, choca y se puede caer de forma natural
- [x] El jugador va más lento cargando; si el paquete se engancha muy lejos, se suelta solo
- [x] Soltar con `grab` otra vez; lanzar suave con `interact`

**Hecho cuando:** un jugador puede llevar el paquete por el nivel de pruebas, y al soltarlo o
chocar se comporta de forma física y divertida.
**Fuera de alcance:** daño al paquete, varios jugadores.

> ✅ **v2 completada (2026-12-01).** Resumen:
> - `scenes/package/package.tscn` + `scripts/package/package.gd`: caja de cartón de 1,2 × 1 × 1 m,
>   25 kg (la masa del `RigidBody3D`), cinta, "FRÁGIL", etiqueta para el Sr. Gómez y 4 puntos de agarre
>   (`Marker3D`) con anillo de aviso y texto "Agarrar [E / RB]" cuando tienes uno a mano.
> - Sujeción **por fuerzas** sin reparentar: muelle amortiguado del agarre a las manos, compensación
>   del peso (limitada por `lift_strength` del jugador) y muelle suave de orientación. Se balancea,
>   choca y tira del jugador (acción-reacción). Si el agarre se separa más de 0,9 m durante 0,45 s,
>   se suelta solo.
> - Jugador: `grab` coge/suelta, `interact` lanza suave. Cargando va al 70 % de velocidad, salta
>   menos y gira más despacio. Manos placeholder que se agarran a la caja.
> - Agarrar/soltar pasa por `Package.request_grab/request_release` (en la v4 serán RPC al host).
> - Sonidos nuevos: agarrar, lanzar y golpes del cartón según la fuerza del impacto.
> - Nivel: paquete junto al inicio, puerta estrecha (1,6 m) y hueco de 0,9 m donde el paquete se engancha.
> - Tests: `tools/tests/test_package.gd` (16 comprobaciones) + los 18 de movimiento, todo OK.

---

## v3 — Integridad, derrota y reinicio

**Objetivo:** el paquete se puede romper y la partida se puede perder.

- [x] `Package` tiene `integrity` (0-100) y señal `integrity_changed`
- [x] Daño por impactos según la velocidad del choque (umbral mínimo para que roces leves no cuenten)
- [x] Daño por caídas al vacío (zona de muerte) = explosión directa
- [x] Al llegar a 0: explosión (partículas placeholder + sonido) y señal `package_destroyed`
- [x] Jugador con muerte por caída al vacío
- [x] `GameManager` (autoload): escucha derrota → pantalla "¡DESPEDIDOS!" → reiniciar
- [x] HUD mínimo: barra de integridad del paquete

**Hecho cuando:** se puede romper el paquete a golpes o tirarlo al vacío y la partida se reinicia.
**Fuera de alcance:** multijugador, meta-progresión.

> ✅ **v3 completada (2026-12-01).** Resumen:
> - `Package`: `integrity` (0-100) con señales `integrity_changed`, `damaged` y `package_destroyed`.
>   El daño sale del cambio brusco de velocidad en un choque (descontando gravedad y nuestras propias
>   fuerzas): por debajo de 3,5 m/s no hace nada (soltarlo o rozar no cuenta), por encima resta
>   7 puntos por m/s. Una caída de 3,5 m quita ~33; dos caídas de 6 m lo revientan. La caja se
>   abolla según el daño, rebota con cada golpe y cruje.
> - Explosión (`scenes/package/package_explosion.tscn`): trozos de cartón, fuego, humo, fogonazo,
>   sonido y onda expansiva que lanza cajas y empuja a los jugadores cercanos.
> - `DeathZone` (`scenes/hazards/`): bajo el agujero nuevo del nivel. Jugador que cae, muere (con
>   grito incluido); paquete que cae, explota; cajas sueltas que caen, se borran.
> - `GameManager` (autoload): registra jugadores y paquete; derrota si explota el paquete o si mueren
>   todos los jugadores → pantalla "¡DESPEDIDOS!" (carta de RR. HH. + trombón triste) → reinicia.
>   Daño, muerte y derrota solo los decide el servidor (`multiplayer.is_server()`), listo para la v4.
> - HUD: barra de integridad arriba (verde → amarillo → rojo parpadeando) que tiembla con cada golpe.
> - Nivel: agujero de 8 × 8 m al vacío con un puente estrecho.
> - Los tests ahora son escenas (`godot --headless res://tools/tests/<test>.tscn`) para que carguen
>   los autoloads: 18 de movimiento + 16 del paquete + 20 de integridad, todo OK.
>
> 🎨 **Modelos 3D (adelantados a petición, 2026-12-01).** Hechos en Blender con un script
> (`tools/blender/build_models.py`) a partir de `referencias/modelos/`: repartidor, paquete,
> carretilla, El Jefe y Sr. Gómez (`assets/models/*.glb`, `.blend` en `arte/blender/`).
> Ya en el juego: el repartidor (brazos y piernas como piezas aparte, animados por código:
> balanceo al andar y brazos hacia las asas al cargar) y el paquete (las asas de los lados son
> los puntos de agarre). La carretilla, El Jefe y Sr. Gómez esperan a su versión (v5, v7, v10).
> Pendiente: mejorar las proporciones de El Jefe.

---

## v4 — Multijugador online (2-4 jugadores)

**Objetivo:** jugar con amigos. Se hace pronto porque añadirlo tarde obliga a rehacer medio juego.

- [x] `NetworkManager` (autoload) con `ENetMultiplayerPeer`: crear partida (host) y unirse por IP
- [x] Menú principal simple: Jugar solo / Crear partida / Unirse
- [x] Spawn de un `Player` por cada conectado (`MultiplayerSpawner`)
- [x] Sincronizar jugadores (`MultiplayerSynchronizer`); cada uno controla solo el suyo
- [x] El **paquete lo simula el host**; los clientes lo ven interpolado
- [x] Agarrar/soltar se pide al host por RPC; el host valida
- [x] Daño, derrota y reinicio decididos por el host y comunicados a todos
- [x] Color distinto por jugador
- [x] Para probar: lanzar varias instancias desde el editor (Debug → Run Multiple Instances)

**Hecho cuando:** 2 jugadores en red local pueden moverse, uno puede llevar el paquete,
romperlo, y ambos ven lo mismo y reinician juntos.
**Fuera de alcance:** Steam, cargar entre varios.

> ✅ **v4 completada (2026-12-01).** Resumen:
> - `NetworkManager` (autoload): ENet, puerto 7777, hasta 4 jugadores. Cada cliente manda su nombre
>   al conectarse y el host le da color (azul, verde, rojo, morado: material `Uniforme` del modelo).
> - Menú principal (`scenes/ui/main_menu.tscn`, escena inicial): nombre, Jugar solo, Crear partida,
>   Unirse por IP, Salir. Argumentos para probar rápido: `-- --host`, `-- --join=127.0.0.1`, `--name=X`.
> - `Level` (`scripts/levels/level.gd`): el host crea un repartidor por jugador con `MultiplayerSpawner`
>   (4 puntos de salida) y lo quita si se desconecta. Reinicio sin recargar la escena (más seguro en red).
> - Jugador: es autoridad de su propio repartidor (nombre del nodo = id del peer); replica posición, giro,
>   velocidad, stamina, si carga y si ha muerto con `MultiplayerSynchronizer`; los demás lo ven
>   interpolado, con animación, sonidos (RPC) y su nombre encima.
> - Paquete y objetos (`NetRigidBody`): los simula solo el host; en los clientes van congelados e
>   interpolados. Empujar desde un cliente = petición al host. Agarrar/soltar/lanzar = RPC al host, que valida.
> - Daño, explosión, derrota y reinicio: los decide el host y los comunica a todos (la integridad se replica).
> - HUD: jugadores conectados con su color (📦 si carga, 💀 si ha caído) y la IP del host.
> - Test de red real (`tools/tests/test_network.tscn`): dos procesos de Godot (host + cliente) por ENet,
>   20 comprobaciones; con `--expect=4` y dos procesos `--role=extra`, partida llena y desconexiones. Todo OK.
>   Los tests de un jugador (18 + 16 + 20) siguen pasando.

---

## v5 — Cargar entre varios (el corazón del juego)

**Objetivo:** el paquete necesita trabajo en equipo.

- [x] Varios jugadores pueden agarrar el paquete a la vez (cada uno su punto de agarre)
- [x] `@export var required_carriers: int` — con menos portadores, el paquete arrastra por el suelo
      y se mueve muy lento (y se daña poco a poco)
- [x] Las fuerzas de cada portador se suman: si tiran en direcciones opuestas, el paquete gira/se tambalea
- [x] Si un portador salta o se cae, el paquete se desequilibra
- [x] **Modo solitario:** carretilla (`VehicleBody3D` simple o `RigidBody3D` con ruedas) en la que
      se coloca el paquete; un jugador la empuja
- [x] Emote/graznido de voz: botón `shout` que muestra un bocadillo "¡IZQUIERDA!" / "¡ESPERA!" / "¡SALTA!"

**Hecho cuando:** llevar el paquete entre 2 es divertido y caótico, y 1 jugador puede completar
el nivel de pruebas con la carretilla.

> ✅ **v5 completada (2026-12-01).** Resumen:
> - `Carryable` (`scripts/package/carryable.gd`): base de todo lo que se agarra (paquete, carretilla).
>   Cada portador sujeta su punto de agarre con su muelle; las fuerzas se SUMAN, así que tirar hacia
>   lados opuestos hace girar y tambalearse la caja. La orientación mira hacia dónde está cada portador
>   (no hacia dónde mira), para que varios alrededor no se peleen.
> - `Package.required_carriers` (2 por defecto, 40 kg): con menos portadores solo se levanta en
>   proporción y los brazos no pueden suplir el resto → arrastra por el suelo, quien lo lleva va al 40 %
>   y se estropea 2,5 puntos/s mientras se arrastra (aviso en el HUD). Entre varios no se puede lanzar.
> - Desequilibrio: un portador en el aire apenas levanta y tira de su lado hacia arriba; si muere o se
>   cae, suelta y el resto se queda corto.
> - Carretilla (`scripts/package/cart.gd`, modelo de Blender): RigidBody sin rozamiento con ruedas
>   simuladas (agarre lateral a ras de suelo, poca resistencia a rodar), la carga va encima con un agarre
>   limitado (un volantazo la tira; pararse normal no). Se empuja por el asa. En solitario el paquete
>   empieza (y reaparece) encima de la carretilla.
> - Cargar cualquier cosa frena más suave (inercia) y la velocidad depende de lo que lleves.
> - Gritos: mantén `Q` / `Y`, elige con la dirección (¡SALTA! ↑, ¡IZQUIERDA! ←, ¡DERECHA! →,
>   ¡ESPERA! ↓, ¡AQUÍ! sin dirección) y suelta: bocadillo y voz para todos (por red).
> - Red: el número de portadores y lo que lleva cada uno se replican; probado con dos procesos (host y
>   cliente cargando a la vez).
> - Tests: `tools/tests/test_carry.tscn` (25 comprobaciones) + los anteriores (18 + 16 + 20 + red), todo OK
>   y sin avisos de GDScript.

---

## v6 — Primer nivel real

**Objetivo:** un tramo jugable de principio a fin.

- [x] Escena `Level` base: punto de inicio, punto de entrega (`Area3D`) y zona de muerte
- [x] Primer nivel de **La Ciudad**: calle con coches abandonados, un puente roto, edificio que cae
- [x] Peligros reutilizables en `scenes/hazards/`:
  - [x] Suelo que se hunde tras pisarlo
  - [x] Escombros que caen del cielo (con sombra de aviso)
  - [x] Grieta que se abre
  - [x] Plataforma que se balancea
- [x] Temblores de cámara periódicos (el mundo colapsa)
- [x] Al meter el paquete en la zona de entrega: "¡Tramo completado!"
- [x] Temporizador del nivel (se usa para propinas en v8)

**Hecho cuando:** 1-4 jugadores pueden completar el nivel o perder, y da gusto jugarlo.

> ✅ **v6 completada (2026-12-01).** Resumen:
> - **La Ciudad · Tramo 1** (`scenes/levels/city_01.tscn`, generado por `tools/build_city.gd`), ~180 m
>   con giros y subidas (todo rampas: se puede hacer con la carretilla):
>   1. *Calle de la Estación*: coches abandonados en zigzag, cascotes que caen de las fachadas y un
>      autobús volcado que corta la calle → solo queda la acera, que se hunde si te paras.
>   2. Giro a la derecha: *Cuesta del Mercado* (sube 8 m), con coches sin frenos que bajan por un
>      carril y dos grietas que se abren de lado a lado.
>   3. *Plaza Alta* con fuente y un barranco: al cruzarla, un edificio cruje, se marca en el suelo dónde
>      cae y se desploma; tumbado hace de puente (aplasta a quien esté debajo).
>   4. *Puente de Hierro* roto: se cruza en una plataforma que cuelga de una grúa y se balancea.
>   5. *Callejones* que bajan en zigzag (más cascotes y una rejilla que se hunde).
>   6. *Punto de Relevo*: el muelle de Envíos Rayo y la zona de entrega.
> - Modelos nuevos en Blender (`tools/blender/build_city.py` → `assets/models/city/`): 8 edificios con
>   tiendas y rótulos, edificio que cae, coches (y versiones destrozadas), furgoneta, autobús, camión,
>   farolas, semáforos, bancos, quiosco, fuente, árboles, vallas, escombros, grúa, viga de puente, muelle…
> - Peligros reutilizables en `scenes/hazards/` (base `Hazard`: reloj compartido por red + reinicio):
>   suelo que se hunde, escombros con sombra de aviso, grieta, plataforma que se balancea, coche sin
>   frenos y edificio que se derrumba. Lo decide el host; los clientes van sincronizados.
> - Temblores periódicos (cámara + retumbo), reloj del tramo en el HUD, cartel con el nombre al empezar
>   y pantalla de "¡Tramo completado!" (albarán con tiempo y estado del paquete).
> - La carretilla recoloca la carga en el centro (en un tramo largo el paquete acababa resbalando).
> - Tests: `tools/tests/test_city.tscn` (47 comprobaciones, con un bot que recorre el nivel entero de la
>   salida a la entrega) + los anteriores + red (también en La Ciudad con `--city`), todo OK y sin avisos.

---

## v7 — Run completa de una zona (estructura roguelite)

**Objetivo:** encadenar niveles en una partida.

- [ ] `RunManager` (autoload): guarda el estado de la partida actual (nivel actual, integridad, propinas)
- [ ] **El almacén:** escena inicial donde el jefe da el paquete (cartel de texto) y se empieza
- [ ] Zona **La Ciudad** con 4-5 niveles; en cada run salen 3 en orden aleatorio
- [ ] La integridad del paquete se mantiene entre niveles (no se cura sola)
- [ ] Si morís todos o explota el paquete → vuelta al almacén, run perdida
- [ ] Al acabar la zona: pantalla de "Zona completada"
- [ ] Jugadores muertos reaparecen al empezar el siguiente nivel

**Hecho cuando:** se puede jugar una run de la zona Ciudad de principio a fin, y cada run es distinta.

---

## v8 — La gasolinera (tienda y descanso)

**Objetivo:** decisiones entre niveles.

- [ ] **Propinas:** se ganan al completar niveles (bonus por rapidez y por no dañar el paquete)
- [ ] Escena `GasStation` entre zonas (y opcionalmente entre algunos niveles)
- [ ] Tienda con objetos físicos que se compran y se usan:
  - [ ] Cinta americana: repara +20 de integridad
  - [ ] Plástico de burbujas: reduce el daño del siguiente nivel
  - [ ] Guantes de agarre: el paquete se suelta menos
  - [ ] Botas: más stamina
  - [ ] Cuerda: atar el paquete a un jugador (se suelta menos, pero si el jugador cae, arrastra el paquete)
- [ ] Las propinas son compartidas por el equipo (que discutan en qué gastarlas)
- [ ] Elegir camino al salir: **rápido** (niveles más difíciles, más propinas) o **seguro**

**Hecho cuando:** la gasolinera aparece entre zonas y comprar cosas cambia cómo se juega.

---

## v9 — Meta-progresión y guardado

**Objetivo:** que morir no sea perder el tiempo.

- [ ] `SaveManager` (autoload) guarda en `user://save.json`
- [ ] Experiencia de empresa al terminar cada run (más si se llega lejos)
- [ ] Rangos: Becario → Repartidor → Veterano → Leyenda
- [ ] Desbloqueos por rango:
  - [ ] Uniformes/gorros cosméticos
  - [ ] Vehículos para el modo solo: carrito de supermercado, sofá con ruedas
  - [ ] Nuevos objetos en la tienda
- [ ] Taquilla en el almacén para elegir cosméticos
- [ ] En multijugador, cada jugador guarda su propio progreso

**Hecho cuando:** tras varias runs se nota que desbloqueas cosas y apetece echar otra.

---

## v10 — El juego completo (versión 1.0)

**Objetivo:** el viaje entero hasta el Sr. Gómez.

- [ ] Las 5 zonas, cada una con 4-6 niveles y peligros propios:
  - [ ] **La Ciudad:** edificios cayendo, coches, puentes rotos
  - [ ] **La Autopista Partida:** grietas, tráfico loco, camión ardiendo
  - [ ] **El Bosque Inundado:** agua y corrientes; el paquete no se puede mojar (balsas, troncos)
  - [ ] **La Zona Volcánica:** lava, rocas que caen, calor
  - [ ] **El Fin del Mapa:** islas flotantes que se deshacen, gravedad rara
- [ ] La dificultad sube por zona (más peligros, menos tiempo, más temblores)
- [ ] El apocalipsis empeora cuanto más cerca estáis (cielo, sonido, eventos)
- [ ] El paquete hace ruidos y se mueve solo a veces (misterio)
- [ ] **Final:** llegar al Último Refugio, el Sr. Gómez firma el albarán y se revela el contenido del paquete
- [ ] Tipos de paquete desbloqueables que se eligen en el almacén:
  - [ ] **Normal:** grande y frágil
  - [ ] **Pesado:** `required_carriers = 3`
  - [ ] **Congelado:** pierde integridad con el calor
  - [ ] **Vivo:** se mueve, intenta escaparse y a veces muerde
- [ ] Menús completos: opciones (volumen, sensibilidad, controles), pausa, créditos

**Hecho cuando:** se puede jugar del almacén al final, solo o con hasta 4 amigos.

---

## Después de la 1.0 (ideas, no hacer todavía)

- Arte final, animaciones de personajes (ragdoll al caer), música y efectos de sonido
- Integración con Steam (lobbies, invitar amigos) con GodotSteam
- Chat de voz por proximidad
- Modo diario: misma run para todo el mundo cada día
- Más zonas y más tipos de paquete
- Logros
