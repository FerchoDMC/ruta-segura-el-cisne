# 15 — Instrumentación GTA S8 / Performance Profiling

**Fecha:** 2026-12-28 (instrumentación base 2026-12-27; ampliada para `OPT_1`/`OPT_2`)  
**Rama:** `feature/gta-s8-performance`  
**Commit base:** `adbd4ce100fde1f05935ba910f7e910b32f16a42`  
**Motor:** Godot `4.8.stable`, `Compatibility`, GDScript sin plugins externos

Este documento describe cómo está construida la instrumentación, qué mide exactamente cada
campo, cómo se exportan los CSV, cómo funciona el analizador estadístico y qué pruebas se
ejecutaron. El protocolo experimental y las instrucciones de uso están en
`14_gta_s8_protocolo.md`; los resultados de diagnóstico local y limitaciones están en
`16_gta_s8_diagnostico.md`.

---

## 1. Arquitectura general

El benchmark es un nodo hijo final de `Main` (`escenas/main.tscn`), inactivo durante el juego
normal. No cambia el flujo normal salvo cuando el usuario lo abre y `MainController` bloquea la
entrada de juego mediante `experimental_input_locked` mientras el benchmark está activo.

| Archivo | Responsabilidad |
| :--- | :--- |
| `scripts/performance/performance_monitor.gd` (`PerformanceMonitor`) | Reloj monotónico, duración real de fotograma, ventanas de muestreo, min/max/p95, frames totales, detección de huecos, disponibilidad `N/A`, métricas de `Performance` |
| `scripts/performance/performance_benchmark.gd` (`PerformanceBenchmark`) | Máquina de estados, carga de `e02`, pose fija, snapshot/restauración, condiciones, V-Sync/FPS, interrupciones, reintentos, CSV y coordinación del overlay |
| `scripts/performance/benchmark_overlay.gd` (`BenchmarkOverlay`) | HUD experimental táctil/teclado: selector de condición, estado térmico, alimentación, progreso, monitor en vivo, resultados y botones de descarga |
| `scripts/performance/benchmark_csv.gd` (`BenchmarkCsv`) | Esquema de columnas, serialización CSV con escape RFC 4180, guardado local y descarga Web por `Blob` + `JavaScriptBridge` |
| `scripts/performance/benchmark_metadata.gd` (`BenchmarkMetadata`) | Plataforma, dispositivo, navegador/UA, batería Web asíncrona, detección de navegador, resolución de alimentación, V-Sync, commit/build |
| `scripts/performance/pixel_test_renderer.gd` (`PixelTestRenderer`) | Alternativa real de media resolución 3D con `SubViewport` y verificación obligatoria |
| `scripts/performance/object_test_diagnostics.gd` (`ObjectTestDiagnostics`) | Diagnóstico de grupos repetidos de `e02`, selección, ocultado y restauración de `VegetacionYRocas`; verificación estructural MultiMesh/AABB/sombras por perfil |
| `scripts/procedural/scenario_generator.gd` | Generación de `e02`; en builds optimizados agrupa `VegetacionYRocas` en 4 `MultiMeshInstance3D` (`OPT_1`) y aplica sombras selectivas (`OPT_2`, `SHADOW_DISABLED_PARTS = ["CopaAlta", "Roca"]`) |
| `scripts/nucleo/main_controller.gd` | Añadido `experimental_input_locked` y guardas de entrada; el resto de la lógica no cambia |
| `project.godot` | Acciones `benchmark_toggle` (F8), `benchmark_start` (F9), `benchmark_cancel` (F10) |
| `escenas/main.tscn` | Nodo `PerformanceBenchmark` hijo de `Main` |
| `tools/analyze_performance.py` | Análisis estadístico y generación de CSV/SVG con biblioteca estándar |
| `tests/test_performance_benchmark.gd` | Suite GDScript de la instrumentación (236 verificaciones en la línea base original; 272 tras `OPT_1` y 278 tras `OPT_2`) |
| `tests/test_analyze_performance.py` | Suite Python del analizador (13 casos) |
| `recursos/config/gta_s8_build_info.json` | Commit/rama del build para que el CSV Web registre el hash real (el binario Web no puede ejecutar `git`) |

---

## 2. Monitor de rendimiento (`PerformanceMonitor`)

### 2.1 Medición de fotogramas

- `PerformanceBenchmark._process()` llama una vez por fotograma a `monitor.record_frame(now)`
  durante `REPLICA`, usando `Time.get_ticks_usec()` (reloj monotónico de alta resolución).
- `record_frame(now_usec)` calcula `frame_ms = max(0, (now - last_frame) / 1000.0)` y acumula:
  `total_frames`, `total_frame_ms`, `frame_durations_ms`, ventana actual y hueco máximo.
