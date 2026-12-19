# Ruta Segura El Cisne — Prototipo GPE S8 (v0.2.0 estable · Fase 3 `v0.3.0-dev` en revisión)

> La rama `feature/v0.3.0-survival-inventory` agrega inventario, objetos y supervivencia en modo revisión local. La publicación estable en `docs/` continúa siendo `v0.2.0`; Fase 3 no se ha fusionado a `main` ni publicado.

Simulador inmersivo single-player de peregrinación inspirado en las mecánicas de resistencia y supervivencia de PEAK, basado en datos geográficos reales del tramo Catamayo–Loja (`catamayo-loja.gpx`).

- **Responsable técnico:** Fernando Castillo Arrobo
- **Revisor e Integrador:** Jhandry Jaramillo
- **Documentador y presentador:** Gabriel Sarango
- **Motor:** Godot `4.8.stable` (`GDScript`, renderizador `Compatibility`)
- **Plataformas objetivo:** Modo Ventana (PC / Móvil táctil) y WebXR (Meta Quest vía HTTPS en GitHub Pages)

---

## Estructura del proyecto

- `escenas/` — Escena principal ([main.tscn](escenas/main.tscn)), jugador híbrido, HUD 2D y prefabs low-poly reutilizables (nombres en **snake_case**).
- `scripts/` — Lógica modular separada en `simulacion/`, `geoespacial/`, `procedural/`, `jugador/`, `entorno/`, `ui/`, `xr/` y `nucleo/`.
- `geodata/` — GPX original inmutable (`raw/`), configuración de eventos (`config/events.json`) y JSONs procesados (`processed/`).
- `tools/` — Procesadores reproducibles en Python ([process_gpx.py](tools/process_gpx.py), [build_scenarios.py](tools/build_scenarios.py)).
- `tests/` — Pruebas unitarias Python ([test_process_gpx.py](tests/test_process_gpx.py)) y pruebas automatizadas Godot ([test_fase1_godot.gd](tests/test_fase1_godot.gd), [test_fisica_hotfix11.gd](tests/test_fisica_hotfix11.gd), [test_fase3_inventario.gd](tests/test_fase3_inventario.gd), [test_fase3_supervivencia.gd](tests/test_fase3_supervivencia.gd), [test_fase3_integracion.gd](tests/test_fase3_integracion.gd)).
- `recursos/objetos/`, `escenas/objetos/`, `scripts/inventario/`, `scripts/interaccion/` — Catálogo de objetos de Fase 3, iconos SVG, modelos low-poly, inventario y detección contextual.
- `documentacion/` — Diagnóstico, análisis GPX, arquitectura, plan GPE S8, matriz de requisitos, reportes de Fase 1 y Hotfix 1.1, y documentación de Fase 3 (`10`–`13`).
- `docs/` — Exportación Web estable `v0.2.0` lista para GitHub Pages (no modificada por Fase 3).
- `build/web/` — Directorio de exportación de trabajo (ignorado por git).
- `build/review-v0.3.0/` — Build local Web Debug monohilo de revisión de Fase 3 (ignorado por git).

---

## Convenciones del proyecto

1. **Nomenclatura de archivos**: Todo en **minúsculas y snake_case** (ej. `jugador_hibrido.tscn`, `hud_basico.tscn`, `teleport_portal.tscn`).
2. **Scripts**: `class_name` en PascalCase, variables/funciones en snake_case.
3. **Recursos exportados**: `@export` con tipos explícitos; valores por defecto sensatos.
4. **UIDs**: Godot 4 gestiona UIDs automáticamente; no editar manualmente.
5. **Exportación Web**: Monohilo (`thread_support=false`, `extensions_support=false`), renderizador Compatibility.

---

## Controles

### PC (Modo Ventana)

