# 14 — Protocolo experimental GTA S8 / Performance Profiling

**Fecha:** 2026-12-28 (protocolo base 2026-12-27; actualizado con `OPT_1` y `OPT_2`)  
**Rama:** `feature/gta-s8-performance`  
**Commit base:** `adbd4ce100fde1f05935ba910f7e910b32f16a42` (`feature/v0.3.0-survival-inventory`)  
**Versión del proyecto:** `0.3.0-dev` (etiqueta HUD `v0.3.0-dev`)  
**Motor:** Godot `4.8.stable`, renderizador `Compatibility`, exportación Web Debug monohilo  
**Commit de build BASELINE publicado:** `fdf75b5cc5dc5748690b5a553ace219780d5624c`  
**Commit de origen OPT_1:** `ceb4ecf1e487c353e6a33386d16def7ff4f00ca4`  
**Commit de origen OPT_2:** `8075a2aaedd8329baca671b079016bea54bfadd9`

> **Alcance y trazabilidad de la versión.** Esta línea experimental deriva de la escena GPE S8
> (`e01 → lnk_01 → e02`) pero incorpora las mecánicas de inventario y supervivencia de la Fase 3
> (`v0.3.0-dev`). No es idéntica a la versión estable `v0.2.1` publicada en `docs/`. La versión
> `v0.2.1` se conserva sin modificar para mediciones adicionales; **no se deben mezclar
> mediciones de `v0.2.1` con mediciones de `v0.3.0-dev` ni presentar resultados de una como si
> fueran de la otra**.

---

## 1. Objetivo

Obtener una línea base reproducible de rendimiento del prototipo y compararla con dos
optimizaciones gráficas acumulativas ya implementadas en builds separados (`OPT_1` y `OPT_2`):

1. medir FPS efectivos, tiempo de fotograma real, `process_ms`, `physics_ms`, draw calls,
   primitivas, objetos renderizados y memoria en un escenario fijo (`e02`);
2. comparar las condiciones ejecutables —`BASELINE` (build sin optimizaciones), `OPT_1`
   (MultiMesh), `OPT_2` (MultiMesh + sombras selectivas), `PIXEL_TEST` y `OBJECT_TEST`— desde un
   estado inicial idéntico;
3. exportar CSV detallado por muestra y CSV de resumen por réplica, con metadatos suficientes para
   auditar cada ejecución;
4. analizar estadísticamente los CSV con una herramienta local (`tools/analyze_performance.py`)
   que use la réplica de 30 s como unidad experimental;
5. dejar documentado qué se midió, cómo se midió y qué limitaciones impiden afirmar resultados en
   plataformas no probadas (Android, WebXR/Meta Quest, navegador real).

**La ejecución de las mediciones académicas definitivas corresponde al estudiante.** Las pruebas
locales de esta fase (headless y sonda nativa corta) son verificación técnica de instrumentación,
no resultados académicos finales.

---

## 2. Restricciones respetadas

| Restricción | Cumplimiento en esta fase |
| :--- | :--- |
| Rama de trabajo | Solo `feature/gta-s8-performance`, creada desde `adbd4ce…`; nunca desde `main` |
| `main`, `origin/main`, `origin/master`, rama de supervivencia | Sin merge, rebase, reset destructivo, force push ni push |
| `docs/`, `build/web/`, `geodata/` | `geodata/` sin modificar; la raíz `docs/index.*` de la línea base se conserva intacta y se añaden copias publicadas en `docs/baseline/`, `docs/opt1/` y `docs/opt2/` |
| Renderizador / motor | Godot `4.8.stable`, `Compatibility`, Web Debug monohilo; sin cambios de motor |
| Mecánicas de juego normal | Inventario, supervivencia, física, resolución y controles intactos; el benchmark solo bloquea entrada mientras está activo y restaura todo al salir |
| `OPT_1` / `OPT_2` | Implementadas de forma acumulativa e independiente; cada build ejecuta solo su propio perfil y registra `build_profile` y `optimization_config` en el CSV |
| Mediciones | No se inventan datos; los CSV reales provienen del benchmark o de corridas locales etiquetadas como diagnóstico |
| Pruebas móviles/XR | No se presentan como Meta Quest ni como dispositivo físico |

