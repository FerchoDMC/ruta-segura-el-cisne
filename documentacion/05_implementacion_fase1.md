# 05 — Implementación de Fase 1 (Prototipo GPE S8)

**Versión:** `v0.2.0-dev`  
**Motor:** Godot `4.8.stable.official.6b1d9928d` (`GL Compatibility`)  

---

## 1. Resumen de módulos implementados

| Módulo | Archivo principal | Responsabilidad |
| :--- | :--- | :--- |
| **Proyecto Godot** | [`project.godot`](file:///C:/Users/ferch/Desktop/Simulacion/project.godot) | Renderizador `gl_compatibility`, ventana `1280x720`, `InputMap` (`WASD`, `interact`, `teleport`), `main.tscn`. |
| **Simulación pura** | [`player_condition.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/simulacion/player_condition.gd) | `PlayerCondition`: resistencia, hidratación, energía, fatiga, peso, separación estricta entre `walked_distance_m` y `portal_skipped_distance_m`, y contrato inicial de inventario. |
| **Repositorio GPX** | [`route_repository.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/geoespacial/route_repository.gd) | Carga los 6 JSON reales (`route`, `waypoints`, `elevation_profile`, `segments`, `scenarios`, `events`) e interpola elevación/pendiente suavizada. |
| **Generador procedural** | [`scenario_generator.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/procedural/scenario_generator.gd) | Genera carretera asfaltada (`SurfaceTool` + `create_trimesh_collision()`), terreno lateral provisional, montañas low-poly, árboles/rocas reutilizables, `MultiMeshInstance3D` de arbustos y estación según `tipo`. |
| **Entorno low-poly** | `escenas/entorno/*.tscn` | Prefabs reutilizables: `ArbolLowPoly.tscn`, `RocaLowPoly.tscn`, `BotellaAgua.tscn` (instanciada 3 veces en `EstacionHidratacion.tscn`), `EstacionDescanso.tscn`. |
| **Portal de ruta** | [`teleport_portal.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/entorno/teleport_portal.gd) | Escena `TeleportPortal.tscn` con círculo azul (`#38BDF8`), `Area3D`, bloqueo contra doble activación y uso de `lnk_01`. |
| **Jugador híbrido** | [`hybrid_player.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/jugador/hybrid_player.gd) | `CharacterBody3D` + `LocomotionController` + `Camera3D` + `XROrigin3D`/`XRCamera3D` + `XRController3D` izq/der, límites y recuperación de caídas. |
| **HUD y WebXR** | [`hud_basico.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/ui/hud_basico.gd), [`webxr_manager.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/xr/webxr_manager.gd) | HUD 2D (`CanvasLayer`), controles táctiles, fade de transición, FPS 2D y FPS 3D (`Label3D` en `XRCamera3D`), e inicialización `WebXRInterface` con manejo de errores. |
| **Orquestador** | [`main_controller.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/nucleo/main_controller.gd) | Conecta `e01` (`Descanso 1`) y `e02` (`Punto 2` hidratación simulada) mediante `lnk_01` conservando `PlayerCondition`. |

---

## 2. Notas técnicas y limitaciones documentadas

- **Relieve lateral:** El terreno circundante generado en `ScenarioGenerator` es provisional hasta disponer de un Modelo Digital de Elevación (DEM) y no se presenta como topografía real validada.
- **Plantillas de exportación:** Continúan ausentes en `%APPDATA%\Godot\export_templates`; no impidieron el desarrollo ni las pruebas locales en Godot `4.8.stable`, pero siguen siendo requeridas para exportar a `build/web/` / `docs/`.
- **Alcance respetado:** Los escenarios `e00` y `e03`–`e13`, el backend, multijugador y mecánicas avanzadas de supervivencia quedan diferidos según la estrategia de versiones.
