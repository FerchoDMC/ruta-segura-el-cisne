# 17 — Informe técnico: optimizaciones acumulativas OPT_1 y OPT_2

**Fecha:** 2026-12-28  
**Rama:** `feature/gta-s8-performance`  
**Motor:** Godot `4.8.stable.official.6b1d9928d`, renderizador `Compatibility`, exportación Web Debug monohilo (`thread_support=false`, `extensions_support=false`)  
**Alcance:** implementación, verificación estructural/pruebas y publicación de tres builds independientes (`BASELINE`, `OPT_1`, `OPT_2`). **No incluye mediciones académicas de FPS**: esas mediciones debe ejecutarlas manualmente Fernando Castillo con el protocolo de `14_gta_s8_protocolo.md`. Este informe no declara mejoras numéricas de rendimiento.

---

## 1. Resultado resumido

| Condición | Build / commit de origen | `VegetacionYRocas` | Sombras | Dirección de luz global |
| :--- | :--- | :--- | :--- | :--- |
| `BASELINE` | `fdf75b5cc5dc5748690b5a553ace219780d5624c` (publicado en `3d6f80cb8ba9837ab86324a8411d337dba1c3d0e`) | 38 `MeshInstance3D` (18 props: 10 árboles × 3 + 8 rocas × 1) | 38/38 con sombra | `shadow_enabled=true`, `light_energy=1.15` |
| `OPT_1` | `ceb4ecf1e487c353e6a33386d16def7ff4f00ca4` (metadatos build `f09b8ba8725b9304c756254d07c3964092af9a12`) | 4 `MultiMeshInstance3D` / 38 instancias (`Tronco` 10, `CopaBase` 10, `CopaAlta` 10, `Roca` 8) | 38/38 mallas lógicas activas (4/0 lotes) | Sin cambios |
| `OPT_2` | `8075a2aaedd8329baca671b079016bea54bfadd9` (metadatos build `582b4ace247fb08f5df15991a8193993852520e5`) | Igual que `OPT_1` (4 lotes / 38 instancias) | 20/18 mallas lógicas activas/desactivadas (2/2 lotes): `CopaAlta` (10) y `Roca` (8) con `cast_shadow=OFF`; `Tronco` (10) y `CopaBase` (10) ON | Sin cambios |

- `OPT_1` agrupa por geometría/material sin alterar mallas, materiales, transformadas, apariencia ni lógica de juego.
- `OPT_2` es acumulativa sobre `OPT_1` y solo desactiva la proyección de sombra de las partes seleccionadas `CopaAlta` y `Roca`.
- Cada build compila su propio `ACTIVE_BUILD_PROFILE` y bloquea las condiciones de otros perfiles para impedir etiquetados incorrectos.
- Los builds Web Debug están publicados en GitHub Pages con manifiestos de commit/configuración efectiva.

---

## 2. Commits y trazabilidad

| Hito | Commit completo | Mensaje |
| :--- | :--- | :--- |
| Línea base publicada | `3d6f80cb8ba9837ab86324a8411d337dba1c3d0e` | `chore(deploy): publish GTA S8 experimental baseline` |
| Línea base (commit de código registrado en `build_info`) | `fdf75b5cc5dc5748690b5a553ace219780d5624c` | Instrumentación, pruebas y documentación base 14–16 |
| `OPT_1` código | `ceb4ecf1e487c353e6a33386d16def7ff4f00ca4` | `perf(render): batch repeated vegetation and rocks with MultiMesh` |
| `OPT_1` metadatos Web | `f09b8ba8725b9304c756254d07c3964092af9a12` | `chore(performance): registrar commit de OPT_1 en metadatos Web` |
| `OPT_2` código | `8075a2aaedd8329baca671b079016bea54bfadd9` | `perf(render): optimize secondary object shadow casting` |
| `OPT_2` metadatos Web | `582b4ace247fb08f5df15991a8193993852520e5` | `chore(performance): registrar commit de OPT_2 en metadatos Web` |
| Publicación builds | `5d917a57014632cf7fda8f67b52496471979dfd8` | `chore(deploy): publish GTA S8 OPT_1 and OPT_2 Web builds` |

Convención de metadatos: el commit de código de cada optimización lleva el hash del commit en
`recursos/config/gta_s8_build_info.json`; un commit posterior solo actualiza ese JSON y la fecha
`built_at`, y desde ese commit se exporta el build Web. Por eso el `commit` que registra el build
es el del código de optimización y el build se exporta desde el commit de metadatos (el único
cambio adicional es el JSON). El hash de cada `index.pck` se verificó en el binario exportado.

