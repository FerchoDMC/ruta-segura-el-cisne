# 07 — Hotfix 1.1: Colisiones, Mallas Procedurales y SafeSpawnResolver

**Versión:** `v0.2.1-hotfix`  
**Estado:** Listo para nueva prueba visual mediante `F5` en Godot (pendiente de confirmación visual por Fernando Castillo Arrobo)  

---

## 1. Causas raíz identificadas

1. **Winding order invertido en mallas procedurales (`scenario_generator.gd`):**
   - `_add_quad(st, a, b, c, d)` generaba triángulos `(a, b, c)` y `(a, c, d)` en sentido antihorario vistos desde `+Y`. En Godot 4 (front-face horario `CW`), esto producía **normales apuntando hacia `-Y` (hacia abajo)**: las superficies resultaban invisibles desde arriba (culling), visibles únicamente desde abajo, y `ConcavePolygonShape3D` (`backface_collision = false`) no ofrecía colisión desde arriba.
2. **Posicionamiento sin espera al mundo físico ni raycast (`main_controller.gd`):**
   - El jugador se movía directamente a `spawn_local_pos` en `_ready()` sin esperar `physics_frame` ni validar la superficie con consulta física, activando la gravedad antes de confirmar suelo caminable.
3. **Hallazgos adicionales detectados por la nueva suite física multiframe:**
   - **Signo de avance en `locomotion_controller.gd`:** `r * x - f * y` invertía el eje adelante/atrás (`W` retrocedía hacia `+Z` en lugar de avanzar hacia `-Z`).
   - **Umbral fijo de caída en `hybrid_player.gd`:** En `e01` (`start_y = -9.489 m`, debido a la diferencia entre la etiqueta `<ele>` del waypoint y el perfil suavizado del trackpoint) un umbral absoluto `y < -12.0` quedaba demasiado cerca del suelo. Se reemplazó por un umbral relativo (`safe_spawn_pos.y - 12.0`).

---

## 2. Cambios implementados

- **[`scenario_generator.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/procedural/scenario_generator.gd):**
  - Corregido `_add_quad` a winding horario `(a, d, c)` y `(a, c, b)` para normales reales hacia `+Y` (`normal.y = 0.990` verificado).
  - Añadida guarda contra triángulos degenerados (`absf(cur_z - prev_z) < 0.001`).
  - Limpieza inmediata de nodos hijos con `remove_child(child)` + `queue_free()` antes de regenerar escenario.
- **[`safe_spawn_resolver.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/nucleo/safe_spawn_resolver.gd):**
  - Desactiva locomoción, espera `2` `physics_frame`s, lanza `PhysicsRayQueryParameters3D` vertical excluyendo al jugador (`[player.get_rid()]`), valida normal `hit_normal.y >= 0.7`, calcula posición según la base de la cápsula (`y = 0.875`, `height = 1.75` en `JugadorHibrido.tscn`), reinicia `velocity = Vector3.ZERO` y habilita locomoción solo tras validar.
- **[`hybrid_player.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/jugador/hybrid_player.gd) y [`locomotion_controller.gd`](file:///C:/Users/ferch/Desktop/Simulacion/scripts/jugador/locomotion_controller.gd):**
  - Corregida dirección de avance (`+ f * clamped_input.y`).
  - Implementada `last_safe_position`, recuperación controlada si `y < safe_spawn_pos.y - 12.0`, reinicio de velocidad vertical y registro con `push_warning`, sin contabilizar caídas como distancia caminada.
- **Depuración física (`F3`):**
  - Añadida lectura en pantalla (`DebugPhysicsLabel` en `HudBasico.tscn`, desactivada por defecto: `debug_physics_enabled = false`) para inspeccionar `global_position`, `velocity.y`, `is_on_floor()` y punto de impacto del raycast.

---

## 3. Resultados reales de pruebas ejecutadas

| Suite / Verificación | Comando | Salida | Resultado |
| :--- | :--- | :---: | :--- |
| **Pruebas físicas Hotfix 1.1** | `Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_fisica_hotfix11.gd` | `0` | `24/24` `[PASS]`, `fallos = 0` (`300` frames en reposo en `e01` con `is_on_floor() == true`, avance `z: 8.50 -> 5.36`, portal a `e02` estable y recuperación de caída probada). |
| **Suite Fase 1 Godot** | `Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_fase1_godot.gd` | `0` | `24/24` `[PASS]`, `fallos = 0`. |
| **Suite Python** | `python -m unittest discover -s tests -v` | `0` | `4/4` pruebas `OK`. |
| **Exportación Web monohilo** | `Godot_v4.8-stable_win64_console.exe --headless --path . --export-release "Web" "build/web/index.html"` | `0` | Actualizada en `build/web/` y `docs/`. |

**Pendiente:** Confirmación visual interactiva mediante **F5** en Godot por Fernando Castillo Arrobo antes de cualquier publicación remota.
