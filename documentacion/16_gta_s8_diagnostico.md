# 16 — Diagnóstico GTA S8 y línea base pre-optimización

**Fecha:** 2026-12-28 (diagnóstico base 2026-12-27; ampliado con `OPT_1` y `OPT_2`)  
**Rama:** `feature/gta-s8-performance`  
**Commit base de partida:** `adbd4ce100fde1f05935ba910f7e910b32f16a42`  
**Versión experimental:** `0.3.0-dev` (GPE S8 + inventario/supervivencia de Fase 3)  
**Estado de optimizaciones:** `OPT_1` (MultiMesh) y `OPT_2` (MultiMesh + sombras selectivas) implementadas en commits independientes y publicadas como builds Web Debug separados; mediciones de FPS pendientes

> **Naturaleza de los datos de este documento.** La sonda nativa de la sección 5 es una
> verificación técnica local de una sola réplica corta y acelerada, no una medición académica
> definitiva. Los resultados académicos deben obtenerse ejecutando el protocolo completo
> (calentamiento 30 s + 5 réplicas de 30 s, muestreo 1 s) por condición y plataforma. No se
> realizaron pruebas en Android, iOS, Meta Quest ni navegador real durante esta validación.

---

## 1. Diagnóstico del escenario `e02`

`e02` se genera con `ScenarioGenerator` a partir de los datos procesados de `geodata/` (sin
modificar). El benchmark fija `e02` (`Punto 2 - Hidratacion`) y el diagnóstico de objetos se
realiza sobre los nodos generados en ejecución mediante `ObjectTestDiagnostics.diagnose()` y
`get_selection_summary()`.

### 1.1 Grupos visuales repetidos diagnosticados

| Grupo en `ScenarioGenerator` | Contenido | Mallas / instancias | Sombras | Colisiones / scripts / interactables | Decisión |
| :--- | :--- | :--- | :---: | :---: | :--- |
| `VegetacionYRocas` | 10 árboles (3 `MeshInstance3D` cada uno: tronco y dos copas) + 8 rocas (1 `MeshInstance3D` cada una) = **18 props** | **38 `MeshInstance3D`** (30 de árboles + 8 de rocas) | 38/38 con `cast_shadow` activo | 0 / 0 / 0 | **Seleccionado para `OBJECT_TEST`**; se oculta solo el nodo raíz (`visible=false`) y se restaura su valor original |
| `ArbustosMultiMesh` | `MultiMeshInstance3D` con 16 instancias | 1 nodo `MultiMeshInstance3D` / 16 instancias | — | 0 / 0 / 0 | Diagnosticado y **descartado** (material/malla compartida instanciada, menor coste individual) |
| `MontanasEstilizadas` | 6 `MeshInstance3D` de fondo | 6 mallas | — | 0 / 0 / 0 | Diagnosticado y **descartado** (elemento de paisaje de fondo, no grupo repetido de props) |

Materiales detectados en `VegetacionYRocas`: **4** (`Mat_Trunk`, `Mat_Leaves1`, `Mat_Leaves2`,
`Mat_Rock`; en el diagnóstico en ejecución se etiquetan como `StandardMaterial3D` con sus colores
de albedo y rugosidad). Recursos de malla: 3 `CylinderMesh` repetidos 10 veces cada uno (72
triángulos por malla según `get_faces()`) y 1 `SphereMesh` repetido 8 veces (48 triángulos).

El grupo no contiene colisiones, scripts ni nodos en el grupo `interactables`; ocultar su nodo
raíz no altera lógica, colisiones, terreno, carretera, estación ni objetos interactivos. Los
`WorldItem` de `e02` y los nodos de colisión del escenario se verificaron antes/después en la
prueba automática (236/236 PASS).

### 1.2 Resto de la escena relevante para el render

- Terreno procedural (`TerrenoProceduralProvisional`), carretera GPX (`CarreteraGPX`), estación
  `Estacion_e02`, cielo procedural, iluminación, HUD 2D y overlay experimental permanecen
  visibles en todas las condiciones ejecutables.