Rama remota: `origin/feature/gta-s8-performance`; no se modificaron `main`, `master` ni
`geodata/`.

---

## 3. Archivos modificados

### `OPT_1` (commit `ceb4ecf…`)

| Archivo | Cambio |
| :--- | :--- |
| `scripts/procedural/scenario_generator.gd` | Generación de `VegetacionYRocas` en modo MultiMesh (4 lotes) con mallas/materiales/transformadas originales, `custom_aabb` explícita y metadatos de diagnóstico |
| `scripts/performance/performance_benchmark.gd` | Perfil compilado `ACTIVE_BUILD_PROFILE=OPT_1`, disponibilidad por perfil, configuración efectiva y columnas CSV |
| `scripts/performance/object_test_diagnostics.gd` | Diagnóstico/verificación de 4 lotes, 38 instancias, props, AABB, sombras y lectura de instancias compatible con headless |
| `scripts/performance/benchmark_csv.gd` | Columnas de configuración efectiva (`build_profile`, `optimization_config`, `vegetation_render_mode`, `scene_*`, `shadow_*`, `directional_light_shadow_enabled`) |
| `scripts/performance/benchmark_metadata.gd` | Lectura opcional de `profile` en `gta_s8_build_info.json` |
| `scripts/performance/benchmark_overlay.gd` | Textos/estado del selector adaptados al perfil compilado |
| `tests/test_performance_benchmark.gd` | Pruebas conscientes del perfil, estructura MultiMesh, AABB, sombras y CSV; 272 PASS tras OPT_1 |
| `recursos/config/gta_s8_build_info.json` | Perfil/commit/nota del build `OPT_1` |
| `.gitignore` | Ignora `build/gta-s8-opt1/*` y `build/gta-s8-opt2/*` |

### `OPT_2` (commit `8075a2a…`)

| Archivo | Cambio |
| :--- | :--- |
| `scripts/procedural/scenario_generator.gd` | `SHADOW_DISABLED_PARTS = ["CopaAlta", "Roca"]`, `cast_shadow = OFF` en esos lotes, metadato `gta_shadow_disabled_parts` |
| `scripts/performance/object_test_diagnostics.gd` | Verificación de sombras exacta por perfil/parte (OPT_2: 20/18 mallas, 2/2 lotes; OPT_1: 38/0, 4/0) |
| `scripts/performance/performance_benchmark.gd` | Perfil compilado `ACTIVE_BUILD_PROFILE=OPT_2`; `BASELINE` y `OPT_1` no disponibles (`baseline_no_disponible_en_build_optimizado`, `opt1_no_disponible_en_build_opt2`) |
| `tests/test_performance_benchmark.gd` | Expectativas por perfil para selector, estructura, sombras, `OBJECT_TEST`, CSV y restauración; 278 PASS tras OPT_2 |
| `recursos/config/gta_s8_build_info.json` | Perfil/commit/nota del build `OPT_2` (y actualización posterior en `582b4ac…`) |

### Documentación y publicación

- `documentacion/14_gta_s8_protocolo.md`, `15_gta_s8_instrumentacion.md`, `16_gta_s8_diagnostico.md`: actualizados para las tres condiciones, builds separados, columnas CSV, verificación y publicación.
- `documentacion/17_informe_tecnico_opt1_opt2.md`: este informe.
- `docs/baseline/`, `docs/opt1/`, `docs/opt2/`: artefactos Web Debug publicados + `manifest.json` por build.
- `docs/index.*` raíz: **sin cambios** (línea base publicada intacta).

No se modificaron `geodata/`, física, jugador, inventario, supervivencia, resolución ni `DirectionalLight3D` (`escenas/main.tscn` sin cambios).

---

## 4. Decisiones técnicas y parámetros exactos

### 4.1 `OPT_1`: MultiMesh

- 4 lotes bajo `ScenarioGenerator/VegetacionYRocas`:
  - `MultiMesh_Tronco`: malla `CylinderMesh` del tronco (`Mat_Trunk`), 10 instancias.
  - `MultiMesh_CopaBase`: malla `CylinderMesh` de copa inferior (`Mat_Leaves1`), 10 instancias.
  - `MultiMesh_CopaAlta`: malla `CylinderMesh` de copa superior (`Mat_Leaves2`), 10 instancias.
  - `MultiMesh_Roca`: malla `SphereMesh` de roca (`Mat_Rock`), 8 instancias.
