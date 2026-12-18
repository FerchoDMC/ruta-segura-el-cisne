# 06 — Resultados de Validación (Fase 1)

**Fecha de ejecución:** 2026-12-18  
**Entorno:** Windows (`10.0.26300.0`), Godot `4.8.stable.official.6b1d9928d`, Python `3.15.2`  

---

## 1. Pruebas automatizadas ejecutadas

| Prueba | Comando ejecutado | Código de salida | Resultado observado |
| :--- | :--- | :---: | :--- |
| **Integridad GPX** | `Get-FileHash geodata/raw/catamayo-loja.gpx -Algorithm SHA256` | `0` | SHA-256 `AAC54FD7888F0AA11BFE193469E15B21A323791024F778961C23C912405764B1` verificado. |
| **Contraste UTM 17S y salto > 150 m** | `python -c "...wgs84_to_utm17s(-4.0, -79.0)..."` | `0` | UTM `(-4,-79)` = `(722056.383, 9557602.177)`. Salto horizontal `364.44 m` localizado en `trackpoint_index = 1509` (intervalo de 19 s en vehículo, km `18.20`–`18.57`). |
| **Suite Python** | `python -m unittest discover -s tests -v` | `0` | `4/4` pruebas `OK` (`0.058 s`). |
| **Importación Godot** | `Godot_v4.8-stable_win64_console.exe --headless --path . --import --quit` | `0` | Escaneo, registro de 9 `class_name` globales y carga sin errores bloqueantes. |
| **Suite Godot Fase 1** | `Godot_v4.8-stable_win64_console.exe --headless --path . --script res://tests/test_fase1_godot.gd` | `0` | `24/24` aserciones `[PASS]`, `fallos = 0`. |
| **Exportación Web (monohilo)** | `Godot_v4.8-stable_win64_console.exe --headless --path . --export-release "Web" "build/web/index.html"` | `0` | Generados `index.html` (`5,452 B`), `index.js` (`282,807 B`), `index.pck` (`1,841,616 B`), `index.wasm` (`32,012,415 B`) y copiados a `docs/`. |

---

## 2. Cobertura verificada en la suite Godot (`24/24 PASS`)

- Carga de los 6 archivos JSON reales mediante `RouteRepository`.
- Carga e instanciación de `res://escenas/main.tscn`.
- Generación procedural reproducible con semilla fija para `e01` (`Descanso 1`) y `e02` (`Punto 2`).
- Presencia de colisiones `StaticBody3D` en carretera y terreno procedural.
- Instanciación de objetos reutilizables (`19 >= 18`, incluyendo `ArbolLowPoly`, `RocaLowPoly`, `Estacion_e01`, `Estacion_e02` y `BotellaAgua` en `e02`).
- Posiciones finitas de aparición y portal.
- Conservación de `PlayerCondition` durante la transición de portal (`stamina` conservada, `walked_distance_m = 8.0 m`, `portal_skipped_distance_m = 1596.091 m`, `virtual_distance_m = 1604.091 m`, sin doble contabilización).
- Presencia de HUD 2D, contador FPS 2D, `Label3D` de FPS 3D en `XRCamera3D` y manejo seguro de ausencia de WebXR en escritorio.

---

## 3. Pruebas visuales y físicas pendientes (no afirmadas como ejecutadas)

- **Inspección visual interactiva en editor/ventana PC:** Verificar iluminación, encuadre y recorrido manual con `WASD` + ratón + `E` en la ventana gráfica de Godot.
- **Despliegue HTTPS remoto (GitHub Pages):** Pendiente de autorizar repositorio remoto y `git push` de `docs/`.
- **Prueba física en Meta Quest:** Pendiente de probar en visor real sobre HTTPS (`Entrar en RV`, controladores XR y FPS 3D en sesión `immersive-vr`).
