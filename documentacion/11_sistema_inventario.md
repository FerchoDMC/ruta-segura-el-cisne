# 11 — Sistema de Inventario y Objetos (`v0.3.0-dev`)

## 1. Resumen

El inventario de Fase 3 es un modelo de datos desacoplado de la escena (`InventoryModel`, `RefCounted`) integrado en `PlayerCondition`. Gestiona 6 espacios fijos, `8.0 kg` máximos, un objeto por espacio y prevención de duplicados por identidad de instancia (`pickup_uid`).

## 2. Catálogo de objetos

Archivo: `recursos/objetos/catalogo_objetos.tres` (`ItemCatalog`, 7 definiciones `ItemDefinition`).

| Objeto | ID | Categoría | Peso (kg) | Hidratación | Energía | Consumible | Dropeable |
| :--- | :--- | :--- | ---: | ---: | ---: | :---: | :---: |
| Agua | `agua` | `bebida` | 0.50 | +25 | 0 | Sí | Sí |
| Manzana | `manzana` | `fruta` | 0.20 | +5 | +15 | Sí | Sí |
| Sándwich | `sandwich` | `alimento` | 0.30 | 0 | +30 | Sí | Sí |
| Bebida isotónica | `bebida_isotonica` | `bebida` | 0.60 | +20 | +10 | Sí | Sí |
| Botiquín | `botiquin` | `salud` | 0.50 | 0 | 0 | No | Sí |
| Botella de agua grande | `agua_grande` | `bebida` | 1.50 | +60 | 0 | Sí | Sí |
| Kit de suministros | `kit_suministros` | `suministros` | 2.50 | 0 | 0 | No | Sí |

Cada definición incluye `display_name`, `description`, `unit_weight_kg`, `icon` (SVG original propio en `recursos/objetos/iconos/`) y `model_scene` (modelo low-poly en `escenas/objetos/` o `escenas/entorno/botella_agua.tscn` reutilizado para el agua normal).

## 3. Reglas del inventario

1. **Capacidad:** 6 espacios (`inventory_slots = 6` en `recursos/config/supervivencia.tres`) y peso máximo `8.0 kg`.
2. **Un objeto por espacio, sin apilamiento.** Cada ranura guarda `{uid, item_id}` o queda vacía `{}`.
3. **Asignación:** el nuevo objeto ocupa el primer espacio libre; las ranuras conservan su índice al vaciarse.
4. **Selección:** si la ranura seleccionada estaba vacía, el objeto recién recogido pasa a ser el seleccionado.
5. **Duplicados:** se rechaza un `pickup_uid` ya presente (`REASON_DUPLICATE`). Se permiten dos objetos del mismo `item_id` si sus UIDs difieren.
6. **Orden de validación:** catálogo válido → duplicado por UID → espacio libre → peso proyectado. El límite de espacios se evalúa antes que el de peso.
7. **Tolerancia numérica:** el peso máximo permite exactamente `8.00 kg` con épsilon `0.0001`; `8.01 kg` se rechaza.
8. **Peso máximo exacto y espacios libres:** con 8.00 kg y 2 espacios libres, cualquier objeto adicional se rechaza por sobrepeso (no se acepta ni siquiera un agua de 0.50 kg).
9. **Sin apilamiento ni intercambio:** no hay arrastrar/soltar entre espacios ni combinación de objetos en Fase 3.
10. **Retiro:** `remove_selected()` devuelve el objeto y deja el espacio vacío; se usa para consumir y soltar. La selección permanece en el mismo índice.

### API principal (`scripts/inventario/inventory_model.gd`)

- `can_add_item(item_id, pickup_uid) -> Dictionary`: valida sin mutar.
- `add_item(item_id, pickup_uid) -> Dictionary`: agrega si es válido; devuelve `{ok, reason, slot, uid, ...}`.
- `remove_selected(reason) -> Dictionary` / `remove_at(index, reason)`.
- `select_slot(index) -> bool`, `cycle_selection(direction) -> int`.
- `get_slot(index)`, `get_selected_item()`, `get_selected_definition()`, `get_definition_for_slot(index)`.
- `get_occupied_count()`, `get_free_slots()`, `get_carried_weight_kg()`, `has_instance(uid)`.
- Señales: `inventory_changed`, `selection_changed(index)`, `operation_rejected(reason)`.

### Motivos de rechazo