- Cada lote comparte la malla/material originales y conserva exactamente la transformada mundial
  de cada prop (incluidas traslaciones locales `Tronco y=0.8`, `CopaBase y=2.3`, `CopaAlta y=3.4`,
  `Roca` con su `basis`/posición originales).
- `MultiMesh.custom_aabb` se fija a la unión exacta de las cajas transformadas de todas las
  instancias del lote (no se deja la AABB por defecto) para garantizar visibilidad/culling correctos.
- Se mantienen los 18 props lógicos y no se eliminan objetos de juego; el grupo no tenía
  colisiones, scripts ni interactables.
- Metadatos en `VegetacionYRocas`: `gta_generation_mode="multimesh"`, `gta_prop_count=18`,
  `gta_tree_count=10`, `gta_rock_count=8`, `gta_logical_mesh_count=38`,
  `gta_multimesh_batch_count=4`, `gta_shadow_disabled_parts=[]`. Cada lote guarda `gta_part`,
  `gta_prop_type`, `gta_instance_count` y `gta_instance_transforms` (copia lógica usada por el
  diagnóstico solo si el buffer `MultiMesh` viene vacío en headless).
- `OBJECT_TEST` sigue ocultando solo el nodo raíz `VegetacionYRocas` y restaurando su
  `visible` original; sigue reportando 18 props / 38 mallas lógicas / 10 árboles / 8 rocas /
  4 materiales.

### 4.2 `OPT_2`: sombras selectivas

- Parámetro exacto añadido en `scripts/procedural/scenario_generator.gd`:
  ```gdscript
  const SHADOW_DISABLED_PARTS: Array[String] = ["CopaAlta", "Roca"]
  ```
- Al crear cada `MultiMeshInstance3D`:
  - `CopaAlta` y `Roca`: `cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF`.
  - `Tronco` y `CopaBase`: `cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON`.
- Criterio: conservar las sombras del tronco y la copa base (contacto/profundidad del árbol) y
  desactivar solo copas altas y rocas. No se toca `DirectionalLight3D` (`shadow_enabled = true`,
  `light_energy = 1.15`, transformada) ni ninguna propiedad global de iluminación.
- Efecto efectivo: 20 mallas lógicas con sombra / 18 sin sombra; 2 lotes con sombra / 2 sin
  sombra. `optimization_config` resultante:
  `profile=OPT_2;vegetation=multimesh;batches=4;instances=38;logical_meshes=38;shadow_on_meshes=20;shadow_off_meshes=18;shadow_on_batches=2;shadow_off_batches=2;directional_light_shadow=true`.
- No se modifican resolución, escala de render, física, jugador, inventario ni supervivencia.

---

## 5. Verificación realizada

### 5.1 Pruebas automatizadas (headless, Godot 4.8)

Ejecutadas con `--headless --path . --script res://tests/<suite>.gd`:

| Suite | BASELINE (previo) | Tras `OPT_1` | Tras `OPT_2` |
| :--- | ---: | ---: | ---: |
| `test_fase1_godot.gd` | 24 PASS | 24 PASS | 24 PASS |
| `test_fisica_hotfix11.gd` | 24 PASS | 24 PASS | 24 PASS |
| `test_fase3_inventario.gd` | 110 PASS | 110 PASS | 110 PASS |
| `test_fase3_supervivencia.gd` | 58 PASS | 58 PASS | 58 PASS |
| `test_fase3_integracion.gd` | 182 PASS | 182 PASS | 182 PASS |
| `test_performance_benchmark.gd` | 236 PASS | 272 PASS | 278 PASS |

Todas: **0 FAIL, 0 SCRIPT ERROR/ERROR** en la ejecución final. Python:

- `py -m unittest tests.test_analyze_performance -v`: **13/13 OK**.
- `py -m unittest tests.test_process_gpx -v`: **4/4 OK**.

Las pruebas cubren movimiento, física, inventario/peso, supervivencia (hidratación/energía/
fatiga), interacciones, portal/teleport, generación de escenarios, controles PC/táctiles/XR
existentes, instrumentación/CSV y el estado estructural de `OPT_1`/`OPT_2` (4 lotes, conteos
10/10/10/8, mallas compartidas, AABB explícitas válidas frente a unión de vértices transformados,
ausencia de `MeshInstance3D`, sombras ON/OFF exactas por lote y perfil, `DirectionalLight3D`
intacto, selector y bloqueo de condiciones de otros perfiles).