- `stop_replica(now_usec)` calcula:
  - `elapsed_s = (now - replica_start_usec) / 1e6`;
  - `fps = total_frames / elapsed_s` (**FPS efectivos reales**, no `Engine.get_frames_per_second()`);
  - `frame_ms = total_frame_ms / total_frames` (duración acumulada / frames);
  - `frame_ms_min`, `frame_ms_max`, `frame_ms_p95` por rango más cercano sobre la lista ordenada
    de duraciones reales;
  - `max_frame_gap_ms`, `frame_gap_exceeded` si algún hueco supera `interruption_gap_ms`
    (`2000 ms` por defecto);
  - `elapsed_s`, `total_frames`, `valid_samples` y la lista de muestras.
- Las muestras de ventana se emiten cuando `(now - window_start) / 1e6 >= sample_interval_s`
  (1 s por defecto), o al cerrar la réplica si hay frames pendientes. Cada muestra guarda
  `sample_index`, `elapsed_s` acumulado, `sample_elapsed_s`, `sample_frames`, `fps` de ventana y
  `frame_ms` medio de ventana, además de las métricas instantáneas de `Performance`.
- La visualización en vivo usa una ventana separada de 0,5 s y no contamina las muestras de
  réplica. La UI del monitor se actualiza cada 250 ms y el progreso cada 100 ms para reducir carga
  de interfaz; el muestreo de frames ocurre siempre cada fotograma.

### 2.2 Disponibilidad y `N/A`

`begin_probe()` / `capture_probe()` se ejecutan durante el calentamiento y `finalize_probe()`
decide disponibilidad: un monitor con valor `> 0` en algún momento se considera disponible; si
permanece en `0` durante todo el calentamiento (o es un contador de render en `headless`), se
marca no disponible y se serializa como `N/A`. En Web Debug, si un monitor no está expuesto, se
registra `N/A`. El analizador diferencia `N/A` de `0` (no convierte cadenas `N/A` en cero).

Métricas leídas con `Performance.get_monitor(...)`:

| Columna | Monitor Godot | Unidad / nota |
| :--- | :--- | :--- |
| `process_ms` | `Performance.TIME_PROCESS * 1000` | ms de proceso del motor; distinto del frame real |
| `physics_ms` | `Performance.TIME_PHYSICS_PROCESS * 1000` | ms de física del motor; distinto del frame real |
| `draw_calls` | `Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME` | entero |
| `primitives` | `Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME` | entero; se reporta como “primitivas”, no como triángulos |
| `rendered_objects` | `Performance.RENDER_TOTAL_OBJECTS_IN_FRAME` | entero |
| `memory_mb` | `Performance.MEMORY_STATIC / 1048576` | MiB de memoria estática del proceso reportada por el motor |

`PerformanceMonitor` no contiene llamadas a `FileAccess` ni `DirAccess`: no hay escritura a disco
por fotograma (comprobado por prueba automática en el código fuente y por ausencia de archivos
durante la réplica en la prueba de integración).

---

## 3. Controlador del benchmark (`PerformanceBenchmark`)

### 3.1 Estados y transiciones

`IDLE → LOADING → READY → WARMUP → PAUSE → REPLICA → FINISHED`, con `INTERRUPTED` y `CANCELLED`.

- `enter_benchmark_mode()`: exige `Main` cargado, jugador sin XR activo y sin transición en
  curso; limpia resultados de sesión anteriores; toma la instantánea del juego normal; bloquea
  entrada; carga `e02`; valida spawn; fija pose; aplica condición; queda en `READY`.
- `start_or_retry()`: desde `READY` verifica condición (incluida verificación PIXEL_TEST en cada
  inicio), crea un nuevo `run_id`, aplica configuración experimental de display y entra en
  `WARMUP`. Desde `INTERRUPTED` verifica la condición, conserva `run_id`/datos y reinicia la
  misma réplica incrementando `attempt`.
- `_process()`: si está midiendo, registra frame en `REPLICA`, sondea disponibilidad en `WARMUP`,
  actualiza UI/progreso y avanza la fase. Se detiene si `_finalizing` o `_condition_switching`.
- `notify_interruption(reason)`: calentamiento → aborta a `READY`; pausa → congela temporizador;
  réplica → guarda intento inválido con muestras parciales y pasa a `INTERRUPTED`.
- `_finish_run()` y `cancel_run()`: detienen monitor, restauran condición y display, serializan
  CSV/guardan si hay datos, restauran la instantánea del juego y fijan estado final. Durante la
  restauración `_finalizing = true` impide que `_process()` avance fases.
- `_notification()` traduce `NOTIFICATION_APPLICATION_FOCUS_OUT`,
  `NOTIFICATION_WM_WINDOW_FOCUS_OUT`, `NOTIFICATION_APPLICATION_PAUSED` y la recuperación de foco;
  en `headless` se omite para que las pruebas simulen interrupciones con `notify_interruption()`.

