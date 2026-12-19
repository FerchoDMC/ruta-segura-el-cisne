# Ruta Segura El Cisne — Prototipo GPE S8 (v0.2.0)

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
- `tests/` — Pruebas unitarias Python ([test_process_gpx.py](tests/test_process_gpx.py)) y pruebas automatizadas Godot ([test_fase1_godot.gd](tests/test_fase1_godot.gd), [test_fisica_hotfix11.gd](tests/test_fisica_hotfix11.gd)).
- `documentacion/` — Diagnóstico, análisis GPX, arquitectura, plan GPE S8, matriz de requisitos y reportes de Fase 1 y Hotfix 1.1.
- `docs/` — Exportación Web lista para GitHub Pages (generada con `make export-web`).
- `build/web/` — Directorio de exportación de trabajo (ignorado por git).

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
| Interactuar / Cruzar portal | `E` |
| Teletransporte (avance rápido) | `T` |
| Depuración física (FPS, posición, colisiones) | `F3` |

### Móvil / Táctil (Modo Ventana)

- **Joystick virtual** (esquina inferior izquierda): movimiento.
- **Botón "Interactuar"**: cruzar portal / interacción contextual.
- **Botón "Teletransporte"**: avance rápido hacia adelante.
- Controles solo visibles si `DisplayServer.is_touchscreen_available()`.

### Meta Quest (WebXR inmersivo)

| Acción | Control |
| -------- | --------- |
| Moverse | Joystick izquierdo (thumbstick) |
| Girar | Joystick derecho (eje X) / rotación física |
| Interactuar / Cruzar portal | Gatillo derecho (`trigger_click`) o botón A (`ax_button`) |
| Teletransporte | Botón B / Y (`by_button`) con cooldown 0.35 s |
| FPS en RV | `Label3D` anclado a la cámara XR (esquina superior izquierda) |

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
```

Ambas suites deben terminar con **fallos = 0**.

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

> `docs/` es el directorio que GitHub Pages sirve (configurar en Settings → Pages → Branch: `main` / Folder: `/docs`).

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

- **Versión**: `v0.2.0` (candidata GPE S8)
- **Commits recientes**:
  - `0a88cc8` v0.2.2-hotfix: restaurar ScenarioGenerator como hijo directo de Main
  - `e570475` v0.2.1-hotfix: corrección winding mallas, SafeSpawnResolver, protección caídas, pruebas físicas
- **Pruebas**: Todas pasan (Python 4/4, Godot Fase 1 24/24, Hotfix 1.1 24/24).
- **Exportación Web Debug/Release**: Generada y copiada a `docs/`.
- **Servidor local HTTP**: Verificado (200 OK en `index.html` y `index.pck`).
- **GitHub Pages**: Preparado, pendiente autorización de push remoto.

---

## Próximos pasos (tras autorización)

1. `git push origin main` → GitHub Pages despliega automáticamente.
2. Probar en **Meta Quest** (navegador → URL HTTPS → "Entrar en RV").
3. Confirmar: HUD 3D visible, movimiento joysticks, portal e01→e02, FPS estable.
4. Etiquetar release: `git tag v0.2.0-gpe-s8 && git push origin v0.2.0-gpe-s8`.