### 5.2 Sondas de equivalencia y estado real (no-headless, `opengl3`, `640×360`)

- `BASELINE` vs `OPT_1` (38 registros de malla/transformada/sombra): descriptores de malla
  idénticos, diferencia máxima de transformada `0.0`, `cast_shadow` idéntico, 0 discrepancias.
- `BASELINE` vs `OPT_2`: los 38 registros de geometría/transformada siguen siendo idénticos
  (conjunto de claves igual); exactamente **18 cambios de `cast_shadow` (`1 → 0`)**: 10
  `CylinderMesh` correspondientes a `CopaAlta` (altura 1.6, radio superior 0.02, radio inferior
  0.85, 6 segmentos) y 8 `SphereMesh` correspondientes a `Roca` (radio 0.65, altura 0.95, 6
  segmentos). Ningún otro objeto cambia.
- `OPT_1` vs `OPT_2`: geometría/transformadas idénticas y exactamente 18 cambios de sombra.

Estas sondas son verificación técnica de estructura y estado, **no** mediciones de rendimiento.

### 5.3 Estado de builds y publicación

- `build/gta-s8-opt1/` y `build/gta-s8-opt2/` exportados con `--export-debug "Web" <ruta>/index.html`
  y copiados a `docs/opt1/` y `docs/opt2/`; `docs/baseline/` es copia exacta de la raíz `docs/index.*`.
- Cada `index.pck` contiene el JSON de build con `profile` y `commit` esperados:
  - `docs/baseline/index.pck`: sin `profile` (build previo a la columna), `commit=fdf75b5…`.
  - `docs/opt1/index.pck`: `profile=OPT_1`, `commit=ceb4ecf…`, SHA-256
    `3f84f04ed54462bfa1ec7935870506087d6399f2f250e74958e9f5b31b9e4324`.
  - `docs/opt2/index.pck`: `profile=OPT_2`, `commit=8075a2a…`, SHA-256
    `20e654bb2a1f5bb7982791b3acb2cc41e0c99597596ecf857d58596ac899b0ec`.
- Todos los `index.html` usan referencias relativas (`index.js`, `index.pck`, `index.wasm`,
  iconos, worklets); `manifest.json` incluye tamaños/SHA-256 de archivos y configuración efectiva.
- Verificación HTTPS (GitHub Pages): HTTP 200 para raíz, `baseline/`, `opt1/`, `opt2/` y sus
  `index.html`, `index.js`, `index.wasm`, `index.pck`, `manifest.json`; el SHA-256 del
  `index.pck` descargado por HTTPS coincide con el local en los cuatro casos. El primer intento
  inmediatamente tras el push devolvió 404 durante la propagación de Pages y pasó a 200 al
  reintentar.

### URLs publicadas

- Línea base (raíz, intacta): https://ferchodmc.github.io/ruta-segura-el-cisne/
- Línea base (copia explícita): https://ferchodmc.github.io/ruta-segura-el-cisne/baseline/
  - manifiesto: https://ferchodmc.github.io/ruta-segura-el-cisne/baseline/manifest.json
- `OPT_1`: https://ferchodmc.github.io/ruta-segura-el-cisne/opt1/
  - manifiesto: https://ferchodmc.github.io/ruta-segura-el-cisne/opt1/manifest.json
- `OPT_2`: https://ferchodmc.github.io/ruta-segura-el-cisne/opt2/
  - manifiesto: https://ferchodmc.github.io/ruta-segura-el-cisne/opt2/manifest.json

---

## 6. Instrucciones para las mediciones manuales

1. Usar el mismo equipo, navegador (o Godot nativo), resolución, escala de zoom y condiciones
   térmicas/alimentación para los tres builds. Confirmar en cada CSV `commit`, `build_profile` y
   `optimization_config` antes de aceptar la ejecución.
2. Abrir cada build publicado (o servir su carpeta local con `py -m http.server`):
   - BASELINE: raíz o `docs/baseline/index.html`; condición `BASELINE` (también `PIXEL_TEST` y
     `OBJECT_TEST` si se desea el diagnóstico base). Commit esperado en CSV Web:
     `fdf75b5cc5dc5748690b5a553ace219780d5624c`; sin `build_profile` en CSV (build anterior).
   - OPT_1: `docs/opt1/index.html`; condición `OPT_1` (verificar selector: `BASELINE` no
     disponible, `OPT_2` reservada). Commit esperado `ceb4ecf1e487c353e6a33386d16def7ff4f00ca4`,
     `build_profile=OPT_1`, `shadow_casting_meshes=38`, `shadow_disabled_meshes=0`.
   - OPT_2: `docs/opt2/index.html`; condición `OPT_2` (`BASELINE` y `OPT_1` no disponibles).
     Commit esperado `8075a2aaedd8329baca671b079016bea54bfadd9`, `build_profile=OPT_2`,
     `shadow_casting_meshes=20`, `shadow_disabled_meshes=18`, `shadow_casting_batches=2`,
     `shadow_disabled_batches=2`, `directional_light_shadow_enabled=true`.