---

## 3. Escenario fijo y estado reproducible

| Elemento | Definición |
| :--- | :--- |
| Escenario | `e02` (`Punto 2 - Hidratacion`, ruta GPE S8; `route_dist_m` de referencia `4486.411 m`) |
| Carga | El benchmark carga `e02` con `MainController._load_scenario("e02")` y exige `last_spawn_resolution.ok == true` |
| Posición del jugador | `ScenarioGenerator.spawn_local_pos` de `e02`, con locomoción desactivada, velocidad cero y entrada bloqueada |
| Cámara | `HybridPlayer.window_camera` (`Camera3D`), FOV `75°`, altura de cámara `1.6 m`, orientada hacia `Estacion_e02` con yaw/pitch deterministas |
| Estado físico inicial | Resistencia `100`, hidratación `70`, energía `75`, fatiga `0` |
| Inventario inicial | Vacío (`0` objetos, `0.00 kg`, selección en índice `0`) |
| Estado de mundo inicial | `WorldItemState` vacío, contador de drops en `0`; sin objetos recogidos ni soltados previos |
| HUD | HUD normal visible (sin inventario abierto durante el benchmark) y HUD experimental visible a la derecha |
| Entrada | Bloqueada para acciones de juego (locomoción, táctil, interactuar, consumir, soltar, inventario, descanso, portal) mientras el modo benchmark está activo |
| Audio/reloj | Sin dependencias de fecha local; los tiempos usa `Time.get_ticks_usec()` monotónico |