### 3.2 Instantánea y restauración del juego normal

`_capture_gameplay_snapshot()` guarda y `_restore_gameplay_snapshot()` restaura:

- escenario actual y estado del `PlayerCondition` (resistencia, hidratación, energía, fatiga,
  distancias, estado de descanso y datos relevantes);
- `InventoryModel` (espacios, objetos, selección, contador local de UID) y `WorldItemState`
  (UID recogidos y objetos soltados por escenario), más `_drop_counter`;
- pose/transformada/rotación/velocidad del jugador, `last_safe_position`,
  `fall_recovery_count`, locomoción y estado de procesamiento de entrada;
- transformada y pitch de la cámara de ventana (`window_camera`, `_pitch_rad`);
- estado del HUD: inventario abierto/cerrado, prompt, feedback;
- modo de ratón y configuración de display (V-Sync y `Engine.max_fps`).

Al entrar en benchmark se cierra el inventario (para no tapar el HUD experimental) y se
restaura `_inventory_open` al salir. `MainController.experimental_input_locked` bloquea
`_unhandled_input`, interacción, inventario, selección de espacio, consumo, soltado, descanso,
portal y la señal táctil de movimiento; no modifica las reglas de juego cuando está en `false`.
El estado inicial de cada réplica se reinicia a `100/70/75/0`, inventario vacío y mundo limpio
(`_reset_benchmark_gameplay_state()`), y la pose se reaplica con `_apply_fixed_pose()`.

### 3.3 Condiciones y restauración

- **`BASELINE`:** viewport raíz `Compatibility`, `requested_scale=1.0`, `effective_scale=1.0`,
  `method=root_viewport_compatibility`, `internal = viewport`, `pixel_reduction_verified=N/A`.
- **`PIXEL_TEST`:** `PixelTestRenderer.enable(window_camera, 0.5)`:
  1. crea `CanvasLayer` (layer `-10`) con `TextureRect` a pantalla completa, `STRETCH_SCALE` y
     filtro `TEXTURE_FILTER_LINEAR`;
  2. crea `SubViewport` de tamaño `round(viewport * 0.5)`, `own_world_3d = false` (comparte el
     `World3D` de la escena, sin duplicar mundo), `render_target_update_mode = ALWAYS`,
     `msaa_3d = DISABLED`, `screen_space_aa = DISABLED`, `use_taa = false`;
  3. crea `Camera3D` espejo dentro del `SubViewport` y copia cada frame transformada,
     proyección, FOV, near/far, keep-aspect y cull-mask de la cámara original;
  4. asigna la textura del `SubViewport` al `TextureRect`;
  5. desactiva la cámara original y activa `disable_3d = true` en el viewport raíz para que solo
     el `SubViewport` dibuje la escena 3D (ver diagnóstico en el documento 16: al desactivar la
     cámara, Godot promovía `XRCamera3D` y el viewport raíz duplicaba el render 3D a resolución
     completa);
  6. `verify()` exige: cámara original no actual, cámara espejo actual, `disable_3d` activo en
     raíz, tamaño de textura real == tamaño interno esperado, reducción real (`< viewport`) y
     escala efectiva ≈ solicitada. El resultado se registra y se vuelve a verificar justo antes
     de iniciar; si falla, `PIXEL_TEST` no se ejecuta (`pixel_test_no_verificado:<motivo>`).
  7. `disable()` restaura `_source_camera.current` original, `disable_3d` original y libera los
     nodos creados.
- **`OBJECT_TEST`:** `ObjectTestDiagnostics.get_selection_summary()` valida el grupo
  `ScenarioGenerator/VegetacionYRocas` (18 props: 10 árboles × 3 mallas lógicas + 8 rocas × 1
  = 38 mallas lógicas; 4 materiales; 0 colisiones, 0 scripts, 0 interactables). En el build
  `BASELINE` son 38 `MeshInstance3D` con 38 sombras activas; en `OPT_1`/`OPT_2` son 4 lotes
  MultiMesh con 38 instancias y el conteo de sombras depende del perfil (38/0 en `OPT_1`, 20/18 en
  `OPT_2`). `hide_selected_group()` guarda `previous_visible` y fija `target.visible = false` en el
  nodo raíz. No se toca ningún hijo, colisión, script ni otro grupo. `restore_visibility()` restaura
  el valor guardado. `diagnose()` contabiliza además `ArbustosMultiMesh` (16 instancias) y
  `MontanasEstilizadas` (6 mallas), que se descartan explícitamente para no alterar elementos
  seleccionados.