- El benchmark se ejecuta con jugador estático y sin entrada; no se generan objetos nuevos durante
  las réplicas.

---

## 2. Diagnóstico de `PIXEL_TEST` en Compatibility

### 2.1 `scaling_3d_scale` no reduce el buffer 3D en Compatibility

Se comprobó que `Viewport.scaling_3d_scale = 0.5` no reduce la salida 3D efectiva en el
renderizador `Compatibility` (la documentación oficial de Godot no lo soporta para este
renderizador y la prueba nativa con salida `1280×720` produjo el mismo buffer de salida). Por
tanto no se usa esa propiedad para declarar una reducción que no ocurre.

### 2.2 Alternativa real implementada y verificada

`PixelTestRenderer` crea un `SubViewport` de tamaño interno
`round(viewport * 0.5)` (`640×360` para `1280×720`), con `own_world_3d = false` para compartir el
mismo `World3D` de la escena, una `Camera3D` espejo que copia la transformada/proyección de la
cámara original y un `TextureRect` a pantalla completa con filtro bilineal. El HUD 2D se dibuja
en el viewport raíz a resolución completa (no es un truco CSS ni cambia la ventana del
navegador).

**Hallazgo durante la validación nativa:** tras crear el `SubViewport` y desactivar
`window_camera.current`, Godot promovió automáticamente `XRCamera3D` como cámara actual del
viewport raíz y la escena 3D se renderizó **dos veces** (viewport raíz a resolución completa +
`SubViewport` a media resolución): la sonda mostró draw calls ~460 y primitivas ~32 000 frente a
~252 y ~18 000 de `BASELINE`. Se corrigió fijando `Viewport.disable_3d = true` en el viewport
raíz mientras `PIXEL_TEST` está activo, con restauración del valor original al desactivarlo.
La verificación exige ahora también `disable_3d == true` en raíz, además de tamaño de textura
real reducido, cámara espejo activa y cámara principal inactiva.

### 2.3 Evidencia local de verificación (OpenGL nativo, 1280×720)

Con el renderizador `Compatibility`/OpenGL en Windows y el viewport raíz en `1280×720`:

- `BASELINE`: `method=root_viewport_compatibility`, `internal=1280x720`, render 3D raíz normal.
- `PIXEL_TEST`: `method=subviewport_3d_half_res_bilinear`, `internal=640x360`,
  `effective_scale=0.5`, `pixel_reduction_verified=true`, tamaño real de textura del
  `SubViewport` `640×360`; render info del viewport raíz durante la condición: **0 draw calls y 0
  primitivas**; `SubViewport`: 4 612 primitivas visibles; viewport raíz con `disable_3d=true` y
  `XRCamera3D` promovida pero sin render 3D.
- La prueba automática simula un fallo forzando el `SubViewport` a tamaño `1280×720`: la
  verificación devuelve `ok=false`, `pixel_reduction_verified=false`, el inicio se bloquea con
  `pixel_test_no_verificado…` y al reseleccionar `PIXEL_TEST` se recupera la verificación.
- La prueba también comprueba que `disable_3d` vuelve a `false` y la cámara principal vuelve a
  estar activa en `OBJECT_TEST`/`BASELINE`.

---

## 3. Diagnóstico de `OBJECT_TEST`

- **Candidato seleccionado:** `ScenarioGenerator/VegetacionYRocas` (18 props, 38 mallas, 4
  materiales, 38 con sombras, 0 colisiones/scripts/interactables).
- **Operación:** `target.visible = false` sobre el nodo raíz; no se modifican hijos, materiales,
  colisiones ni otros grupos.
- **Restauración:** se guarda `previous_visible` y se restaura en `_restore_condition_render()`
  (cambio de condición, finalización, cancelación o cierre); las pruebas verifican que
  `ArbustosMultiMesh`, `MontanasEstilizadas`, `CarreteraGPX`, `TerrenoProceduralProvisional`,
  `WorldItem` y `CollisionShape3D` permanecen intactos.
