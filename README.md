# Ruta Segura El Cisne — Prototipo GPE S8 (v0.2.0-dev)

Simulador inmersivo single-player de peregrinación inspirado en las mecánicas de resistencia y supervivencia de PEAK, basado en datos geográficos reales del tramo Catamayo–Loja (`catamayo-loja.gpx`).

- **Responsable técnico:** Fernando Castillo Arrobo
- **Motor:** Godot `4.8.stable` (`GDScript`, renderizador `Compatibility`)
- **Plataformas objetivo:** Modo Ventana (PC / Móvil táctil) y WebXR (Meta Quest vía HTTPS en GitHub Pages)

---

## Estructura del proyecto

- `escenas/` — Escena principal ([main.tscn](file:///C:/Users/ferch/Desktop/Simulacion/escenas/main.tscn)), jugador híbrido, HUD 2D y prefabs low-poly reutilizables.
- `scripts/` — Lógica modular separada en `simulacion/`, `geoespacial/`, `procedural/`, `jugador/`, `entorno/`, `ui/`, `xr/` y `nucleo/`.
- `geodata/` — GPX original inmutable (`raw/`), configuración de eventos (`config/events.json`) y JSONs procesados (`processed/`).
- `tools/` — Procesadores reproducibles en Python ([process_gpx.py](file:///C:/Users/ferch/Desktop/Simulacion/tools/process_gpx.py), [build_scenarios.py](file:///C:/Users/ferch/Desktop/Simulacion/tools/build_scenarios.py)).
- `tests/` — Pruebas unitarias Python ([test_process_gpx.py](file:///C:/Users/ferch/Desktop/Simulacion/tests/test_process_gpx.py)) y pruebas automatizadas Godot ([test_fase1_godot.gd](file:///C:/Users/ferch/Desktop/Simulacion/tests/test_fase1_godot.gd)).
- `documentacion/` — Diagnóstico, análisis GPX, arquitectura, plan GPE S8, matriz de requisitos y reportes de Fase 1.

---

## Ejecución y pruebas locales

1. **Procesamiento geoespacial (Python 3.15):**
   ```powershell
   py tools/process_gpx.py
   py tools/build_scenarios.py
   py -m unittest discover -s tests -v
   ```
2. **Pruebas automatizadas en Godot 4.8:**
   ```powershell
   Godot_v4.8-stable_win64_console.exe --headless --path . --import --quit
   Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_fase1_godot.gd
   ```
3. **Ejecución interactiva:** Abrir `project.godot` con Godot 4.8 y pulsar **F5** (`res://escenas/main.tscn`).
   - **PC:** `WASD` caminar, clic izquierdo capturar ratón, `E` cruzar portal azul, `T` teletransporte.
   - **Nota:** El terreno lateral es procedural provisional hasta integrar un Modelo Digital de Elevación (DEM).