La pose exacta (posición y rotación de cámara) se registra en cada fila del CSV. En la verificación
local a `1280×720` se observó cámara en `(0.0, -6.7812, 8.5)`, rotación `(3.7375, -28.4212, 0.0)°
y FOV `75°`; estos valores pueden consultarse en las columnas `camera_*` de cada ejecución real.

Al entrar al benchmark se toma una instantánea completa del juego normal (escenario, condición
física, inventario, estado de mundo, contador de drops, pose/jugador/cámara, HUD, entrada y
configuración de display) y se restaura al finalizar, cancelar o abortar la carga. El modo normal
no se altera si no se invoca el benchmark.

---

## 4. Protocolo temporal

| Fase | Duración por defecto | Registro |
| :--- | ---: | :--- |
| Carga de `e02` y preparación | variable (unos frames) | No se registra |
| Calentamiento | `30 s` | No se registran réplicas; se sondea disponibilidad de monitores y se estabiliza el render |
| Pausa previa a cada réplica | `5 s` | No se registra; el temporizador se pausa si se pierde el foco |
| Réplicas | `5 × 30 s` | Cada réplica es una unidad experimental; muestreo cada `1 s` |
| Pausa entre réplicas | `5 s` | No se registra |
| Total aproximado | `30 + 5×30 + 5×5 = 205 s` + carga | — |

- El **calentamiento** no produce filas de réplica. Si se interrumpe (pérdida de foco o
  suspensión), se aborta sin registrar réplicas y se vuelve a `READY` con la configuración de
  display restaurada.
- Cada **réplica** reinicia el estado de juego reproducible (100/70/75/0, inventario vacío,
  mundo limpio) y la pose fija antes de empezar a contar.
- La **pausa** es configurable por pruebas, con valor de protocolo `5 s`. Si la ventana pierde el
  foco durante la pausa, el temporizador restante se conserva y se reanuda al recuperar el foco.
- La **progresión visible** muestra fase, réplica/intento, condición y tiempo restante de
  calentamiento, pausa o réplica; el HUD experimental permanece visible durante todas las fases.

---

## 5. Condiciones experimentales

| Condición | Qué hace | Escala solicitada / efectiva | Restauración |
| :--- | :--- | :--- | :--- |
| `BASELINE` | Escena `e02` normal en el viewport raíz `Compatibility` | `1.0` / `1.0` | Estado inicial en cada réplica; display original al salir |
| `PIXEL_TEST` | Render 3D en `SubViewport` a media resolución interna con cámara espejo en el mismo `World3D`, mostrado con `TextureRect` bilineal a pantalla completa; HUD 2D a resolución completa; viewport raíz con `disable_3d = true` para evitar render 3D duplicado | `0.5` / verificada contra textura real (`640×360` para viewport `1280×720`) | SubViewport y `TextureRect` liberados; cámara original y `disable_3d` restaurados |
| `OBJECT_TEST` | Igual que `BASELINE` (misma resolución y escala) pero con `visible = false` únicamente en el nodo raíz `ScenarioGenerator/VegetacionYRocas` (10 árboles + 8 rocas; 38 instancias lógicas: 4 lotes MultiMesh en builds optimizados) | `1.0` / `1.0` | Se guarda y restaura el valor `visible` original del nodo |
| `OPT_1` | `VegetacionYRocas` agrupada en 4 `MultiMeshInstance3D` (`Tronco` 10, `CopaBase` 10, `CopaAlta` 10, `Roca` 8): mismas mallas, materiales, transformadas y sombras que `BASELINE`; sin cambios de iluminación global | `1.0` / `1.0` | No aplica (escena optimizada por build; `BASELINE` no disponible en este build) |
| `OPT_2` | Acumula `OPT_1` y desactiva `cast_shadow` solo en los lotes `CopaAlta` (10) y `Roca` (8); `Tronco` (10) y `CopaBase` (10) conservan sombra; `DirectionalLight3D` sin cambios | `1.0` / `1.0` | No aplica (escena optimizada por build; `BASELINE` y `OPT_1` no disponibles en este build) |

> **Separación de builds.** `BASELINE`, `OPT_1` y `OPT_2` son tres builds Web distintos del mismo
> protocolo. Cada build compila `ACTIVE_BUILD_PROFILE` e impide seleccionar una condición que no
> corresponda a su escena: en `OPT_1` `BASELINE` no está disponible
> (`baseline_no_disponible_en_build_optimizado`) y `OPT_2` queda reservada; en `OPT_2` `BASELINE`
> y `OPT_1` no están disponibles (`opt1_no_disponible_en_build_opt2`). Así ninguna escena
> optimizada puede etiquetarse como `BASELINE` y cada fila CSV registra el perfil y la configuración
> efectiva reales.

Cada cambio de condición parte de estado reproducible y de la misma pose. Si `PIXEL_TEST` no
supera la verificación obligatoria (tamaño real de textura reducido, cámara espejo activa, cámara
principal inactiva y render 3D del viewport raíz desactivado), la condición queda **no lista**,
el botón Iniciar se deshabilita y el benchmark muestra `pixel_test_no_verificado:<motivo>`; no se
declara diagnóstico de píxeles sin reducción comprobada.

> **Nota técnica sobre `Viewport.scaling_3d_scale`:** en Godot 4.8 con `Compatibility` la
> propiedad `scaling_3d_scale = 0.5` no reduce el buffer 3D de salida (documentación oficial no
> soportada en Compatibility y comprobación nativa con salida `1280×720` idéntica). Por eso
> `PIXEL_TEST` usa la alternativa real con `SubViewport` descrita arriba, sin CSS ni cambios de
> ventana. El detalle del diagnóstico está en `16_gta_s8_diagnostico.md`.

---

## 6. Estado inicial, interrupciones y reintentos

Estados del controlador: `IDLE → LOADING → READY → WARMUP → PAUSE → REPLICA → FINISHED`, con
ramas `INTERRUPTED` (reintento o cancelación) y `CANCELLED` (datos parciales conservados).

| Evento | Comportamiento |
| :--- | :--- |
| Pérdida de foco de ventana / aplicación en pausa durante **calentamiento** | Se aborta el calentamiento sin filas de réplica; se restaura display y se vuelve a `READY` |
| Pérdida de foco durante **pausa** | La pausa se congela y se reanuda al recuperar foco (no invalida réplicas) |
| Pérdida de foco / suspensión durante **réplica** | La réplica se detiene, se guarda el resumen con `valid=0`, `invalid_reason=focus_lost` (o `application_paused`) y las muestras parciales existentes; estado `INTERRUPTED` |
| Hueco entre fotogramas `> 2000 ms` (`interruption_gap_ms`) | La réplica se marca `valid=0`, `invalid_reason=frame_gap_exceeded` y pasa a `INTERRUPTED` |
| Botón/tecla **Reintentar** en `INTERRUPTED` | Se repite la misma réplica incrementando `attempt` (1, 2, …) sin borrar resumen ni filas detalladas previas |
| **Cancelar** durante réplica | Se guarda la réplica parcial como inválida (`invalid_reason=cancelled`) y las muestras; estado `CANCELLED` con botones de descarga de CSV |
| **Cancelar** en `READY` sin datos | Vuelve a `IDLE` sin crear resumen y restaura el juego normal |
| **Cancelar** durante `LOADING` | Aborta la carga y restaura la instantánea original; vuelve a `IDLE` |

Los registros originales nunca se sobrescriben silenciosamente: los intentos inválidos permanecen
identificables por `attempt`, `valid` e `invalid_reason` en ambos CSV. El reintento reanuda la
misma réplica con el mismo `run_id` y la misma condición.

---

## 7. Control experimental de V-Sync y límite de FPS

Al iniciar una ejecución (no al entrar en `READY`) el benchmark:

1. guarda `Engine.max_fps` y, si existe API de ventana, el modo V-Sync actual;
2. fija `Engine.max_fps = 0` (sin límite artificial de FPS);
3. solicita V-Sync desactivado en nativo con `DisplayServer.window_set_vsync_mode(VSYNC_DISABLED)` si `window_get_vsync_mode` / `window_set_vsync_mode` están disponibles;
4. lee el modo V-Sync observado tras el cambio y lo registra como `vsync_effective`, o `N/A` si no se puede verificar;
5. en **Web** registra `vsync_requested=disabled` y `vsync_effective=N/A`, porque el navegador y el compositor/WebXR imponen su propio ciclo de presentación y el juego no puede garantizar desactivarlo;
6. al finalizar, cancelar o abortar restaura exactamente el `Engine.max_fps` y el modo V-Sync guardados. La configuración normal nunca queda modificada de forma permanente.

Limitaciones documentadas: navegadores y WebXR pueden aplicar vsync, `requestAnimationFrame` o
reproyección asíncrona aunque el juego lo solicite; además algunos navegadores limitan la
frecuencia a la tasa del monitor o la pestaña en segundo plano. Los FPS efectivos siempre se
calculan como `frames totales / tiempo real transcurrido`, no a partir de `Engine.get_frames_per_second()`.

---

## 8. Métricas y definiciones

| Métrica | Definición precisa |
| :--- | :--- |
| `fps` (réplica) | `total_frames / elapsed_s`, con `elapsed_s` medido por `Time.get_ticks_usec()` entre el inicio y el fin real de la réplica |
| `fps` (muestra de 1 s) | `sample_frames / sample_elapsed_s` de la ventana de muestreo |
| `frame_ms` | Duración media real del fotograma: suma de duraciones entre frames consecutivos / número de frames de la réplica (o de la ventana) |
| `frame_ms_min` / `frame_ms_max` / `frame_ms_p95` | Mínimo, máximo y percentil 95 por rango más cercano de las duraciones de fotograma registradas en la réplica |
| `process_ms` | `Performance.TIME_PROCESS` convertido a ms; **no** es el frame real |
| `physics_ms` | `Performance.TIME_PHYSICS_PROCESS` convertido a ms; **no** es el frame real |
| `draw_calls` | `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` (contador del renderizador) |
| `primitives` | `Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME`; se llama **primitivas**, no “triángulos”, porque el monitor del motor no garantiza que equivalga a triángulos únicos |
| `rendered_objects` | `Performance.RENDER_TOTAL_OBJECTS_IN_FRAME` |
| `memory_mb` | `Performance.MEMORY_STATIC` en MiB; es memoria estática reportada por el motor, no RAM libre del sistema |
| `render_scale` | Escala efectiva de render de la condición |
| `viewport_width/height` | Resolución lógica del viewport raíz (`visible_rect`) |
| `internal_width/height` | Resolución interna real del buffer 3D cuando aplica (`PIXEL_TEST`: textura del `SubViewport`) |
| `N/A` | Métrica no disponible o no verificable en la plataforma; **no** significa coste cero |

**Disponibilidad de monitores.** Durante el calentamiento se sondea cada monitor. Si un contador
permanece en `0` durante todo el calentamiento, o si se trata de un contador de render en
`headless`, se registra `N/A` en lugar de interpretar el cero como ausencia de coste. En Web Debug
cualquier monitor no expuesto por el navegador/exportación se registra igualmente como `N/A`.

**Fotogramas y escrituras.** El monitor registra una vez por fotograma en memoria; no escribe a
disco por fotograma. La serialización CSV y el guardado local/descarga Web ocurren solo al
finalizar, al cancelar con datos parciales o cuando el usuario pulsa un botón de descarga.

---

## 9. CSV, metadatos y descarga

Cada ejecución produce dos archivos:

- `<run_id>_detalle.csv`: una fila por muestra (cada ~1 s) dentro de cada réplica/intento;
- `<run_id>_resumen.csv`: una fila por réplica/intento de 30 s.

`run_id` tiene formato `gta_s8_YYYYMMDDTHHMMSS_NNNN` (UTC, segundos, secuencia de sesión) y es el
mismo para todos los intentos y réplicas de una ejecución. Los timestamps son UTC
(`YYYY-MM-DDTHH:MM:SSZ`).

Columnas mínimas obligatorias presentes en ambos archivos:

```
run_id, timestamp, platform, device, browser, browser_version, condition, replica,
elapsed_s, fps, frame_ms, process_ms, physics_ms, draw_calls, primitives,
rendered_objects, memory_mb, render_scale, viewport_width, viewport_height
```

Metadatos adicionales incluyen: `attempt`, `valid`, `invalid_reason`,
`render_scale_requested`, `render_scale_effective`, `render_method`, `internal_width`,
`internal_height`, `pixel_reduction_verified`, `scenario`, `scenario_name`,
`project_version`, `engine_version`, `commit`, `build_branch`, `build_profile`,
`optimization_config`, `vegetation_render_mode`, `scene_multimesh_batches`,
`scene_multimesh_instances`, `scene_logical_meshes`, `shadow_casting_meshes`,
`shadow_disabled_meshes`, `shadow_casting_batches`, `shadow_disabled_batches`,
`directional_light_shadow_enabled`, `vsync_requested`,
`vsync_effective`, `fps_limit`, `fps_limit_requested`, `fps_limit_effective`,
`charger_status`, `thermal_state`, `camera_pos_x/y/z`, `camera_rot_x/y/z`, `camera_fov`,
`warmup_s`, `pause_s`, `user_agent`, `pair_key`, `object_test_target`,
`object_test_hidden_props`, `object_test_hidden_meshes`, `source`, y en resumen
`frame_ms_min/max/p95`, `total_frames`, `valid_samples`, `max_frame_gap_ms`. El detalle añade
`sample_index`, `elapsed_s`, `fps`, `frame_ms` y métricas por muestra. El esquema completo está
en `scripts/performance/benchmark_csv.gd` y en `15_gta_s8_instrumentacion.md`.

- **Nativo:** los CSV se guardan automáticamente en `user://gta_s8_runs/` (ruta globalizada
  mostrada en el panel) y pueden reexportarse con los botones de descarga.