- **`OPT_1` (build `ACTIVE_BUILD_PROFILE = "OPT_1"`):** `VegetacionYRocas` se genera con 4
  `MultiMeshInstance3D` (`MultiMesh_Tronco` 10, `MultiMesh_CopaBase` 10, `MultiMesh_CopaAlta` 10,
  `MultiMesh_Roca` 8) compartiendo mallas, materiales y transformadas originales; cada lote tiene
  `custom_aabb` explícita ajustada a la unión real de sus instancias transformadas y
  `cast_shadow = ON`. El perfil está predeterminado en el selector; `BASELINE` no está disponible
  (`baseline_no_disponible_en_build_optimizado`) y `OPT_2` aparece reservada
  (`reservada_sin_optimizacion`). `ObjectTestDiagnostics.verify_optimization_state()` comprueba
  4 lotes, 38 instancias, 18 props, 10 árboles, 8 rocas, 4 materiales, ausencia de
  `MeshInstance3D`, AABB finitas/coincidentes con la unión transformada y 38 mallas con sombra.
- **`OPT_2` (build `ACTIVE_BUILD_PROFILE = "OPT_2"`):** acumula `OPT_1` y aplica
  `SHADOW_DISABLED_PARTS = ["CopaAlta", "Roca"]`: los lotes `MultiMesh_CopaAlta` (10) y
  `MultiMesh_Roca` (8) usan `cast_shadow = OFF`, mientras `MultiMesh_Tronco` (10) y
  `MultiMesh_CopaBase` (10) conservan `cast_shadow = ON`. `DirectionalLight3D` (`shadow_enabled =
  true`, `light_energy = 1.15`) y el resto de la iluminación global no se modifican. En este build
  `BASELINE` (`baseline_no_disponible_en_build_optimizado`) y `OPT_1` (`opt1_no_disponible_en_build_opt2`)
  no están disponibles; `OPT_2` está predeterminada y verificada. La verificación estructural exige
  20 mallas con sombra / 18 sin sombra, 2 lotes con sombra / 2 sin sombra y el estado exacto
  ON/OFF por lote. El metadato `gta_shadow_disabled_parts` en `VegetacionYRocas` registra las
  partes desactivadas.

### 3.4 Configuración experimental de V-Sync / FPS

`_apply_experimental_display_config()` guarda `Engine.max_fps` y el modo V-Sync actual, fija
`Engine.max_fps = 0`, solicita `VSYNC_DISABLED` si `DisplayServer.has_method("window_get_vsync_mode")`
y `window_set_vsync_mode` existen y no es headless, y registra lo observado con
`window_get_vsync_mode()`. En Web se registra `vsync_effective = N/A`. La configuración efectiva
se guarda en `_display_config` y se copia a cada fila CSV (`vsync_requested`, `vsync_effective`,
`fps_limit`, `fps_limit_requested`, `fps_limit_effective`). `_restore_experimental_display_config()`
restaura `Engine.max_fps` y el modo V-Sync originales y limpia `_display_config`; se invoca al
finalizar, cancelar, abortar calentamiento o cerrar.

### 3.5 HUD experimental

`BenchmarkOverlay` (CanvasLayer) crea un botón táctil superior derecho **Benchmark** cuando el
panel está colapsado y un panel expandido con:

- título, estado y mensaje contextual;
- selector de condición (`OptionButton`) y selectores de estado térmico y alimentación;
- texto de configuración efectiva (escala, método, viewport/interno, V-Sync/FPS, protocolo);
- fase, réplica/intento y tiempo restante con barra de progreso;
- monitor en vivo con FPS/frame real, `process_ms`/`physics_ms`, draw calls/primitivas/objetos,
  memoria, viewport/interno, escala/método/verificación y V-Sync;
- texto de resultados/guardado/descarga;
- botones táctiles **Iniciar benchmark [F9]**, **Cancelar [F10]**, **Descargar detalle CSV** y
  **Descargar resumen CSV** (los de descarga se habilitan solo si hay resultados).

Los controles se habilitan/deshabilitan según la fase; el panel permanece visible durante
calentamiento, pausa, réplica, interrupción y resultados. El HUD normal permanece detrás con el
inventario cerrado durante el benchmark.

---

## 4. CSV y metadatos

### 4.1 Esquema

`BenchmarkCsv` define dos conjuntos de columnas:

- **Metadatos compartidos** (`SHARED_META_COLUMNS`): `run_id`, `timestamp`, `platform`,
  `device`, `browser`, `browser_version`, `condition`, `replica`, `attempt`, `valid`,
  `invalid_reason`, `render_scale`, `render_scale_requested`, `render_scale_effective`,
  `render_method`, `viewport_width`, `viewport_height`, `internal_width`, `internal_height`,
  `pixel_reduction_verified`, `scenario`, `scenario_name`, `project_version`, `engine_version`,
  `commit`, `build_branch`, `build_profile`, `optimization_config`, `vegetation_render_mode`,
  `scene_multimesh_batches`, `scene_multimesh_instances`, `scene_logical_meshes`,
  `shadow_casting_meshes`, `shadow_disabled_meshes`, `shadow_casting_batches`,
  `shadow_disabled_batches`, `directional_light_shadow_enabled`, `vsync_requested`,
  `vsync_effective`, `fps_limit`,
  `fps_limit_requested`, `fps_limit_effective`, `charger_status`, `thermal_state`,
  `camera_pos_x`, `camera_pos_y`, `camera_pos_z`, `camera_rot_x`, `camera_rot_y`, `camera_rot_z`,
  `camera_fov`, `warmup_s`, `pause_s`, `user_agent`, `pair_key`, `object_test_target`,
  `object_test_hidden_props`, `object_test_hidden_meshes`, `source`.