- **Contabilización antes/después:** en la sonda nativa local (sección 5), `BASELINE` registró una
  media de ~251.9 draw calls y ~18 339 primitivas por muestra, y `OBJECT_TEST` ~203.9 draw calls y
  ~15 149 primitivas (≈ −48 draw calls, −19.1 %; ≈ −3 190 primitivas, −17.4 %). Son valores de
  una réplica corta de diagnóstico; la cuantificación académica requiere el protocolo completo.

---

## 4. Línea base y resultados de verificación local

### 4.1 Sonda nativa OpenGL (verificación técnica, no académica)

Condiciones de la sonda: Windows nativo, `--rendering-driver opengl3 --resolution 1280x720`,
`apply_test_timing(0.2, 0.8, 1, 0.05, 0.1)` (calentamiento 0,2 s, 1 réplica de 0,8 s, pausa
0,05 s, muestreo 0,1 s), una réplica por condición, en la misma sesión local. Los valores de
`process_ms`/`physics_ms` de esta sonda no son estables porque el monitor de proceso de Godot aún
refleja la carga inicial (shaders/carga de escena) al ser una réplica tan corta; se incluyen solo
para comprobar que los campos se registran.

| Condición | Validez | Duración real (s) | Frames | FPS efectivos | Frame ms medio | Frame ms p95 | Draw calls (media) | Primitivas (media) | Objetos (media) | Memoria MB | Interno / método |
| :--- | :---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | :--- |
| `BASELINE` | 1 | 0.800223 | 195 | 243.682 | 4.1037 | 6.378 | 251.875 | 18 339.0 | 1 571.5 | 75.384 | `1280×720` / `root_viewport_compatibility` |
| `PIXEL_TEST` | 1 | 0.802934 | 188 | 234.141 | 4.2709 | 6.827 | 252.875 | 18 377.75 | 1 590.875 | 75.499 | `640×360` / `subviewport_3d_half_res_bilinear` (verificada) |
| `OBJECT_TEST` | 1 | 0.806106 | 187 | 231.979 | 4.3107 | 7.791 | 203.875 | 15 149.25 | 1 560.625 | 75.564 | `1280×720` / `root_viewport_compatibility_object_test` |

Lectura correcta de esta sonda:

- **No es una comparación de FPS concluyente**: las réplicas duran < 1 s, el calentamiento es de
  0,2 s y la variación entre 232–244 FPS está dentro del ruido de arranque; no debe reportarse
  como mejora o empeoramiento de rendimiento.
- **`PIXEL_TEST`** conserva el mismo orden de draw calls y primitivas que `BASELINE` (la geometría
  es la misma) pero reduce el buffer 3D real a `640×360`; el render 3D duplicado del viewport
  raíz quedó eliminado (render info raíz: 0/0). El efecto de ahorro de llenado debe medirse con
  réplicas completas y en el dispositivo objetivo.
- **`OBJECT_TEST`** reduce draw calls y primitivas de forma coherente con ocultar 38 mallas
  visuales (incluidas sus sombras); el efecto en FPS también requiere réplicas completas.

### 4.2 Pruebas automatizadas reales

| Verificación | Resultado real |
| :--- | :--- |
| `tests/test_performance_benchmark.gd` (headless, línea base / OPT_1 / OPT_2) | 236/236 · 272/272 · 278/278 PASS, 0 FAIL, salida 0 |
| `tests/test_fase1_godot.gd` | 24/24 PASS |
| `tests/test_fisica_hotfix11.gd` | 24/24 PASS |
| `tests/test_fase3_inventario.gd` | 110/110 PASS |
| `tests/test_fase3_supervivencia.gd` | 58/58 PASS |
| `tests/test_fase3_integracion.gd` | 182/182 PASS |
| `tests/test_analyze_performance.py` | 13/13 OK |
| `tests/test_process_gpx.py` | 4/4 OK |
| Importación headless `--import --quit` | Sin errores; solo avisos preexistentes de UID duplicado `docs/`–`build/web/` |
| `git diff --name-only -- docs geodata` | `geodata/` vacío (sin cambios); `docs/` solo con los artefactos publicados `baseline/`, `opt1/`, `opt2/` y manifiestos (raíz `docs/index.*` intacta) |