- **Web:** los botones **Descargar detalle CSV** y **Descargar resumen CSV** construyen un `Blob`
  y disparan la descarga con `JavaScriptBridge.eval` (`a.download = "<run_id>_detalle.csv"`). El
  benchmark **no depende solo de `user://`** (en Web `user://` es almacenamiento del navegador,
  IndexedDB, no una carpeta visible). Si la descarga Web fallase, se intenta un respaldo local y
  se informa en el panel.
- **Metadatos de dispositivo/navegador/energía:** en Web se leen `navigator.userAgent`,
  `navigator.platform`/`userAgentData`, `navigator.hardwareConcurrency` y, si existe,
  `navigator.getBattery()` de forma asíncrona; en nativo el navegador es `N/A` y la alimentación
  es `N/A` salvo declaración manual (Godot 4.8 no expone `OS.get_power_state` en este entorno).
  El **estado térmico** siempre es declarado por el operador en el selector (`No declarado`,
  `Normal`, `Tibio`, `Caliente`).
- **Commit del build:** en nativo se consulta `git rev-parse HEAD`; en Web el build no ejecuta
  git, por lo que se usa `recursos/config/gta_s8_build_info.json` con el commit de origen y el
  `profile` del build (`BASELINE` no lo incluye por ser anterior; `OPT_1`/`OPT_2` sí). El CSV Web
  registra `commit` y `build_profile` del JSON, más la configuración efectiva de la escena leída
  en ejecución (`optimization_config` y columnas `scene_*`/`shadow_*`). Un manifiesto
  `manifest.json` en cada carpeta publicada documenta también commit de origen y configuración
  efectiva.