- **Detalle por muestra** (`DETAIL_COLUMNS`): metadatos compartidos + `sample_index`,
  `elapsed_s`, `fps`, `frame_ms`, `process_ms`, `physics_ms`, `draw_calls`, `primitives`,
  `rendered_objects`, `memory_mb`.
- **Resumen por réplica** (`SUMMARY_COLUMNS`): metadatos compartidos + `elapsed_s`, `fps`,
  `frame_ms`, `frame_ms_min`, `frame_ms_max`, `frame_ms_p95`, `total_frames`, `valid_samples`,
  `max_frame_gap_ms`, `process_ms`, `physics_ms`, `draw_calls`, `primitives`,
  `rendered_objects`, `memory_mb`.

Los campos no disponibles se serializan como `N/A`; `NaN`/`Inf` también como `N/A`. Los valores
se redondean de forma explícita (`snappedf`/`String.num`) y se escapan comas, comillas y saltos
de línea con comillas dobles. El campo `source` vale `gta_s8_benchmark` en datos reales; el
analizador excluye cualquier fila con `source` sintético o `is_synthetic` verdadero.

### 4.2 Metadatos de entorno

- **Plataforma:** `web` si `OS.has_feature("web")`, si no `native`.
- **Dispositivo:** nativo `OS.get_model_name() | OS.get_processor_name() | OS.get_name()`;
  Web `navigator.platform`/`userAgentData.platform | cores=<hardwareConcurrency>`.
- **Navegador/versión:** detección por UA (Edge, Opera, Firefox, Chrome, Safari) y `N/A` en nativo.
- **Energía:** selector manual (`Auto`, `Alimentación externa`, `Descargando`, `Cargando`,
  `Llena`, `Desconocido`). En Web `Auto` lee `navigator.getBattery()` de forma asíncrona mediante
  una variable global JS sondeada cada ~1 s y registra `charging`/`discharging`/`full`; si no está
  disponible → `N/A`. En nativo `Auto` → `N/A` (no existe monitor de batería portable en Godot
  4.8; `OS.get_power_state` no está disponible). La declaración manual siempre prevalece.
- **Estado térmico:** siempre declarado por el operador (`no_declarado`, `normal`, `tibio`,
  `caliente`); se fija al iniciar la ejecución y se copia a todas las filas.
- **Commit/rama/perfil:** nativo lee `git rev-parse HEAD` / `git rev-parse --abbrev-ref HEAD`; si
  git no está disponible usa `recursos/config/gta_s8_build_info.json`. En Web siempre usa ese JSON
  (que en `OPT_1`/`OPT_2` incluye el campo `profile`), porque el build exportado no ejecuta
  procesos externos. La configuración efectiva de la escena se lee en caliente al preparar cada
  réplica (`scene_multimesh_batches`, `scene_multimesh_instances`, `scene_logical_meshes`,
  sombras activas/desactivadas por malla lógica y por lote, y
  `directional_light_shadow_enabled`) y se registra en `optimization_config` y en las columnas
  correspondientes de detalle y resumen.
- **Versión de motor:** `Engine.get_version_info().string` (por ejemplo
  `4.8-stable (official)`); versión de proyecto desde `application/config/version` (`0.3.0-dev`).

### 4.3 Guardado y descarga

- `BenchmarkCsv.save_local(directory, filename, content)` crea el directorio (acepta
  `user://`, `res://` o ruta absoluta) y escribe con `FileAccess.WRITE`; devuelve la ruta o `""`.
- Al finalizar o cancelar con datos se generan `last_detail_csv` y `last_summary_csv`, se guardan
  en `user://gta_s8_runs/<run_id>_detalle.csv` y `<run_id>_resumen.csv` (configurable por
  `export_directory`), y se actualizan `last_saved_paths`.
- `_export_detail()` / `_export_summary()`: en Web llaman a `BenchmarkCsv.download_web()`, que
  crea un `Blob` `text/csv;charset=utf-8`, un enlace temporal `<a download=...>`, hace `click()` y
  revoca la URL; usa `JSON.stringify` para insertar nombre y contenido en el script JS de forma
  segura. Si la descarga Web fallase, intenta guardar en el respaldo local y lo notifica. En
  nativo guarda localmente y muestra la ruta.
