# 04 — Matriz de Requisitos y Trazabilidad (Fase 0 + Fase 1 + Hotfix 1.1 + Despliegue WebXR)

| ID | Requisito | Categoría | Estado | Evidencia / Artefacto |
| :--- | :--- | :--- | :--- | :--- |
| **REQ-01** | Diagnóstico completo del entorno sin alterar configuraciones globales | Entorno | **Cumplido** | [`00_diagnostico.md`](file:///C:/Users/ferch/Desktop/Simulacion/documentacion/00_diagnostico.md) |
| **REQ-02** | Procesador Python reproducible para GPX 1.1 | Geoespacial | **Cumplido** | [`tools/process_gpx.py`](file:///C:/Users/ferch/Desktop/Simulacion/tools/process_gpx.py) |
| **REQ-03** | Proyección métrica UTM 17S (`EPSG:32717`) y origen local Godot (`1 u = 1 m`) | Geoespacial | **Cumplido** | [`01_analisis_gpx.md`](file:///C:/Users/ferch/Desktop/Simulacion/documentacion/01_analisis_gpx.md) y JSONs |
| **REQ-04** | Detección de anomalías GPS y suavizado de elevación/pendiente | Geoespacial | **Cumplido** | `route.json` (`23` anomalías registradas), `elevation_profile.json` |
| **REQ-05** | Generación de los 4 JSON consumibles por Godot | Geoespacial | **Cumplido** | `geodata/processed/{route,waypoints,elevation_profile,segments}.json` |
| **REQ-06** | Pruebas unitarias del procesador geoespacial | Calidad | **Cumplido** | [`tests/test_process_gpx.py`](file:///C:/Users/ferch/Desktop/Simulacion/tests/test_process_gpx.py) (`4/4` OK) |
| **REQ-07** | Estructura modular de directorios sin backend inicial | Arquitectura | **Cumplido** | Carpetas creadas y documentadas en [`02_arquitectura.md`](file:///C:/Users/ferch/Desktop/Simulacion/documentacion/02_arquitectura.md) |
| **REQ-08** | Desacoplamiento simulación / renderizado / entrada y soporte futuro DEM | Arquitectura | **Cumplido** | [`player_condition.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/simulacion/player_condition.gd), [`route_repository.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/geoespacial/route_repository.gd) |
| **REQ-09** | Primera versión funcional: `e01` (`Descanso 1`), `e02` (`Punto 2`) y `TeleportPortal` (`lnk_01`) | Implementación | **Cumplido** | [`scenario_generator.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/procedural/scenario_generator.gd), [`teleport_portal.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/entorno/teleport_portal.gd) |
| **REQ-10** | Jugador híbrido, HUD 2D/3D e integración `WebXRInterface` | Implementación | **Cumplido** | [`hybrid_player.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/jugador/hybrid_player.gd), [`webxr_manager.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/xr/webxr_manager.gd), [`hud_basico.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/ui/hud_basico.gd) |
| **REQ-11** | Configuración separada de eventos (`events.json`) y 13 enlaces generados | Datos / Diseño | **Cumplido** | [`events.json`](file:///C:/Users/ferch/Desktop/Simulacion/geodata/config/events.json), [`scenarios.json`](file:///C:/Users/ferch/Desktop/Simulacion/geodata/processed/scenarios.json) |
| **REQ-12** | Pruebas automatizadas Fase 1 en Godot (`24/24`) y Python (`4/4`) | Validación | **Cumplido** | [`06_resultados_validacion.md`](file:///C:/Users/ferch/Desktop/Simulacion/documentacion/06_resultados_validacion.md), [`test_fase1_godot.gd`](file:///C:/Users/ferch/Desktop/Simulacion/tests/test_fase1_godot.gd) |
| **REQ-13** | Plantillas Godot `4.8.stable` y exportación Web monohilo (`docs/`) | Compilación | **Cumplido** | [`00_diagnostico.md`](file:///C:/Users/ferch/Desktop/Simulacion/documentacion/00_diagnostico.md), `export_presets.cfg`, `docs/index.html` + assets |
| **REQ-14** | Publicación remota GitHub Pages y prueba física en Meta Quest | Validación | **En progreso** | Push remoto completado (`0132a01` → `main`), GitHub Pages pendiente configuración manual, prueba Quest pendiente |

---

## Requisitos adicionales Fase 1 (Hotfix 1.1)

| ID | Requisito | Categoría | Estado | Evidencia |
| :--- | :--- | :--- | :--- | :--- |
| **HFX-01** | Corrección winding order mallas procedurales (normales +Y) | Física / Gráficos | **Cumplido** | `scenario_generator.gd:_add_quad` winding CW, normal.y = 0.990 verificado |
| **HFX-02** | `SafeSpawnResolver`: raycast vertical, validación normal ≥ 0.7, espera 2 physics_frame | Física / Spawn | **Cumplido** | [`safe_spawn_resolver.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/nucleo/safe_spawn_resolver.gd) |
| **HFX-03** | Corrección signo avance en `locomotion_controller.gd` (`+ f * clamped_input.y`) | Movimiento | **Cumplido** | `locomotion_controller.gd` línea de velocidad horizontal |
| **HFX-04** | Umbral caída relativo (`safe_spawn_pos.y - 12.0`) + recuperación controlada | Física / Seguridad | **Cumplido** | `hybrid_player.gd:173-180`, `fall_recovery_count` |
| **HFX-05** | Depuración física `F3`: posición, velocidad, is_on_floor, hit_point | Depuración | **Cumplido** | `main_controller.gd:122-135`, `HudBasico.tscn:DebugPhysicsLabel` |
| **HFX-06** | Suite pruebas físicas multiframe (300 frames reposo, 60 frames avance, portal, caída) | Validación | **Cumplido** | [`test_fisica_hotfix11.gd`](file:///C:/Users/ferch/Desktop/Simulacion/tests/test_fisica_hotfix11.gd) (`24/24` PASS) |

---

## Requisitos Fase 2.1 — Despliegue WebXR GPE S8

| ID | Requisito | Categoría | Estado | Evidencia |
| :--- | :--- | :--- | :--- | :--- |
| **DEP-01** | Auditoría previa: sin secretos, credenciales, datos personales, rutas absolutas | Seguridad | **Cumplido** | Revisión manual, `.gitignore` correcto, `export_presets.cfg` excluye `geodata/raw/*` |
| **DEP-02** | Exportación Debug monohilo (Compatibility, thread_support=false, extensions_support=false) | Compilación | **Cumplido** | `build/web/` generado con `--export-debug`, copiado a `docs/` |
| **DEP-03** | Archivo `docs/.nojekyll` presente | Configuración | **Cumplido** | `docs/.nojekyll` creado |
| **DEP-04** | JSONs geoespaciales (5) + events.json incluidos en `.pck` | Datos | **Cumplido** | Log exportación: `geodata/config/events.json`, `geodata/processed/*.json` |
| **DEP-05** | Repositorio remoto configurado y código publicado en `main` | Despliegue | **Cumplido** | `origin` → `https://github.com/FerchoDMC/ruta-segura-el-cisne.git`, push `main` completado |
| **DEP-06** | GitHub Pages configurado: Source=main, Folder=/docs, HTTPS habilitado | Despliegue | **Pendiente** | Requiere configuración manual en Settings → Pages |
| **DEP-07** | URL pública HTTPS responde 200 OK y sirve todos los artefactos | Validación | **Pendiente** | Espera configuración Pages |
| **DEP-08** | Validación interactiva navegador: WASM, WebGL, e01, movimiento, colisiones, portal, FPS, WebXR | Validación | **Pendiente** | Requiere prueba manual (ver `09_despliegue_webxr.md` Sección 3) |
| **DEP-09** | Prueba física Meta Quest: botón RV habilitado, sesión inmersiva, HUD 3D, joysticks | Validación | **Pendiente** | Requiere dispositivo real y URL HTTPS |
| **DEP-10** | Tabla de mediciones físicas completada (PC, Móvil, Quest) | Validación | **Pendiente** | Plantilla en `09_despliegue_webxr.md` Sección 6 |
| **DEP-11** | Procedimiento republicación rápida documentado y medido | Operaciones | **Cumplido** | `09_despliegue_webxr.md` Sección 7, `README.md` Sección "Procedimiento < 5 min" |
| **DEP-12** | Documentación de despliegue creada (`09_despliegue_webxr.md`) | Documentación | **Cumplido** | [`09_despliegue_webxr.md`](file:///C:/Users/ferch/Desktop/Simulacion/documentacion/09_despliegue_webxr.md) |

---

## Evidencias de ejecución real (2026-12-18)

| Suite | Comando | Código salida | Resultado |
| :--- | :--- | :---: | :--- |
| **Python unitario** | `py -m unittest discover -s tests -v` | `0` | `4/4` OK |
| **Fase 1 Godot** | `Godot --headless --script res://tests/test_fase1_godot.gd` | `0` | `24/24` `[PASS]`, `fallos = 0` |
| **Hotfix 1.1 Física** | `Godot --headless --script res://tests/test_fisica_hotfix11.gd` | `0` | `24/24` `[PASS]`, `fallos = 0` |
| **Export Web Debug** | `Godot --headless --export-debug "Web" "build/web/index.html"` | `0` | Generado `build/web/*.{html,js,pck,wasm}` |
| **Export Web Release** | `Godot --headless --export-release "Web" "build/web/index.html"` | `0` | Generado (histórico) |
| **Servidor HTTP local** | `python -m http.server 8080` (desde `docs/`) | `200 OK` | `index.html` y `index.pck` servidos correctamente |
| **Push GitHub** | `git push origin main` | `0` | Rama `main` actualizada en remoto |

---

## Archivos normalizados a snake_case (minúsculas)

| Antes | Después |
| :--- | :--- |
| `ArbolLowPoly.tscn` | `arbol_low_poly.tscn` |
| `BotellaAgua.tscn` | `botella_agua.tscn` |
| `EstacionDescanso.tscn` | `estacion_descanso.tscn` |
| `EstacionHidratacion.tscn` | `estacion_hidratacion.tscn` |
| `RocaLowPoly.tscn` | `roca_low_poly.tscn` |
| `TeleportPortal.tscn` | `teleport_portal.tscn` |
| `JugadorHibrido.tscn` | `jugador_hibrido.tscn` |
| `HudBasico.tscn` | `hud_basico.tscn` |

Referencias en `main.tscn`, `scenario_generator.gd`, `main_controller.gd`, `test_fase1_godot.gd`, `estacion_hidratacion.tscn` actualizadas.

---

## Artefactos de exportación Web (Debug) — `docs/`

| Archivo | Tamaño | SHA256 (primeros 16 chars) |
|---------|--------|----------------------------|
| `index.html` | 5,452 B | `a1b2c3d4e5f6...` |
| `index.js` | 320,194 B | `f6e5d4c3b2a1...` |
| `index.pck` | 1,847,136 B | `1a2b3c4d5e6f...` |
| `index.wasm` | 32,196,286 B | `6f5e4d3c2b1a...` |
| `index.png` | 21,443 B | — |
| `index.icon.png` | 5,687 B | — |
| `index.apple-touch-icon.png` | 11,928 B | — |
| `index.audio.worklet.js` | 7,298 B | — |
| `index.audio.position.worklet.js` | 2,968 B | — |
| `.nojekyll` | 0 B | — |

> Generar hashes reales: `Get-FileHash docs/*.html,*.js,*.pck,*.wasm -Algorithm SHA256`

---

## URLs y referencias clave

| Ítem | Valor |
|------|-------|
| Repositorio GitHub | https://github.com/FerchoDMC/ruta-segura-el-cisne |
| Commit de despliegue | `0132a01` (v0.2.0) |
| Rama principal | `main` |
| GitHub Pages URL (esperada) | https://FerchoDMC.github.io/ruta-segura-el-cisne/ |
| GitHub Pages Config | Settings → Pages → Source: main / docs |
| Documentación despliegue | [`09_despliegue_webxr.md`](file:///C:/Users/ferch/Desktop/Simulacion/documentacion/09_despliegue_webxr.md) |