### 4.3 Commits, línea base y build local

- **Commit de instrumentación/línea base:** `fdf75b5cc5dc5748690b5a553ace219780d5624c`
  (línea base sin optimizaciones, publicada en `3d6f80cb8ba9837ab86324a8411d337dba1c3d0e`); el
  build Web BASELINE registra ese hash. El análisis académico debe citar el hash completo del
  commit de cada build (no solo el nombre de la rama).
- **Commits de optimización:**
  - `OPT_1`: `ceb4ecf1e487c353e6a33386d16def7ff4f00ca4` (`perf(render): batch repeated vegetation
    and rocks with MultiMesh`), metadatos de build en
    `f09b8ba8725b9304c756254d07c3964092af9a12` (`built_at=2026-12-28T02:22:41Z`).
  - `OPT_2`: `8075a2aaedd8329baca671b079016bea54bfadd9` (`perf(render): optimize secondary object
    shadow casting`), metadatos de build en
    `582b4ace247fb08f5df15991a8193993852520e5` (`built_at=2026-12-28T02:25:18Z`).
  - Publicación de artefactos: `5d917a57014632cf7fda8f67b52496471979dfd8`
    (`chore(deploy): publish GTA S8 OPT_1 and OPT_2 Web builds`).
- **Archivo de build:** `recursos/config/gta_s8_build_info.json` guarda `commit`, `branch`,
  `profile`, `note` y fecha UTC del build para que el CSV exportado en Web registre el hash y el
  perfil reales; en nativo el benchmark consulta `git` en caliente y también puede usar el JSON
  como respaldo.
- **Builds Web Debug:** se exportan con el preset `Web` monohilo a `build/gta-s8-baseline/`
  (histórico), `build/gta-s8-opt1/` y `build/gta-s8-opt2/` (carpetas ignoradas por Git) y se
  publican en `docs/baseline/`, `docs/opt1/` y `docs/opt2/` con manifiestos `manifest.json`; la
  página raíz `docs/index.*` de la línea base permanece intacta y funcional. URLs verificadas
  (HTTP 200 y SHA-256 remoto de `index.pck` igual al local): raíz, `baseline/`, `opt1/`, `opt2/`.

### 4.4 Implementación y verificación de `OPT_1` y `OPT_2`

#### `OPT_1` — MultiMesh para `VegetacionYRocas`

- **Qué cambia:** las 38 `MeshInstance3D` de los 18 props (10 árboles × 3 partes: `Tronco`,
  `CopaBase`, `CopaAlta`; 8 rocas × 1 parte: `Roca`) se generan como 4 nodos
  `MultiMeshInstance3D` bajo `VegetacionYRocas`: `MultiMesh_Tronco` (10 instancias),
  `MultiMesh_CopaBase` (10), `MultiMesh_CopaAlta` (10), `MultiMesh_Roca` (8). Se comparten las
  mallas, materiales y transformadas originales; no se eliminan props lógicos ni colisiones,
  scripts o interactables (el grupo no tenía ninguno).
- **AABB y culling:** cada lote fija `MultiMesh.custom_aabb` explícita a la unión exacta de los
  vértices de su malla transformados por cada instancia, finita y no vacía, para que el frustum
  culling del motor no recorte el lote. `ObjectTestDiagnostics.verify_optimization_state()`
  comprueba los 4 lotes, 38 instancias, 18 props, 10/8 árboles/rocas, 4 materiales, ausencia de
  `MeshInstance3D`, AABB válida y coincidente con la unión transformada real.
