# 04 — Matriz de Requisitos y Trazabilidad (Fase 0)

| ID | Requisito | Categoría | Estado Fase 0 | Evidencia / Artefacto |
| :--- | :--- | :--- | :--- | :--- |
| **REQ-01** | Diagnóstico completo del entorno sin alterar configuraciones globales | Entorno | **Cumplido** | [`00_diagnostico.md`](file:///C:/Users/ferch/Desktop/Simulacion/documentacion/00_diagnostico.md) |
| **REQ-02** | Procesador Python reproducible para GPX 1.1 | Geoespacial | **Cumplido** | [`tools/process_gpx.py`](file:///C:/Users/ferch/Desktop/Simulacion/tools/process_gpx.py) |
| **REQ-03** | Proyección métrica UTM 17S (`EPSG:32717`) y origen local Godot (`1 u = 1 m`) | Geoespacial | **Cumplido** | [`01_analisis_gpx.md`](file:///C:/Users/ferch/Desktop/Simulacion/documentacion/01_analisis_gpx.md) y JSONs |
| **REQ-04** | Detección de anomalías GPS y suavizado de elevación/pendiente | Geoespacial | **Cumplido** | `route.json` (`23` anomalías registradas), `elevation_profile.json` |
| **REQ-05** | Generación de los 4 JSON consumibles por Godot | Geoespacial | **Cumplido** | `geodata/processed/{route,waypoints,elevation_profile,segments}.json` |
| **REQ-06** | Pruebas unitarias del procesador geoespacial | Calidad | **Cumplido** | [`tests/test_process_gpx.py`](file:///C:/Users/ferch/Desktop/Simulacion/tests/test_process_gpx.py) (`3/3` OK) |
| **REQ-07** | Estructura modular de directorios sin backend inicial | Arquitectura | **Cumplido** | Carpetas creadas y documentadas en [`02_arquitectura.md`](file:///C:/Users/ferch/Desktop/Simulacion/documentacion/02_arquitectura.md) |
| **REQ-08** | Desacoplamiento simulación / renderizado / entrada y soporte futuro DEM | Arquitectura | **Cumplido** | [`player_condition.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/simulacion/player_condition.gd), [`route_repository.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/geoespacial/route_repository.gd) |
| **REQ-09** | Primera versión funcional: `e01` (`Descanso 1`), `e02` (`Punto 2`) y `TeleportPortal` (`lnk_01`) | Implementación | **Cumplido** | [`scenario_generator.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/procedural/scenario_generator.gd), [`teleport_portal.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/entorno/teleport_portal.gd) |
| **REQ-10** | Jugador híbrido, HUD 2D/3D e integración `WebXRInterface` | Implementación | **Cumplido (código)** | [`hybrid_player.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/jugador/hybrid_player.gd), [`webxr_manager.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/xr/webxr_manager.gd), [`hud_basico.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/ui/hud_basico.gd) |
| **REQ-11** | Configuración separada de eventos (`events.json`) y 13 enlaces generados | Datos / Diseño | **Cumplido** | [`events.json`](file:///C:/Users/ferch/Desktop/Simulacion/geodata/config/events.json), [`scenarios.json`](file:///C:/Users/ferch/Desktop/Simulacion/geodata/processed/scenarios.json) |
| **REQ-12** | Pruebas automatizadas Fase 1 en Godot (`24/24`) y Python (`4/4`) | Validación | **Cumplido** | [`06_resultados_validacion.md`](file:///C:/Users/ferch/Desktop/Simulacion/documentacion/06_resultados_validacion.md) |
| **REQ-13** | Instalación de plantillas de exportación Godot 4.8 y repo GitHub Pages | Bloqueante | **Pendiente** | Requiere acción autorizada antes de exportar a `docs/` |
| **REQ-14** | Prueba real en dispositivo Meta Quest vía HTTPS | Validación | **Pendiente** | Programado tras exportación Web (`v0.2.0`) |