- `_process()` nunca serializa ni guarda CSV; solo `_finalize_csv_and_save()` y las acciones
  explícitas de descarga lo hacen.

---

## 5. Analizador estadístico (`tools/analyze_performance.py`)

Implementado solo con biblioteca estándar de Python (`argparse`, `csv`, `json`, `math`,
`statistics`, `pathlib`), sin `numpy`, `scipy`, `matplotlib` ni `pytest`.

### 5.1 Entrada y validación

- Acepta el CSV de resumen (`kind = resumen`) o el detallado (`kind = detalle_agregado`). Si es
  detallado, agrupa por `(run_id, platform, condition, replica, attempt)`, calcula medias de
  métricas por réplica, suma `sample_frames` como `total_frames`, toma `elapsed_s` máximo y
  calcula min/max/p95 de los `frame_ms` de muestra; `valid` es verdadero solo si todas las
  muestras son válidas.
- Exige las columnas mínimas obligatorias; si faltan, termina con código 2 y mensaje.
- `classify_row()` excluye:
  - datos sintéticos: `is_synthetic` verdadero o `source` que contenga
    `synthetic`/`sintetic`/`fixture`/`mock`/`fake`/`dummy`/`demo`/`test` (sin distinguir
    mayúsculas);
  - réplicas inválidas (`valid=0` o `invalid_reason` no vacío), con motivo;
  - plataforma/condición ausentes;
  - duración ausente o fuera de `expected_duration ± duration_tolerance` (por defecto `30 ± 1 s`;
    configurable; `--skip-duration-check` para diagnóstico explícito).
- Los excluidos se escriben en `excluidos.csv` con `exclusion_reason`; **nunca** alimentan las
  tablas de resultados ni los gráficos. Si no hay filas reales válidas, las tablas quedan vacías
  y no se generan gráficos (`has_real_valid_data=false`).

### 5.2 Estadística

- **t de Student:** `regularized_incomplete_beta` + fracción continua de Lentz para el valor p
  bilateral; `t_critical(df, confidence)` por búsqueda binaria sobre la CDF bilateral. Con
  `df=4` y 95 % da `2.776445…` (verificado en pruebas).
- **Resumen por plataforma/condición** (cada fila válida es una réplica):
  `n_replicas`, `fps_mean`, `fps_sd` (muestral `n-1`), `fps_ci95_low/high`, `fps_t_critical`;
  equivalentes para `frame_ms`; `draw_calls_mean`, `primitives_mean`, `rendered_objects_mean`,
  `memory_mb_mean` (si todos son `N/A` → `N/A`, no 0); variación porcentual de FPS y frame ms
  respecto a `BASELINE` de la misma plataforma. Con `n=1` solo media como referencia, sin sd ni
  IC (nota `n=1: solo referencia, sin sd ni IC`). Con `n=0` no hay grupo.
- **Welch:** comparación bilateral de `fps` y `frame_ms` entre baseline y cada otra condición de
  la misma plataforma, con `t = (m1 - m2) / sqrt(s1²/n1 + s2²/n2)`, grados de libertad
  Welch-Satterthwaite, valor p y marca `significant` con `alpha` (0.05 por defecto). Requiere
  `n>=2` en ambos grupos.
- **Emparejado:** solo se calcula si existen filas con `pair_key` explícito no vacío en ambos
  grupos, al menos 2 pares comunes y sin `pair_key` duplicado dentro de un grupo. Usa diferencias
  `baseline - condición`, `t = mean(diff) / (sd(diff)/sqrt(n))`, `df = n-1` y lo documenta como
  `method_detail = t_pareada_por_pair_key`. La coincidencia del número de réplica **no** se usa
  como emparejamiento. Las filas sin `pair_key` no se emparejan.
- **Variación vs baseline:** `(media_condición - media_baseline) / media_baseline * 100` (para
  frame ms, un valor negativo indica menor tiempo de fotograma); baseline = 0 % si existe; si no
  hay baseline para la plataforma se deja `N/A` y se anota.

### 5.3 Salidas

En `--output-dir` (por defecto `resultados_gta_s8`):

- `resumen_condiciones.csv`: columnas `platform, condition, n_replicas, fps_mean, fps_sd,
  fps_ci95_low, fps_ci95_high, fps_t_critical, frame_ms_mean, frame_ms_sd, frame_ms_ci95_low,
  frame_ms_ci95_high, frame_ms_t_critical, draw_calls_mean, primitives_mean,
  rendered_objects_mean, memory_mb_mean, variation_fps_vs_baseline_pct,
  variation_frame_ms_vs_baseline_pct, baseline_condition, devices, browsers, note`;