- **Columnas de configuración efectiva:** en builds `OPT_1`/`OPT_2` el CSV incluye
  `build_profile`, `optimization_config`, `vegetation_render_mode`, `scene_multimesh_batches`,
  `scene_multimesh_instances`, `scene_logical_meshes`, `shadow_casting_meshes`,
  `shadow_disabled_meshes`, `shadow_casting_batches`, `shadow_disabled_batches` y
  `directional_light_shadow_enabled`. `optimization_config` tiene el formato
  `profile=<perfil>;vegetation=multimesh;batches=4;instances=38;logical_meshes=38;shadow_on_meshes=<n>;shadow_off_meshes=<n>;shadow_on_batches=<n>;shadow_off_batches=<n>;directional_light_shadow=true`.
  El build `BASELINE` publicado es anterior a estas columnas; su configuración efectiva se
  documenta en `docs/baseline/manifest.json` e informe técnico.

---

## 10. Procedimiento paso a paso

### 10.1 Antes de medir (checklist)

1. Trabajar en `feature/gta-s8-performance` y confirmar que el árbol está en el commit/build
   deseado (`git rev-parse HEAD`); no mezclar builds de otras ramas o versiones.
2. Cerrar el editor, el profiler, capturadores, descargas y aplicaciones de fondo que consuman
   CPU/GPU; desactivar notificaciones y actualizaciones automáticas.
