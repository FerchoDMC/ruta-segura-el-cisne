# 10 — Plan de Fase 3: Inventario y Supervivencia (`v0.3.0-dev`)

**Versión:** `v0.3.0-dev`  
**Rama:** `feature/v0.3.0-survival-inventory`  
**Commit base:** `e669478` (`docs: add requirements matrix, WebXR deployment guide, and import assets`)  
**Fecha:** 2026-12-19

---

## 1. Objetivo

Implementar en el prototipo GPE S8 un bucle de supervivencia jugable sobre la ruta existente `e01 → lnk_01 → e02`:

- catálogo de 7 objetos con iconos originales y modelos low-poly reutilizables;
- inventario de 6 espacios y peso máximo de `8.0 kg`;
- indicadores de resistencia, hidratación, energía y fatiga en rango `0–100`;
- interacción contextual con objetos, estación de descanso y portal;
- controles equivalentes para PC, táctil y WebXR;
- HUD 2D ampliado y panel XR tridimensional bajo demanda;
- pruebas automatizadas, documentación y build local de revisión.

## 2. Alcance y restricciones respetadas

| Restricción | Cumplimiento |
| :--- | :--- |
| Godot `4.8.stable`, renderizador `Compatibility` | Sin cambios de motor ni renderizador |
| Exportación Web Debug monohilo | Preset `Web` sin modificaciones funcionales; salida de revisión en `build/review-v0.3.0/` |
| Datos geográficos originales (`geodata/`, `docs/`) | Sin cambios (`git diff -- docs geodata` vacío) |
| Locomoción base de `3.2 m/s` | Conservada y verificada por pruebas |
| Colisiones y `SafeSpawnResolver` | Sin modificar; regresión física 24/24 |
| Publicación estable `v0.2.1` en `docs/` | No tocada, no reexportada ni publicada |
| Meta Quest físico | No afirmado; validación física pendiente |

## 3. Decisiones de diseño

1. **Inventario inicial vacío** (`0` objetos, `0.0 kg`) con estado inicial `resistencia 100`, `hidratación 70`, `energía 75`, `fatiga 0`.
2. **Un objeto por espacio, sin apilamiento.** Se permiten varios objetos del mismo tipo si tienen `pickup_uid` distinto.
3. **Duplicados** bloqueados por `uid` de instancia física, no por tipo de objeto.
4. **Peso transportado** modifica velocidad y consumo mediante las fórmulas aprobadas:
   - velocidad: `1 − 0.35 × ratio`;
   - consumo: `1 + 0.60 × ratio`.
5. **Descanso explícito** solo en la zona de descanso de `e01`; recupera resistencia y reduce fatiga sin recuperar hidratación ni energía.
6. **Portal y teletransporte:**
   - el portal `e01 → e02` no consume recursos, conserva inventario y suma la distancia omitida;
   - el teletransporte intraescenario `T` conserva el contrato existente de avance efectivo y cancela el descanso;
   - el descanso también se cancela por movimiento, salida de zona o cambio de escenario.
7. **Panel XR bajo demanda:** se abre delante de la cámara con `look_at` en el momento de abrirse y queda anclado al mundo; no es hijo de `XRCamera3D` ni modifica su rotación.
8. **Persistencia de sesión:** objetos recogidos y soltados se conservan durante toda la sesión, incluso al regenerar escenarios. No se añade guardado en disco.

## 4. Arquitectura implementada

| Capa | Archivos principales | Responsabilidad |
| :--- | :--- | :--- |
| Catálogo | `scripts/inventario/item_definition.gd`, `item_catalog.gd`, `recursos/objetos/catalogo_objetos.tres` | Definición de los 7 objetos, pesos, efectos, iconos y modelos |
| Inventario | `scripts/inventario/inventory_model.gd` | 6 espacios, peso máximo, duplicados, selección, eliminación y rechazos |
| Estado de sesión | `scripts/inventario/world_item_state.gd` | UIDs recogidos y objetos soltados por escenario |
| Supervivencia | `scripts/simulacion/survival_config.gd`, `recursos/config/supervivencia.tres`, `scripts/simulacion/player_condition.gd` | Indicadores, desgaste, descanso, peso, consumo y transición de portal |
| Mundo e interacción | `scripts/interaccion/world_item.gd`, `interaction_detector.gd`, `rest_station.gd`, `scripts/entorno/teleport_portal.gd` | Objetos recolectables, detección contextual y estaciones |
| Orquestación | `scripts/nucleo/main_controller.gd` | Recogida atómica, consumo, soltado seguro, descanso, portal, persistencia y enrutado de entrada |
| Jugador híbrido | `scripts/jugador/hybrid_player.gd` | Movimiento detenido en descanso, señales de acción, controles XR y teletransporte |
| UI 2D/táctil | `escenas/ui/hud_basico.tscn`, `scripts/ui/hud_basico.gd` | Indicadores, inventario, iconos, avisos, feedback y botones táctiles |
| Panel XR | `scripts/xr/xr_survival_panel.gd` | Panel 3D bajo demanda anclado al mundo |
| Escenas | `escenas/main.tscn`, `escenas/entorno/estacion_hidratacion.tscn`, `estacion_descanso.tscn`, `escenas/objetos/*.tscn` | Integración y modelos low-poly |

## 5. Catálogo de objetos