- `comparaciones.csv`: `platform, variable, baseline_condition, condition, method, method_detail,
  n_baseline, n_condition, n_pairs, mean_baseline, mean_condition, mean_difference, statistic_t,
  df, p_value_two_sided, alpha, significant, note`;
- `excluidos.csv`: motivos y datos de filas excluidas;
- `analisis_meta.json`: metadatos de entrada, conteos, opciones y gráficos generados;
- `informe.txt`: resumen legible con criterios aplicados;
- `graficos/fps_por_condicion.svg`, `graficos/frame_ms_por_condicion.svg` (barras horizontales
  con IC 95 % cuando existe) y `graficos/variacion_vs_baseline.svg` (solo condiciones distintas
  de baseline con variación calculable). SVG puro, sin librerías gráficas.

### 5.4 Uso

```powershell
py tools/analyze_performance.py <resumen_o_detalle>.csv --output-dir resultados_gta_s8
```

Opciones: `--expected-duration` (30.0), `--duration-tolerance` (1.0),
`--skip-duration-check`, `--baseline-condition` (`BASELINE`), `--confidence` (0.95),
`--alpha` (0.05). Códigos de salida: `0` correcto (incluido el caso sin datos reales, con
aviso), `2` error de archivo/columnas.

---

## 6. Pruebas y validación de la instrumentación

### 6.1 Suite GDScript (`tests/test_performance_benchmark.gd`)

Comando:

```powershell
Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_performance_benchmark.gd
```

Resultado real en la línea base: **236 PASS, 0 FAIL**; tras `OPT_1` (commit
`ceb4ecf1e487c353e6a33386d16def7ff4f00ca4`): **272 PASS, 0 FAIL**; tras `OPT_2` (commit
`8075a2aaedd8329baca671b079016bea54bfadd9`): **278 PASS, 0 FAIL**; salida `0`, sin `SCRIPT ERROR`.
La suite es consciente del perfil activo (`ACTIVE_BUILD_PROFILE`) y valida las expectativas
correspondientes a `OPT_1` o `OPT_2`. Cubre:

- monitor: FPS efectivo `frames/tiempo real`, frame medio = suma/frames, min/max/p95, muestras,
  huecos > 2 s, `N/A` en headless y monitores no disponibles, ausencia de `FileAccess`/`DirAccess`;
- CSV: columnas mínimas y metadatos, escape, `NaN`/`Inf` → `N/A`, descarga Web no aplica en
  nativo, `InputMap` F8/F9/F10 y conservación de `I`, metadatos de plataforma/versión/commit,
  alimentación, nombres de V-Sync;
- integración: snapshot/restauración de escenario, condición física, inventario, `WorldItemState`,
  contador de drops, pose/jugador/cámara, HUD, bloqueo de entrada y `Engine.max_fps`; carga de
  `e02`; estado inicial `100/70/75/0`; inventario vacío y mundo limpio; pose fija; selector y
  disponibilidad por perfil (BASELINE no disponible en builds optimizados; la otra condición OPT
  no disponible/reservada según build; condición activa ejecutable y verificada); estructura
  MultiMesh (4 lotes,
  conteos 10/10/10/8, mallas compartidas, AABB explícitas válidas y no vacías, metadatos de
  partes, sombras ON/OFF por perfil y `DirectionalLight3D.shadow_enabled=true`); `PIXEL_TEST`
  verificado (tamaño de textura, `disable_3d` del viewport raíz, cámara espejo activa, `World3D`
  compartido, fallo controlado si no se reduce y recuperación); `OBJECT_TEST` (18 props, 38
  mallas lógicas/instancias, 10 árboles, 8 rocas, 4 materiales, sombras 38/0 o 20/18 según perfil,
  0 colisiones/scripts/interactables, `ArbustosMultiMesh` 16 instancias, `MontanasEstilizadas` 6
  mallas, solo `VegetacionYRocas` oculto, otros grupos/terreno/carretera/WorldItems/colisiones
  intactos, restauración exacta y retorno a la condición activa del build); protocolo corto
  acelerado con 2 réplicas (sin escribir CSV
  durante la réplica, guardado de ambos archivos, FPS efectivo, `N/A` en headless, recuperación
  total); interrupción en réplica con intento inválido + reintento `attempt=2` conservando datos;
  cancelación con datos parciales; cancelación desde `READY` sin datos; controles táctiles
  (botones); calentamiento interrumpido; regresión de juego normal.

### 6.2 Suite Python (`tests/test_analyze_performance.py`)

Comando:

```powershell
py -m unittest tests.test_analyze_performance -v
```

