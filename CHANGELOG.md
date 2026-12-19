# Changelog

Todas las fechas están en formato ISO (`AAAA-MM-DD`). Este archivo se incorpora en la Fase 3; no reconstruye cambios anteriores.

## [v0.3.0-dev] — 2026-12-19 — Rama `feature/v0.3.0-survival-inventory` (revisión, no publicada)

### Añadido

- Catálogo de objetos con 7 definiciones (`ItemDefinition` / `ItemCatalog`) en `recursos/objetos/catalogo_objetos.tres`: agua, manzana, sándwich, bebida isotónica, botiquín, botella de agua grande y kit de suministros, con pesos, efectos, consumibilidad e iconos SVG originales.
- Seis modelos 3D low-poly nuevos en `escenas/objetos/`; el agua normal reutiliza `escenas/entorno/botella_agua.tscn`.
- Inventario de 6 espacios y `8.0 kg` máximos (`InventoryModel`) con un objeto por espacio, prevención de duplicados por `pickup_uid`, selección por índice, consumo y soltado.
- Estado de sesión de mundo (`WorldItemState`) para impedir que objetos recogidos reaparezcan y conservar objetos soltados durante la sesión.
- `WorldItem`, `InteractionDetector` y `RestStation` como capa de interacción contextual reutilizable.
- Estación de hidratación `e02` poblada con 11 suministros y UIDs estables para demostrar límites de peso y espacios.
- Supervivencia integrada en `PlayerCondition`: desgaste por distancia efectiva, descanso explícito, consumo con tope 100, penalización por peso aprobada (`1 − 0.35 × ratio` / `1 + 0.60 × ratio`), penalización existente por resistencia baja y transición de portal sin desgaste.
- Configuración centralizada `SurvivalConfig` en `recursos/config/supervivencia.tres`.
- Controles PC: `E` interactuar, `I` inventario, `1–6` espacios, `F` consumir, `G` soltar; se conserva `T` para teletransporte intraescenario.
- HUD 2D ampliado: indicadores y barras, peso/carga/velocidad, inventario con iconos y selección, avisos de hidratación/energía baja, descanso activo, prompt contextual, feedback y botones táctiles equivalentes.
- Panel XR 3D (`XrSurvivalPanel`) abierto bajo demanda delante de la cámara, anclado al mundo y sin modificar la rotación de `XRCamera3D`; mapeo de botones XR para interactuar, consumir, soltar, ciclar espacios, abrir panel y teletransportar.
- Pruebas automatizadas: `test_fase3_inventario.gd` (110 PASS), `test_fase3_supervivencia.gd` (58 PASS) y `test_fase3_integracion.gd` (182 PASS).
- Documentación de Fase 3: `documentacion/10_plan_fase3.md`, `11_sistema_inventario.md`, `12_sistema_supervivencia.md`, `13_validacion_fase3.md`.
- Build local de revisión Web Debug monohilo en `build/review-v0.3.0/` (ignorado por Git).

### Cambiado

- `project.godot`: versión `0.3.0-dev`, acciones `inventory_toggle`, `consume_item`, `drop_item`, `slot_1`…`slot_6`.
- `scripts/nucleo/main_controller.gd`: orquestación de recogida atómica, consumo, soltado seguro con raycast, descanso, portal, persistencia, entrada PC y XR.
- `scripts/jugador/hybrid_player.gd`: locomoción detenida durante descanso, señales de consumo/soltado/panel/ciclo XR, entrada de controladores izquierdo y derecho y cancelación de descanso al teletransportar.
- `scripts/entorno/teleport_portal.gd`: contrato de interactuable sin alterar su lógica de activación.
- `escenas/entorno/estacion_descanso.tscn`: zona interactiva `ZonaDescanso`.
- `README.md`: estructura, controles, pruebas, exportación local de revisión y estado de Fase 3.
- `.gitignore`: ignora el directorio local `build/review-v0.3.0/*`.

### Conservado / no modificado

- `geodata/` y `docs/` sin cambios; `docs/` mantiene la publicación estable existente.
- Locomoción base `3.2 m/s`, colisiones, `SafeSpawnResolver` y generación procedural sin cambios.
- Renderizador Compatibility y exportación Web monohilo.
- `export_presets.cfg` (ignorado por Git) sin cambios.

### Pruebas y validación

- Python geoespacial: 4/4 OK.
- Fase 1 Godot: 24/24 PASS. Física Hotfix 1.1: 24/24 PASS.
- Fase 3: inventario 110/110, supervivencia 58/58, integración 182/182; `SCRIPT ERROR = 0`.
- Exportación Web Debug de revisión: salida 0 en 5.73 s.

### Pendiente

- Validación manual con `F5` y en navegador real.
- Validación táctil en dispositivo físico.
- Validación WebXR en Meta Quest físico; los nombres de botones XR son el mapeo previsto del prototipo.
- Publicación en GitHub Pages, fusión a `main` y etiquetado de release (no autorizados en esta fase).