| Acción | Tecla / Botón |
| -------- | -------------- |
| Avanzar | `W` / Flecha arriba |
| Retroceder | `S` / Flecha abajo |
| Girar izquierda | `A` / Flecha izquierda |
| Girar derecha | `D` / Flecha derecha |
| Capturar/liberar ratón | Clic izquierdo / `Esc` |
| Interactuar / Cruzar portal / Descanso / Recoger | `E` |
| Abrir / cerrar inventario | `I` |
| Seleccionar espacio de inventario | `1`–`6` |
| Consumir objeto seleccionado | `F` |
| Soltar objeto seleccionado | `G` |
| Teletransporte (avance rápido) | `T` |
| Depuración física (FPS, posición, colisiones) | `F3` |

### Móvil / Táctil (Modo Ventana)

- **Joystick virtual** (esquina inferior izquierda): movimiento.
- **Botón "Interactuar"**: cruzar portal / estación / recoger objeto contextual.
- **Botón "Teletransporte"**: avance rápido hacia adelante.
- **Controles de Fase 3**: botones táctiles de mochila (abrir/cerrar), espacios `1–6`, consumir y soltar.
- Controles solo visibles si `DisplayServer.is_touchscreen_available()`.

### Meta Quest (WebXR inmersivo)

| Acción | Control |
| -------- | --------- |
| Moverse | Joystick izquierdo (thumbstick) |
| Girar | Joystick derecho (eje X) / rotación física |
| Interactuar / Cruzar portal / Descanso / Recoger | Gatillo derecho (`trigger_click`) o botón A (`ax_button`) |
| Consumir objeto seleccionado | Gatillo izquierdo (`trigger_click`) |
| Soltar objeto seleccionado | Grip izquierdo (`grip_click`) |
| Ciclar espacio ocupado | Botón B/Y izquierdo (`by_button`) |
| Abrir / cerrar panel de supervivencia XR | Botón A/X izquierdo (`ax_button`) |
| Teletransporte intraescenario | Botón B/Y derecho (`by_button`) con cooldown 0.35 s |
| FPS en RV | `Label3D` anclado a la cámara XR (esquina superior izquierda) |

> El panel XR de supervivencia es un nodo 3D independiente que se abre bajo demanda delante de `XRCamera3D` y queda anclado al mundo; no modifica la rotación de la cámara. Los nombres de botones XR son el mapeo previsto del prototipo y **no han sido validados en Meta Quest físico**.

---

## Ejecución y pruebas locales

### 1. Procesamiento geoespacial (Python 3.11+)

```powershell
py tools/process_gpx.py
py tools/build_scenarios.py
py -m unittest discover -s tests -v
```

Genera/actualiza `geodata/processed/*.json` y `geodata/config/events.json`.

### 2. Pruebas automatizadas en Godot 4.8

```powershell
# Importar proyecto
Godot_v4.8-stable_win64_console.exe --headless --path . --import --quit

# Suite Fase 1 (24 pruebas)
Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_fase1_godot.gd

# Suite Hotfix 1.1 – Física multiframe (24 pruebas)
Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_fisica_hotfix11.gd

# Fase 3 — Inventario (110 pruebas)
Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_fase3_inventario.gd

# Fase 3 — Supervivencia (58 pruebas)
Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_fase3_supervivencia.gd

# Fase 3 — Integración en escena principal (182 pruebas)
Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_fase3_integracion.gd
```

Todas las suites deben terminar con **fallos = 0**. Resultados locales de Fase 3 registrados en [`documentacion/13_validacion_fase3.md`](documentacion/13_validacion_fase3.md).

### 3. Ejecución interactiva

Abrir `project.godot` con Godot 4.8 y pulsar **F5** (`res://escenas/main.tscn`).

---

## Exportación Web (Debug / Release)

### Perfil de exportación configurado

- **Preset**: `Web` (ver `export_presets.cfg`)
- **Motor**: Compatibility, monohilo, sin extensiones WebGL 2 opcionales.
- **Archivos excluidos**: `geodata/raw/*`, `tools/*`, `tests/*`, `documentacion/*`, `docs/*`, `build/*`.
- **JSONs incluidos en el .pck**: `geodata/config/events.json`, `geodata/processed/*.json` (route, waypoints, elevation_profile, segments, scenarios).

### Generar exportación Debug (monohilo)