Resultado real: **13/13 OK** (junto con `tests/test_process_gpx.py` 4/4, total 17/17). Cubre:
valores críticos t (`df=1`, `df=4≈2.776445`), p en el valor crítico, media/sd muestral/IC,
`n=1` sin sd/IC, Welch (t, df Welch-Satterthwaite, simetría al invertir grupos, `n<2`),
pareado, detección de sintéticos, clasificación de filas inválidas/duración, pipeline con
exclusión de sintéticos/inválidos/fuera de rango, `N/A` no convertido a 0, grupo `n=1`,
variación vs baseline, ausencia de emparejamiento sin `pair_key` y emparejamiento solo con
`pair_key` único, duplicados de `pair_key` que inhiben emparejamiento, entrada solo sintética sin
gráficos, agregación de CSV detallado, CLI y archivo inexistente. Todos los datos de prueba son
sintéticos y se generan en directorios temporales; no se usan como resultados académicos.

### 6.3 Regresión de fases previas

Resultados reales en la rama `feature/gta-s8-performance` tras los cambios:

| Suite | Resultado |
| :--- | :--- |
| `test_fase1_godot.gd` | 24/24 PASS, fallos 0 |
| `test_fisica_hotfix11.gd` | 24/24 PASS, fallos 0 |
| `test_fase3_inventario.gd` | 110/110 PASS, fallos 0 |
| `test_fase3_supervivencia.gd` | 58/58 PASS, fallos 0 |
| `test_fase3_integracion.gd` | 182/182 PASS, fallos 0 |
| `test_performance_benchmark.gd` (línea base / OPT_1 / OPT_2) | 236/236 · 272/272 · 278/278 PASS, fallos 0 |
| `test_analyze_performance.py` + `test_process_gpx.py` | 13/13 + 4/4 OK |

Todas las suites GDScript se ejecutaron con `--headless --path . --script res://tests/<suite>.gd`.
La importación con `--headless --path . --import --quit` finalizó sin errores; se mantuvieron
solo los avisos preexistentes de UID duplicado entre `docs/index*.png` y `build/web/index*.png`
(no se tocaron esos directorios).

### 6.4 Verificación nativa OpenGL (sonda técnica)

Se ejecutó una sonda nativa local (`--rendering-driver opengl3 --resolution 1280x720`) con
duraciones aceleradas (`0.2 s` de calentamiento, `0.8 s` de réplica, 1 réplica, `0.05 s` de pausa,
muestreo `0.1 s`) para comprobar contadores reales y la reducción efectiva de `PIXEL_TEST`. Los
valores medidos y su lectura están en `16_gta_s8_diagnostico.md`; son verificación técnica local
de una sola réplica corta y **no** sustituyen el protocolo académico de 5 × 30 s.

---

## 7. Limitaciones de la instrumentación

- `Performance` no expone en todas las plataformas los contadores de render; en Web Debug y
  `headless` pueden quedar en `N/A`. No se debe equiparar `N/A` con coste cero.
- `primitives` es el contador del motor (`RENDER_TOTAL_PRIMITIVES_IN_FRAME`); no se etiqueta como
  “triángulos” ni se garantiza que coincida con el número de triángulos únicos de la escena.
- `memory_mb` es memoria estática reportada por el motor, no memoria libre del sistema.
- La reducción de `PIXEL_TEST` se verifica por tamaño real de textura del `SubViewport` y
  estado de render; no se mide directamente el coste de llenado de píxeles del GPU con un
  contador específico (Godot no lo expone de forma portable). En Compatibility el filtro
  bilineal del `TextureRect` añade una pasada 2D a pantalla completa.
- `PIXEL_TEST` sustituye la propiedad `scaling_3d_scale` porque no reduce el buffer en
  Compatibility; no es una prueba de esa propiedad.
- El estado térmico es declarado por el operador; no hay sensor térmico accesible desde el juego.
- La alimentación en Web depende de `navigator.getBattery()` (puede no existir/requerir contexto
  seguro); en nativo solo declaración manual.
- El commit en Web proviene del JSON de build; si se exporta sin actualizar ese archivo, el hash
  registrado no corresponderá al código exportado. Por eso cada build (`BASELINE`, `OPT_1`,
  `OPT_2`) tiene un commit de código propio seguido de un commit de metadatos que actualiza
  `recursos/config/gta_s8_build_info.json` (`commit`, `profile`, `note`, `built_at`) antes de
  exportar. El `commit` registrado es el del código de optimización; el build se exporta desde el
  commit de metadatos posterior (el único cambio adicional es ese JSON). Los manifiestos en
  `docs/*/manifest.json` y el informe técnico documentan ambos hashes.
- En Godot headless la lectura del buffer `MultiMesh` puede devolver 0 transformadas
  (`get_instance_transform()` identidad); la verificación estructural y las pruebas usan
  `gta_instance_transforms` como copia lógica solo cuando el buffer está vacío, mientras que una
  sonda nativa con render real confirmó que el buffer GPU conserva las 38 transformadas exactas
  de la línea base.
- No se ejecutó el Debugger/Profiler de Godot durante las réplicas ni se validó el build en un
  navegador real en esta fase.