| Constante | Valor | Mensaje al jugador |
| :--- | :--- | :--- |
| `REASON_DUPLICATE` | `duplicate_instance` | Ya fue recogido; no se duplican objetos |
| `REASON_NO_SLOTS` | `no_slots` | Mochila llena: no hay espacios disponibles |
| `REASON_OVERWEIGHT` | `overweight` | Exceso de peso con peso proyectado y máximo |
| `REASON_INVALID_ITEM` | `invalid_item` | Objeto desconocido o catálogo ausente |
| `REASON_EMPTY_SLOT` | `empty_slot` | Espacio seleccionado vacío |
| `REASON_INVALID_SLOT` | `invalid_slot` | Índice de espacio inválido |

## 4. Interacción con objetos del mundo

- `WorldItem` (`Area3D`, `scripts/interaccion/world_item.gd`) representa un suministro físico con `item_id`, `pickup_uid` y `scenario_id`; instancia su modelo low-poly y se registra en el grupo `interactables`.
- `InteractionDetector` elige el objetivo más cercano dentro de `2.6 m`, con prioridad para estaciones de descanso y objetos, y emite el prompt contextual al HUD.
- La recogida es atómica: se valida en `InventoryModel`; solo si se acepta se marca el objeto como recogido, se registra el UID en `WorldItemState` y se elimina de la escena. Si se rechaza, el objeto permanece en el mundo y el HUD muestra el motivo.
- **Soltado seguro:** `MainController._find_safe_drop_position()` prueba hasta cuatro posiciones delante del jugador, con raycast físico descendente (máscara de mundo, excluyendo al jugador), normal caminable (`normal.y ≥ 0.7`) y sin otro objeto a menos de `0.28 m` en horizontal. Si no hay sitio, no se extrae del inventario.
- Al soltar se crea una nueva instancia persistente con UID `drop_<escenario>_<contador>` registrada en `WorldItemState`; los objetos soltados pueden volver a recogerse y desaparecen del registro de soltados al recogerse.
- `WorldItemState` conserva `collected_uids` y `dropped_by_scenario`: al regenerar un escenario no reaparecen los UID recogidos y sí se restauran los soltados con su posición.
- **Persistencia de sesión, no de disco:** el estado vive en memoria durante la ejecución; recargar la aplicación reinicia inventario y mundo.

## 5. Estación de hidratación `e02`

`escenas/entorno/estacion_hidratacion.tscn` contiene 11 `WorldItem` con UIDs estables:

- `e02_kit_01`, `e02_kit_02` (`kit_suministros`, 2.50 kg)
- `e02_agua_grande_01`, `e02_agua_grande_02` (`agua_grande`, 1.50 kg)
- `e02_agua_01`, `e02_agua_02` (`agua`, 0.50 kg)
- `e02_manzana_01`, `e02_manzana_02` (`manzana`, 0.20 kg)
- `e02_sandwich_01`, `e02_sandwich_02` (`sandwich`, 0.30 kg)
- `e02_isotonic_01` (`bebida_isotonica`, 0.60 kg)

Los 4 suministros pesados suman `8.00 kg` exactos; los 7 ligeros suman `2.60 kg` y no caben completos por espacios. El botiquín está en el catálogo y puede probarse desde código/pruebas, pero no se colocó como suministro físico en esta estación.

## 6. Presentación en HUD y panel XR

- **HUD 2D (`hud_basico.gd/.tscn`):** panel de inventario con contador `n / 6`, peso, 6 botones de espacio con icono SVG y nombre corto, marca textual `>` y color para el seleccionado, fila de objeto seleccionado con icono, peso y efectos, acciones Consumir/Soltar deshabilitadas cuando no aplican, y línea de feedback contextual.
- **Panel XR (`xr_survival_panel.gd`):** `Label3D` sobre `QuadMesh` con estado, peso, avisos, lista de 6 espacios y selección; se abre bajo demanda delante de la cámara y queda fijo en el mundo. No usa iconos 3D en el panel en esta fase.
- **Accesibilidad:** los avisos y estados no dependen solo del color: usan texto (`HIDRATACION BAJA`, `ENERGIA BAJA`, `DESCANSO ACTIVO`, `NO CONSUMIBLE`, `vacio`), símbolos (`!`, `>`, `>>`) y barras etiquetadas.

## 7. Evidencia de pruebas

- `tests/test_fase3_inventario.gd`: **110 PASS / 0 FAIL**. Catálogo, SVG y modelos, estado inicial, recogida, duplicados por UID, mismo tipo con UID distinto, límite de 6 espacios, límite de 8.0 kg, consumo con tope 100, no consumibles, eliminación, soltado y configurabilidad.
- `tests/test_fase3_integracion.gd`: **182 PASS / 0 FAIL**. Estación con 11 suministros y modelos instanciados, rechazo por peso/espacios, soltado seguro, persistencia al regenerar, recogida de objeto soltado, HUD y botones táctiles.