- **Equivalencia con `BASELINE`:** sonda no-headless con render OpenGL (`opengl3`,
  `640×360`) comparando los 38 registros de malla/transformada/sombra de la línea base y `OPT_1`:
  descriptores de malla idénticos, diferencia máxima de transformada `0.0`, `cast_shadow`
  idéntico, 0 discrepancias. (En headless el `MultiMesh.buffer` puede venir vacío y
  `get_instance_transform()` devolver identidad; la verificación usa la copia lógica
  `gta_instance_transforms` solo en ese caso, mientras que la sonda con render confirmó el buffer
  real.)
- **Metadatos:** `gta_generation_mode="multimesh"`, `gta_prop_count=18`,
  `gta_tree_count=10`, `gta_rock_count=8`, `gta_logical_mesh_count=38`,
  `gta_multimesh_batch_count=4`, `gta_shadow_disabled_parts=[]`; cada lote guarda `gta_part`,
  `gta_prop_type`, `gta_instance_count` y `gta_instance_transforms`.
- **Configuración efectiva:** 38 mallas lógicas en 4 lotes; sombras 38/38 mallas activas (4/0
  lotes); `DirectionalLight3D` sin cambios (`shadow_enabled=true`, `light_energy=1.15`).

#### `OPT_2` — Sombras selectivas sobre `OPT_1`

- **Qué cambia:** se añade `SHADOW_DISABLED_PARTS: Array[String] = ["CopaAlta", "Roca"]` en
  `scripts/procedural/scenario_generator.gd`. Al crear los lotes MultiMesh,
  `MultiMesh_CopaAlta` (10 instancias) y `MultiMesh_Roca` (8) reciben
  `cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF`; `MultiMesh_Tronco` (10) y
  `MultiMesh_CopaBase` (10) conservan `SHADOW_CASTING_SETTING_ON`. No se cambia
  `DirectionalLight3D` (`shadow_enabled`, energía, ángulo, distancia), ni la resolución,
  física, jugador, inventario o supervivencia, ni la geometría/transformadas de `OPT_1`.
- **Razón de la selección:** se conservan las sombras del tronco y de la copa inferior (base del
  árbol) por su aporte a la profundidad y al contacto con el suelo; se desactivan las sombras de
  las copas superiores y de las rocas (18 mallas lógicas / 2 lotes), reduciendo el coste de la
  pasada de sombras sin eliminar todas las sombras de la vegetación. El efecto real en FPS debe
  medirse; no se afirma una mejora numérica sin mediciones.
- **Verificación estructural:** `verify_optimization_state(scene, "OPT_2")` exige 4 lotes, 38
  instancias, AABB correctas, 20 mallas con sombra / 18 sin sombra, 2 lotes con sombra / 2 sin
  sombra, estado exacto por lote (`Tronco`/`CopaBase` ON; `CopaAlta`/`Roca` OFF) y metadato
  `gta_shadow_disabled_parts=["CopaAlta","Roca"]`. Sonda no-headless contra `BASELINE`: los 38
  descriptores de malla y transformadas siguen siendo idénticos; exactamente 18 cambios de
  `cast_shadow` (`1 → 0`): 10 `CylinderMesh` (`CopaAlta`, 1.6 m de altura) y 8 `SphereMesh`
  (`Roca`); `OPT_1 → OPT_2` difiere exactamente en esas 18 sombras y en ninguna malla/transformada.
- **Separación de condiciones:** el build `OPT_2` compila `ACTIVE_BUILD_PROFILE="OPT_2"`; en el
  selector `BASELINE` no está disponible (`baseline_no_disponible_en_build_optimizado`) y `OPT_1`
  tampoco (`opt1_no_disponible_en_build_opt2`), por lo que no puede etiquetarse una escena con
  sombras `OPT_2` como `OPT_1` ni `BASELINE`. El CSV registra `build_profile=OPT_2` y
  `optimization_config` con `shadow_on_meshes=20;shadow_off_meshes=18;shadow_on_batches=2;shadow_off_batches=2;directional_light_shadow=true`.