3. En cada build pulsar **Benchmark** (F8), dejar calentamiento de 30 s, 5 réplicas de 30 s con
   pausas de 5 s, sin mover el ratón ni cambiar de foco. Descargar detalle y resumen CSV.
4. Recomendado: mismo orden/contrabalanceo por sesión y documentar en `pair_key` solo si se define
   un diseño emparejado explícito; de lo contrario dejarlo vacío.
5. Analizar los CSV con:
   ```powershell
   py tools/analyze_performance.py <run_id>_resumen.csv --output-dir resultados_gta_s8
   ```
   Reportar `n`, medias, sd, IC 95 %, comparaciones Welch y variaciones; no mezclar commits,
   dispositivos, navegadores o resoluciones.
6. Evaluar honestamente: si las diferencias de FPS no son estadísticamente significativas o son
   negativas en alguna plataforma, reportarlo tal cual. Es posible que en hardware muy modesto o
   en el backend Web el cuello de botella no sea el número de draw calls/sombras de estos 18 props
   (por ejemplo, el coste de `e02` puede estar dominado por terreno, shaders, HUD u otras pasadas);
   no se asume una mejora hasta medirla.

---

## 7. Limitaciones y riesgos conocidos

- **Sin mediciones de FPS todavía:** no hay evidencia cuantitativa de mejora de rendimiento para
  `OPT_1` ni `OPT_2`; solo verificación estructural/equivalencia y pruebas de regresión. Las
  cifras de la sonda base de `16_gta_s8_diagnostico.md` son de una réplica corta de diagnóstico y
  no comparan `OPT_1`/`OPT_2`.
- **Build BASELINE anterior a columnas de optimización:** su CSV no incluye
  `build_profile`/`optimization_config`/`shadow_*`; la configuración efectiva está documentada en
  `docs/baseline/manifest.json` y en este informe. No debe etiquetarse una escena optimizada como
  BASELINE.
- **Web Debug:** las compilaciones Debug tienen sobrecoste y monitores de render parcialmente
  `N/A`; los FPS absolutos no representan una build Release. No se validó en navegador real
  durante la fase automatizada; la verificación HTTPS fue de disponibilidad de artefactos, no de
  ejecución del motor en navegador.
- **Compatibilidad:** el código de MultiMesh/sombras usa solo APIs estándar de Godot 4
  (`MultiMeshInstance3D`, `MultiMesh`, `custom_aabb`, `cast_shadow`) compatibles con
  Compatibility/Web/Android; no se validó en dispositivo Android ni WebXR/Meta Quest físico.
- **Headless y MultiMesh:** en headless el buffer `MultiMesh` puede leerse vacío; las pruebas usan
  la copia lógica de transformadas para diagnóstico en ese caso, pero la sonda con render
  OpenGL confirmó que el buffer GPU real conserva las 38 transformadas exactas. Una validación
  visual en navegador/dispositivo sigue recomendada para confirmar apariencia y sombras.
- **Sombras selectivas:** `OPT_2` elimina la sombra de copas altas y rocas; es una decisión visual
  deliberada. Si en mediciones manuales se observa pérdida de calidad inaceptable, el parámetro
  `SHADOW_DISABLED_PARTS` permite revertir o ajustar partes, pero cualquier cambio debe
  documentarse como nueva condición/commit y no reutilizar el build `OPT_2` ya publicado.
- **Tamaño de publicación:** cada build Web Debug incluye ~32 MB de `index.wasm`; Git deduplica
  blobs idénticos entre builds, pero el repositorio y GitHub Pages tienen límites de tamaño;
  verificar antes de añadir más builds. No se eliminó ni sobrescribió ningún artefacto previo.
- **Importaciones de Godot:** al importar/exportar, Godot reescribe archivos `docs/*.import`
  rastreados; se revirtieron antes de los commits para no introducir ruido no relacionado.