3. Conectar alimentación eléctrica y anotarla en el selector; declarar el estado térmico inicial
   (`Normal`/`Tibio`/`Caliente`) y mantener temperatura/condiciones similares entre condiciones.
4. Usar la misma resolución de ventana/viewport y el mismo dispositivo/navegador para todas las
   condiciones que se vayan a comparar (el CSV registra resolución, dispositivo y navegador).
5. En Web, usar la pestaña en primer plano, sin DevTools abierto durante la medición y sin pestañas
   pesadas; servir el build por `localhost` o HTTPS (requisito de contexto seguro para WebXR).
6. No ejecutar el Debugger/Profiler de Godot durante las réplicas; si se desea perfilar, hacerlo
   en una ejecución separada (ver `16_gta_s8_diagnostico.md`).

### 10.2 Ejecución en Godot nativo (escritorio)

Comando local usado para verificación (ajustar la ruta del ejecutable):

```powershell
Godot_v4.8-stable_win64_console.exe --path . --rendering-driver opengl3 --resolution 1280x720
```

También puede ejecutarse con `F5` desde el editor (sin profiler conectado durante la medición).

1. En el juego normal, pulsar **F8** o el botón táctil **Benchmark** (arriba a la derecha) para
   abrir el modo experimental. El panel carga `e02` y pasa a `READY`.
2. Elegir la **condición** en el selector. En el build `BASELINE` están disponibles `BASELINE`,
   `PIXEL_TEST` y `OBJECT_TEST` (`OPT_1`/`OPT_2` aparecen como reservadas). En el build `OPT_1`
   están disponibles `OPT_1`, `PIXEL_TEST` y `OBJECT_TEST` (`BASELINE` no disponible; `OPT_2`
   reservada). En el build `OPT_2` están disponibles `OPT_2`, `PIXEL_TEST` y `OBJECT_TEST`
   (`BASELINE` y `OPT_1` no disponibles). Si se elige una condición no ejecutable, el botón
   Iniciar queda deshabilitado y se muestra el motivo.