| Objeto | ID | Peso | Hidratación | Energía | Consumible | Icono | Modelo |
| :--- | :--- | ---: | ---: | ---: | :---: | :--- | :--- |
| Agua | `agua` | 0.50 kg | +25 | 0 | Sí | `recursos/objetos/iconos/agua.svg` | `escenas/entorno/botella_agua.tscn` (reutilizado) |
| Manzana | `manzana` | 0.20 kg | +5 | +15 | Sí | `recursos/objetos/iconos/manzana.svg` | `escenas/objetos/modelo_manzana.tscn` |
| Sándwich | `sandwich` | 0.30 kg | 0 | +30 | Sí | `recursos/objetos/iconos/sandwich.svg` | `escenas/objetos/modelo_sandwich.tscn` |
| Bebida isotónica | `bebida_isotonica` | 0.60 kg | +20 | +10 | Sí | `recursos/objetos/iconos/bebida_isotonica.svg` | `escenas/objetos/modelo_bebida_isotonica.tscn` |
| Botiquín | `botiquin` | 0.50 kg | 0 | 0 | No | `recursos/objetos/iconos/botiquin.svg` | `escenas/objetos/modelo_botiquin.tscn` |
| Botella de agua grande | `agua_grande` | 1.50 kg | +60 | 0 | Sí | `recursos/objetos/iconos/agua_grande.svg` | `escenas/objetos/modelo_agua_grande.tscn` |
| Kit de suministros | `kit_suministros` | 2.50 kg | 0 | 0 | No | `recursos/objetos/iconos/kit_suministros.svg` | `escenas/objetos/modelo_kit_suministros.tscn` |

## 6. Estación de hidratación (`e02`) y casos límite

La estación `Estacion_e02` contiene **11 suministros** con UIDs estables:

| Tipo | Cantidad | Peso unitario | Subtotal |
| :--- | ---: | ---: | ---: |
| Kit de suministros | 2 | 2.50 kg | 5.00 kg |
| Botella de agua grande | 2 | 1.50 kg | 3.00 kg |
| Agua | 2 | 0.50 kg | 1.00 kg |
| Manzana | 2 | 0.20 kg | 0.40 kg |
| Sándwich | 2 | 0.30 kg | 0.60 kg |
| Bebida isotónica | 1 | 0.60 kg | 0.60 kg |
| **Total** | **11** | — | **11.60 kg** |

Casos demostrables con los datos reales de la estación:

- **Límite de peso:** 2 kits + 2 botellas grandes = `8.00 kg` exactos en 4 espacios; el quinto objeto se rechaza por sobrepeso aunque queden 2 espacios.
- **Límite de espacios:** 2 aguas + 2 manzanas + 2 sándwiches = `2.00 kg` en 6 espacios; la bebida isotónica se rechaza por mochila llena aunque sobre peso.
- **Duplicados:** el mismo `pickup_uid` no puede recogerse dos veces; dos instancias del mismo tipo con UID distinto sí.
- **Soltado seguro:** usa raycast físico descendente, exige normal caminable (`normal.y ≥ 0.7`), respeta límites del escenario y evita solapar objetos cercanos.
- **Persistencia:** lo recogido no reaparece al regenerar; lo soltado se restaura en el escenario y puede recogerse de nuevo. El botiquín existe en catálogo, pero no tiene suministro físico en `e02`.

## 7. Controles

| Acción | PC | Táctil | WebXR (mapeo previsto) |
| :--- | :--- | :--- | :--- |
| Interactuar / recoger / portal / descanso | `E` | Botón Interactuar | Derecho `trigger_click` / `ax_button` |
| Abrir/cerrar inventario | `I` | Botón Abrir/Cerrar mochila | Izquierdo `ax_button` |
| Seleccionar espacio | `1–6` | Botones de espacio del HUD | Izquierdo `by_button` (ciclo) |
| Consumir | `F` | Botón Consumir | Izquierdo `trigger_click` |
| Soltar | `G` | Botón Soltar | Izquierdo `grip_click` |
| Teletransporte intraescenario | `T` | Botón Avance | Derecho `by_button` |
| Panel XR | — | — | Izquierdo `ax_button` |
| Depuración física | `F3` | — | — |

> Los nombres de botones XR siguen el contrato existente del prototipo (`trigger_click`, `ax_button`, `by_button`, `grip_click`, vector `primary`). Su comprobación en hardware Meta Quest real queda **pendiente**.

## 8. Criterios de aceptación y verificación

| Criterio | Evidencia |
| :--- | :--- |
| Catálogo, pesos, efectos, iconos SVG y modelos instanciables | `test_fase3_inventario.gd` (110 PASS) |
| Inventario de 6 espacios, `8.0 kg`, un objeto por espacio, UIDs | `test_fase3_inventario.gd`; integración B/C |
| Indicadores `0–100`, desgaste, descanso explícito, fórmulas de peso | `test_fase3_supervivencia.gd` (58 PASS) |
| Interacción, estación de 11 suministros, límites, soltado y persistencia | `test_fase3_integracion.gd` (182 PASS) |
| Descanso en zona, cancelaciones y portal sin desgaste | Integración A; supervivencia |
| HUD, avisos textuales/símbolos, panel XR y controles sin teclado | Integración A/B/C |
| Sin regresiones de Fase 1, física ni datos | Suites 24/24, 24/24 y Python 4/4; `docs/` y `geodata/` sin diff |

## 9. Fuera de alcance / pendiente

- Confirmación visual interactiva con `F5` y navegador real.
- Validación táctil en dispositivo Android físico.
- Validación WebXR en Meta Quest físico y confirmación de los nombres de acciones del runtime.
- Publicación en GitHub Pages, fusión con `main` y etiquetado de release: requieren autorización posterior.