```powershell
Godot_v4.8-stable_win64_console.exe --headless --path . --export-debug "Web" "build/web/index.html"
```

### Generar exportación Release (monohilo)

```powershell
Godot_v4.8-stable_win64_console.exe --headless --path . --export-release "Web" "build/web/index.html"
```

### Copiar a `docs/` para GitHub Pages

```powershell
Copy-Item -Path "build/web/*" -Destination "docs/" -Force
```

> `docs/` es el directorio que GitHub Pages sirve (configurar en Settings → Pages → Branch: `main` / Folder: `/docs`). Esta copia **no** se realizó en Fase 3: `docs/` conserva la publicación estable.

### Build local de revisión Fase 3

```powershell
Godot_v4.8-stable_win64_console.exe --headless --path . --export-debug "Web" "build/review-v0.3.0/index.html"
```

Salida real de la revisión: código `0` en `5.73 s` (Web Debug monohilo). El directorio `build/review-v0.3.0/` está ignorado por Git.

---

## Verificación local con servidor HTTP

```powershell
cd docs
python -m http.server 8080
```

Abrir `http://localhost:8080` en navegador.

- **PC**: Modo Ventana funcional (WASD, ratón, HUD, FPS ~60).
- **Móvil**: Controles táctiles visibles, mismo escenario.
- **Meta Quest (vía HTTPS real)**: Botón "Entrar en RV" habilitado → sesión `immersive-vr`.

> **Nota**: WebXR **requiere HTTPS** (GitHub Pages lo provee). En `localhost` HTTP, `WebXRManager` informa: *"Modo ventana activo (escritorio). WebXR disponible en exportacion Web HTTPS."* y el botón queda deshabilitado — comportamiento correcto.

---

## Preparación para GitHub Pages

1. Confirmar que `docs/index.html`, `docs/index.js`, `docs/index.pck`, `docs/index.wasm` existen y son recientes.
2. En el repositorio GitHub: **Settings → Pages** → Source: `Deploy from a branch` → Branch: `main` → Folder: `/docs`.
3. Guardar → GitHub Pages publica en `https://<usuario>.github.io/<repo>/`.
4. **Prueba en Meta Quest**:
   - Abrir el navegador del Quest.
   - Navegar a la URL HTTPS de GitHub Pages.
   - Pulsar "Entrar en RV" → confirmar permiso de inmersión.
   - Verificar: HUD 3D (FPS), movimiento con joysticks, portal funcional, transición e01 → e02.

---

## Procedimiento de modificación y republicación < 5 min (GPE S8)

```powershell
# 1. Hacer cambio mínimo (ej. ajustar pendiente, color portal, texto HUD)
#    Editar archivo .gd o .tscn correspondiente.

# 2. Exportar Release Web monohilo (~60-90 s)
Godot_v4.8-stable_win64_console.exe --headless --path . --export-release "Web" "build/web/index.html"

# 3. Copiar a docs/ (~5 s)
Copy-Item -Path "build/web/*" -Destination "docs/" -Force

# 4. Commit + push (~15-30 s)
git add docs/
git commit -m "v0.2.x: <descripción breve del cambio>"
git push origin main

# 5. GitHub Pages reconstruye automáticamente (~60-120 s).
#    Verificar en Meta Quest recargando la página HTTPS.
```

**Tiempo total estimado: 2–4 minutos** (sin contar tiempo de build de GitHub Actions/Pages).

---

## Matriz de requisitos — Evidencias GPE S8 (v0.2.0)