- **Configuración efectiva:** 38 mallas lógicas en 4 lotes; sombras 20 mallas activas / 18
  desactivadas (2/2 lotes); `DirectionalLight3D` sin cambios.

---

## 5. Guía de perfilado con Godot (ejecución separada, no durante réplicas)

> Estas herramientas sirven para **diagnosticar** hotspots y decidir futuras optimizaciones
> (`OPT_1`, `OPT_2`). **No deben estar conectadas ni ejecutándose durante las réplicas
> definitivas**: añaden sobrecarga y alteran los tiempos. Hacerlas en una sesión aparte, con la
> misma escena/condición y sin guardar sus datos como mediciones académicas. La disponibilidad y
> los nombres exactos de paneles pueden variar según la versión/editor; en Godot 4.8 se accede a
> ellos desde el editor con el proyecto en ejecución (`F5` o `Debug > Run Project`).

### 5.1 Debugger → Monitors

1. Ejecutar el proyecto desde el editor (`F5`) en modo ventana/debug (no exportación Web).
2. Abrir el panel inferior **Debugger** y la pestaña **Monitors**.
3. Observar los monitores de interés durante la reproducción manual del benchmark (sin usarlos
   como medición): **Time > Process** y **Time > Physics Process** (ms), **Rendering > Total
   Draw Calls in Frame**, **Rendering > Total Primitives in Frame**, **Rendering > Total Objects
   in Frame**, **Memory > Static** (memoria estática) y **FPS**.
4. Comparar las gráficas al entrar en `e02` (pico de carga/generación), durante el reposo con
   jugador estático y al cambiar `BASELINE` ↔ `PIXEL_TEST` ↔ `OBJECT_TEST`. Recordar que
   `Process`/`Physics Process` del monitor no equivalen al frame real medido con reloj monotónico.
5. En Web no está disponible este Debugger del editor para builds exportados; para diagnóstico
   Web usar las herramientas del navegador (DevTools → Performance/Memory), siempre en una sesión
   separada de la medición.

### 5.2 Debugger → Profiler (CPU) y Visual Profiler (si está disponible)

1. Con el proyecto en ejecución desde el editor, abrir **Debugger → Profiler** y pulsar
   **Start** para capturar unos segundos de la condición a diagnosticar (idealmente en `e02` con
   jugador estático y benchmark en `READY`/`WARMUP`, sin medir académicamente).
2. Revisar el árbol de funciones por **Self** y **Total**; ordenar por tiempo propio y buscar
   picos de scripts/funciones físicas.
3. Si la versión del editor incluye **Visual Profiler** (pestaña/panel de línea de tiempo de
   fotogramas; en algunas versiones de Godot 4 está integrado en el Debugger), inspeccionar
   frames individuales, duración de `_process`/`_physics_process`, render, física y picos
   periódicos. Si no aparece en la instalación, usar **Profiler** + **Monitors** y las mediciones
   CSV.
4. No ejecutar el Profiler con el protocolo de 5 × 30 s; si se necesita comparar antes/después de
   una optimización, repetir la misma sesión de perfilado por separado.

### 5.3 Hipótesis de coste a verificar (no medidas aún en esta línea base)

Lista de candidatos razonables para inspeccionar con el Profiler, sin afirmar que sean los cuellos
de botella reales hasta confirmarlo:

| Ámbito | Candidato | Por qué merece revisión |
| :--- | :--- | :--- |
| Física / scripts | `InteractionDetector._physics_process()` | Recorre `get_tree().get_nodes_in_group("interactables")` en cada tick de física (`60 Hz`); con jugador estático en `e02` la lista de interactables puede recorrerse sin cambios de objetivo |
| Física / scripts | `HybridPlayer._physics_process()` y `PlayerCondition` | Movimiento, colisiones, desgaste y descanso se procesan aunque el benchmark desactive locomoción; comprobar si las guardas evitan trabajo innecesario |
| Scripts / UI | `HudBasico._process()` | Actualiza la etiqueta de FPS con `Engine.get_frames_per_second()` cada fotograma; posible coste de UI/Texto |
| Scripts | `MainController._process()` | Comprueba movimiento/descanso y texto de debug cada frame |
| Render | `VegetacionYRocas` (38 mallas, 4 materiales, 38 sombras) | Draw calls y sombras repetidas; `OBJECT_TEST` mide su aporte real |
| Render | Llenado de píxeles en viewport raíz | `PIXEL_TEST` reduce el buffer 3D a la mitad; comprobar impacto en GPU/dispositivo con réplicas completas |
| Carga / arranque | `ScenarioGenerator` y compilación de shaders al cargar `e02` | Picos de `process_ms`/frames al inicio; el calentamiento de 30 s busca absorberlos, pero conviene perfilar la carga por separado |
| Render 2D | `BenchmarkOverlay` y `HudBasico` | El overlay se actualiza a 10 Hz/4 Hz; verificar que no domina el coste y que el HUD de medición mínimo no sesga la comparación |

No se ejecutó el Profiler durante esta fase ni se cerró ningún hotspot como conclusión; las
hipótesis anteriores son guía para la siguiente iteración de medición/diagnóstico.

---

## 6. Limitaciones y pendientes

| Ítem | Estado | Nota |
| :--- | :---: | :--- |
| Medición académica completa 5 × 30 s por condición | Pendiente (responsabilidad del estudiante) | La sonda de este documento es solo verificación técnica local |
| Navegador real de escritorio (Chrome/Edge/Firefox) con WebGL2 | Pendiente | Build Web local exportado; no se abrió navegador real en esta validación |
| Android / iOS físico | Pendiente | Sin dispositivo físico |
| WebXR inmersivo Meta Quest 2/3 | Pendiente | Sin visor físico; no se afirma nada sobre rendimiento XR |
| Perfilado Godot (Debugger/Profiler) por condición | Pendiente | Guía en sección 5; no ejecutado durante réplicas |
| Implementación de `OPT_1` / `OPT_2` | Implementadas y verificadas estructuralmente | 4 lotes MultiMesh; sombras selectivas `CopaAlta`/`Roca` OFF; sin cambios de iluminación global/resolución/física/jugador |
| Medición de FPS `BASELINE` vs `OPT_1` vs `OPT_2` | Pendiente (manual) | Requiere protocolo 5 × 30 s por build/condición; el informe técnico no declara mejoras numéricas |
| Publicación en `docs/` / push | Realizado en la rama `feature/gta-s8-performance` | `docs/baseline/`, `docs/opt1/`, `docs/opt2/` con manifiestos; sin merge ni force push; página raíz intacta |
| Sensor térmico / alimentación automática nativa | No disponible | Estado térmico declarado por operador; alimentación manual o `N/A` |

### Criterios de cierre para la siguiente fase

1. Ejecutar el protocolo completo (5 réplicas de 30 s por condición) en cada dispositivo/plataforma
   que se vaya a reportar, con el mismo build y condiciones controladas; conservar los CSV
   originales.
2. Analizar cada archivo con `tools/analyze_performance.py` y reportar `n`, medias, desviación
   estándar muestral, IC 95 %, comparaciones Welch y variaciones; incluir `excluidos.csv` cuando
   existan réplicas inválidas o sintéticas.
3. No mezclar versiones (`v0.2.1` vs `0.3.0-dev`), dispositivos, navegadores o resoluciones no
   documentadas; etiquetar cualquier medición exploratoria como tal.
4. Conservar la línea base publicada (`docs/baseline/`, commit `fdf75b5…`) y comparar cada build
   (`OPT_1` en `docs/opt1/`, commit `ceb4ecf…`; `OPT_2` en `docs/opt2/`, commit `8075a2a…`)
   contra ella usando el mismo protocolo, resolución y dispositivo; verificar en cada CSV
   `build_profile` y `optimization_config` antes de aceptar una ejecución.