3. Declarar **estado térmico** y **alimentación eléctrica** (en Web, la opción Auto usa
   `navigator.getBattery()` cuando está disponible).
4. Pulsar **Iniciar benchmark [F9]** o el botón táctil. El panel muestra `Calentamiento`, luego
   pausa y `Réplica k/5 · intento n` con tiempo restante.
5. No mover el ratón/ventana ni cambiar de foco durante la medición. Si se pierde el foco o la
   aplicación se pausa, la réplica queda inválida y el panel ofrece **Reintentar [F9]**.
6. Al terminar, el panel muestra `Finalizado`, los CSV quedan en `user://gta_s8_runs/` y los
   botones **Descargar detalle CSV** / **Descargar resumen CSV** permiten exportarlos.
7. Para medir otra condición, pulsar **Cerrar** (o **F10/F8** en estado finalizado) y repetir
   desde el paso 1. Recomendado: misma cantidad de réplicas (5) y mismo orden de condiciones.

**Controles de teclado:** `F8` abre/cierra el modo experimental o cancela desde `READY`;
`F9` inicia o reintenta; `F10` cancela o cierra resultados. Todos tienen botón táctil equivalente
en el panel. Durante `WARMUP`/`PAUSE`/`REPLICA`, `F8` no oculta el panel ni cancela la medición.

### 10.3 Ejecución en navegador (build Web Debug local)

Los builds Web Debug monohilo (`thread_support=false`, `extensions_support=false`) se exportan con
el preset `Web` a `build/gta-s8-baseline/`, `build/gta-s8-opt1/` y `build/gta-s8-opt2/` (carpetas
ignoradas por Git) y se publican en GitHub Pages:

- raíz y `docs/baseline/`: `https://ferchodmc.github.io/ruta-segura-el-cisne/` y
  `https://ferchodmc.github.io/ruta-segura-el-cisne/baseline/` (línea base; `docs/index.html`
  raíz permanece intacto)
- `docs/opt1/`: `https://ferchodmc.github.io/ruta-segura-el-cisne/opt1/`
- `docs/opt2/`: `https://ferchodmc.github.io/ruta-segura-el-cisne/opt2/`

Cada carpeta publicada incluye un `manifest.json` con commit de origen, fecha de build y
configuración efectiva. Para servir un build localmente:

```powershell
py -m http.server 8000 --directory build/gta-s8-opt2
```

Abrir `http://localhost:8000/index.html` en un navegador de escritorio con WebGL2 (no se abrió un
navegador real durante la validación local; ver limitaciones). El procedimiento es idéntico al
nativo: botón **Benchmark** (o `F8` si el navegador entrega la tecla al canvas), elegir condición
y parámetros, Iniciar, esperar y pulsar los botones **Descargar detalle CSV** / **Descargar
resumen CSV** para bajar los archivos. En Web, `vsync_effective` será `N/A`; la alimentación Auto
puede quedar en `N/A`, en cuyo caso debe declararse manualmente. En dispositivos táctiles, los
botones del panel son el control principal.

### 10.4 Análisis estadístico

```powershell
py tools/analyze_performance.py <run_id>_resumen.csv --output-dir resultados_gta_s8
# También acepta el CSV detallado (agrega por réplica antes de analizar):
py tools/analyze_performance.py <run_id>_detalle.csv --output-dir resultados_gta_s8
```

Opciones: `--expected-duration 30` (por defecto 30 s), `--duration-tolerance 1.0` (por defecto
±1 s), `--skip-duration-check` solo para diagnóstico explícito, `--baseline-condition BASELINE`,
`--confidence 0.95`, `--alpha 0.05`. Salidas en el directorio indicado:
`resumen_condiciones.csv`, `comparaciones.csv`, `excluidos.csv`, `analisis_meta.json`,
`informe.txt` y `graficos/*.svg` (solo datos reales válidos; ver documento 15).