| ID | Requisito | Estado | Evidencia |
| ---- | ----------- | -------- | ----------- |
| **REQ-01** | Diagnóstico entorno sin alterar configuraciones globales | ✅ Cumplido | [`documentacion/00_diagnostico.md`](documentacion/00_diagnostico.md) |
| **REQ-02** | Procesador Python reproducible para GPX 1.1 | ✅ Cumplido | [`tools/process_gpx.py`](tools/process_gpx.py) |
| **REQ-03** | Proyección UTM 17S + origen local 1u=1m | ✅ Cumplido | [`documentacion/01_analisis_gpx.md`](documentacion/01_analisis_gpx.md), JSONs |
| **REQ-04** | Detección anomalías GPS + suavizado elevación | ✅ Cumplido | `route.json` (23 anomalías), `elevation_profile.json` |
| **REQ-05** | 4 JSONs consumibles por Godot | ✅ Cumplido | `geodata/processed/{route,waypoints,elevation_profile,segments}.json` |
| **REQ-06** | Pruebas unitarias procesador geoespacial | ✅ Cumplido | [`tests/test_process_gpx.py`](tests/test_process_gpx.py) (4/4 OK) |
| **REQ-07** | Estructura modular directorios | ✅ Cumplido | [`documentacion/02_arquitectura.md`](documentacion/02_arquitectura.md) |
| **REQ-08** | Desacoplamiento simulación/render/entrada + DEM future | ✅ Cumplido | `player_condition.gd`, `route_repository.gd` |
| **REQ-09** | e01, e02, portal lnk_01 funcionales | ✅ Cumplido | `scenario_generator.gd`, `teleport_portal.gd`, tests 24/24 |
| **REQ-10** | Jugador híbrido, HUD 2D/3D, WebXRInterface | ✅ Cumplido | `hybrid_player.gd`, `hud_basico.gd`, `webxr_manager.gd` |
| **REQ-11** | Config eventos + 13 enlaces generados | ✅ Cumplido | `events.json`, `scenarios.json` (14 escenarios, 13 links) |
| **REQ-12** | Pruebas automatizadas Fase 1 + Hotfix 1.1 | ✅ Cumplido | `test_fase1_godot.gd` (24/24), `test_fisica_hotfix11.gd` (24/24) |
| **REQ-13** | Plantillas 4.8.stable + export Web monohilo en `docs/` | ✅ Cumplido | `export_presets.cfg`, `docs/index.html` + assets |
| **REQ-14** | Publicación GitHub Pages + prueba Meta Quest | ⏳ Pendiente | Requiere push autorizado + sesión en visor real |

---

## Estado actual

- **Versión en rama de revisión:** `v0.3.0-dev` (`feature/v0.3.0-survival-inventory`, sin fusionar ni publicar)
- **Publicación estable:** `v0.2.0` en `docs/` (sin modificar en Fase 3)
- **Fase 3:** catálogo de 7 objetos, inventario de 6 espacios / `8.0 kg`, indicadores de supervivencia `0–100`, descanso explícito, interacción contextual, estación `e02` con 11 suministros, HUD 2D/táctil y panel XR bajo demanda.
- **Pruebas Fase 3:** Python 4/4, Fase 1 24/24, Física Hotfix 1.1 24/24, Inventario 110/110, Supervivencia 58/58, Integración 182/182; `SCRIPT ERROR = 0`.
- **Build local de revisión:** `build/review-v0.3.0/` (Web Debug monohilo, salida `0`, 5.73 s).
- **Documentación Fase 3:** [`10_plan_fase3.md`](documentacion/10_plan_fase3.md), [`11_sistema_inventario.md`](documentacion/11_sistema_inventario.md), [`12_sistema_supervivencia.md`](documentacion/12_sistema_supervivencia.md), [`13_validacion_fase3.md`](documentacion/13_validacion_fase3.md) y [`CHANGELOG.md`](CHANGELOG.md).
- **Pendiente / no afirmado:** validación visual con `F5`, prueba en navegador real, dispositivo táctil físico y Meta Quest físico; fusión a `main`, publicación en GitHub Pages y etiquetado de release requieren autorización posterior.

---

## Próximos pasos (tras autorización)

1. Revisar la rama `feature/v0.3.0-survival-inventory`, el build local `build/review-v0.3.0/` y ejecutar validación interactiva.
2. Validar controles en dispositivo táctil y WebXR en **Meta Quest** real.
3. Si se aprueba, fusionar a `main`; después exportar Release, copiar a `docs/` y hacer push para GitHub Pages.
4. Etiquetar release: `git tag v0.3.0 && git push origin v0.3.0`.