Criterios estadísticos: la réplica de 30 s es la unidad experimental (`n`), se informa media,
desviación estándar muestral (`n-1`), IC 95 % con t de Student (`df = n-1`; con 5 réplicas
`gl = 4`, `t ≈ 2.776445`); con `n = 1` solo se reporta referencia sin sd ni IC; las comparaciones
entre grupos independientes usan t de Welch; el emparejamiento solo se calcula si existe
`pair_key` explícito y único acordado en el diseño. Las filas sintéticas (`source` con
`synthetic`/`test`/`fixture`/… o `is_synthetic=1`), inválidas o de duración fuera de rango se
excluyen y se listan en `excluidos.csv`.

### 10.5 Instrucciones específicas PIXEL_TEST y OBJECT_TEST

- **PIXEL_TEST:** seleccionar `PIXEL_TEST` en `READY`; comprobar en el panel que muestre
  `Viewport 1280x720 → interno 640x360`, `método subviewport_3d_half_res_bilinear`,
  `verificada: true`, `escala solicitada 0.5`, `escala efectiva 0.5` y que el HUD siga nítido a
  resolución completa (solo la escena 3D se ve más suave). Si el panel muestra error
  `pixel_test_no_verificado…`, no iniciar y revisar la sección de diagnóstico del documento 16.
  El CSV debe llevar `render_method=subviewport_3d_half_res_bilinear`,
  `internal_width/height=640/360`, `pixel_reduction_verified=true`.
- **OBJECT_TEST:** seleccionar `OBJECT_TEST`; el panel indica que se oculta solo
  `VegetacionYRocas` (10 árboles + 8 rocas; 38 mallas lógicas: 38 `MeshInstance3D` en el build
  `BASELINE` o 4 lotes MultiMesh con 38 instancias en `OPT_1`/`OPT_2`). Verificar en pantalla que
  árboles/rocas desaparecen pero el terreno, la carretera, los arbustos (`ArbustosMultiMesh`), las
  montañas (`MontanasEstilizadas`), la estación y los objetos interactivos siguen presentes. El CSV
  debe llevar `object_test_target=VegetacionYRocas`, `object_test_hidden_props=18`,
  `object_test_hidden_meshes=38`, `render_scale=1.0`; en builds optimizados las columnas
  `shadow_casting_meshes`/`shadow_disabled_meshes` reflejan el perfil (38/0 en `OPT_1`, 20/18 en
  `OPT_2`). Al volver a la condición activa del build o salir del benchmark, la vegetación debe
  reaparecer exactamente.

---

## 11. Limitaciones del protocolo

- No se ejecutaron mediciones académicas definitivas (5 × 30 s por condición) en esta fase; los
  valores de la sonda nativa son solo verificación técnica local y no deben usarse como resultados
  finales. **Los FPS/rendimiento de `OPT_1` y `OPT_2` frente a `BASELINE` están pendientes de
  medición manual por el estudiante.** No se afirma ninguna mejora numérica de rendimiento sin CSV
  reales.
- No hay validación física en Android, iOS, Meta Quest 2/3 ni WebXR inmersivo; el build Web local
  no se abrió en un navegador real durante esta validación.
- El navegador y WebXR pueden imponer V-Sync/FPS y limits de pestaña; `vsync_effective` en Web es
  `N/A`. La API `navigator.getBattery()` puede no existir o requerir permisos/HTTPS; en ese caso
  usar declaración manual.
- `memory_mb` corresponde a `Performance.MEMORY_STATIC` del motor, no a la RAM libre del sistema.
- Los contadores de render de Godot son globales del renderizador y pueden no estar disponibles
  en todos los backends Web Debug; se reportan como `N/A`, nunca como 0 implícito.
- La comparación pareada solo es válida si el diseño experimental define `pair_key` de forma
  explícita (por ejemplo, mismo dispositivo/sesión/orden contrabalanceado). La coincidencia del
  número de réplica no crea emparejamiento.
- Cambios de versión (`v0.2.1` vs `0.3.0-dev`), dispositivo, navegador o resolución invalidan la
  comparación directa; documentar y estratificar siempre por plataforma/condición/versión.
