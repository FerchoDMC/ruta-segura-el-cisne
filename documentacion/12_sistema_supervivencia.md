# 12 — Sistema de Supervivencia (`v0.3.0-dev`)

> Los indicadores y fórmulas son **mecánicas de juego** para el prototipo; no representan un modelo fisiológico clínico.

## 1. Estado del jugador

Clase: `PlayerCondition` (`scripts/simulacion/player_condition.gd`, `RefCounted`). Parámetros centralizados en `SurvivalConfig` (`recursos/config/supervivencia.tres`).

| Indicador | Inicial | Rango | Notas |
| :--- | ---: | :--- | :--- |
| Resistencia (`stamina`) | 100 | 0–100 | Desciende por distancia; se recupera solo con descanso explícito |
| Hidratación (`hydration`) | 70 | 0–100 | Desciende por distancia; se recupera con bebidas |
| Energía (`energy`) | 75 | 0–100 | Desciende por distancia; se recupera con alimentos |
| Fatiga (`fatigue`) | 0 | 0–100 | Aumenta por distancia; disminuye solo con descanso explícito |

Estado adicional: inventario integrado (`inventory`), peso `carried_weight_kg`, `is_resting`, `current_scenario_id`, `current_geo_km`, `walked_distance_m`, `portal_skipped_distance_m`, `virtual_distance_m`.

## 2. Configuración (`SurvivalConfig`)

Archivo: `recursos/config/supervivencia.tres`.

| Grupo | Parámetro | Valor |
| :--- | :--- | ---: |
| Estado inicial | `initial_stamina` / `initial_hydration` / `initial_energy` / `initial_fatigue` | 100 / 70 / 75 / 0 |
| Rango | `max_stat_value` | 100 |
| Inventario | `inventory_slots` / `max_carried_weight_kg` | 6 / 8.0 kg |
| Desgaste por metro efectivo | `stamina_drain_per_meter` | 0.45 |
| | `slope_stamina_factor_per_percent` | 0.04 |
| | `hydration_drain_per_meter` | 0.025 |
| | `energy_drain_per_meter` | 0.02 |
| | `fatigue_gain_per_meter` | 0.03 |
| Descanso explícito | `rest_stamina_recovery_per_sec` | 6.5 / s |
| | `rest_fatigue_recovery_per_sec` | 4.0 / s |
| Peso transportado | `weight_speed_penalty_at_max` | 0.35 |
| | `weight_consumption_increase_at_max` | 0.60 |
| Resistencia baja | `exhaustion_stamina_threshold` | 15 |
| | `exhaustion_speed_multiplier` | 0.60 |
| Avisos | `low_hydration_warning` / `low_energy_warning` | 25 / 25 |

Todos los valores son editables en el recurso `.tres` o mediante una instancia de `SurvivalConfig` inyectada en `PlayerCondition.new(config, catalogo)`.

## 3. Fórmulas de peso

Con `ratio = clamp(peso_transportado / peso_maximo, 0, 1)`:

- multiplicador de velocidad: `M_vel = 1 − 0.35 × ratio`
- multiplicador de consumo: `M_cons = 1 + 0.60 × ratio`

Ejemplos verificados:

| Carga | `ratio` | `M_vel` | `M_cons` | Velocidad resultante (base 3.2 m/s) |
| :--- | ---: | ---: | ---: | ---: |
| 0.0 kg | 0.0 | 1.000 | 1.00 | 3.20 m/s |
| 4.0 kg | 0.5 | 0.825 | 1.30 | 2.64 m/s |
| 8.0 kg | 1.0 | 0.650 | 1.60 | 2.08 m/s |

La velocidad efectiva de locomoción es `3.2 m/s × M_vel`. Si la resistencia es menor que `15`, se multiplica además por `0.60`; con carga máxima y resistencia baja el multiplicador combinado es `0.65 × 0.60 = 0.39`. `get_speed_multiplier()` limita el resultado a `[0.1, 1.0]`.

## 4. Desgaste por distancia efectiva

Al recorrer `d` metros en un paso de locomoción con pendiente positiva `s` (%):

- `factor_pendiente = 1 + max(0, s) × 0.04`
- `Δresistencia = d × 0.45 × factor_pendiente × M_cons`
- `Δhidratación = d × 0.025 × M_cons`
- `Δenergía = d × 0.02 × M_cons`
- `Δfatiga = d × 0.03 × factor_pendiente × M_cons`

Los cuatro indicadores se limitan a `0–100`. Ejemplos verificados:

- 10 m sin carga y sin pendiente: `−4.50` resistencia.
- 10 m con `8.0 kg` y sin pendiente: `−7.20` resistencia (×1.60).
- El desgaste depende de la distancia recorrida y de la configuración, no del número de FPS: 1.2 m repartidos en 120 pasos (60 FPS simulados) o en 30 pasos (15 FPS simulados) producen los mismos indicadores.

**Sin recuperación pasiva:** si no hay desplazamiento ni descanso activo, resistencia y fatiga no cambian; hidratación y energía tampoco. Con `step_meters <= 0.001` y `is_resting = false` no se aplica desgaste.

## 5. Descanso explícito

- Se inicia únicamente con interacción `E` (o botón táctil/XR equivalente) dentro de `ZonaDescanso` de `Estacion_e01`.
- Solo es posible un descanso activo a la vez (`start_resting()` devuelve `false` si ya está activo).
- Mientras `is_resting` es verdadero y el bucle de física entrega `delta`:
  - `resistencia += 6.5 × delta`
  - `fatiga −= 4.0 × delta`
  - ambas limitadas a `0–100`.
- **No** recupera hidratación ni energía.
- Durante el descanso la locomoción del jugador se detiene (`move_input = Vector2.ZERO` en `HybridPlayer`).
- Cancelaciones verificadas:
  - pulsar movimiento (teclado, táctil o XR) cancela el descanso;
  - salir de la zona de descanso lo cancela;
  - teletransporte intraescenario `T` / botón XR lo cancela;
  - cruzar el portal lo cancela y conserva el estado sin desgaste.
- Independencia de FPS: 1 s simulado en 120 pasos de `1/120 s` o en 6 pasos de `1/6 s` produce el mismo resultado.

## 6. Consumo de objetos

`PlayerCondition.consume_selected()` retira el objeto seleccionado solo si es consumible y aplica los efectos con tope 100, devolviendo valores antes/después y ganancia efectiva.

| Objeto | Efecto nominal | Comportamiento con tope |
| :--- | :--- | :--- |
| Agua | Hidratación +25 | Ej.: 98 → 100, ganancia efectiva +2 |
| Manzana | Hidratación +5, Energía +15 | Aplica ambos |
| Sándwich | Energía +30 | Ej.: 95 → 100, ganancia efectiva +5 |
| Bebida isotónica | Hidratación +20, Energía +10 | Aplica ambos |
| Botella de agua grande | Hidratación +60 | Respeta tope 100 |
| Botiquín | No consumible | Se conserva en inventario y no altera indicadores |
| Kit de suministros | No consumible | Se conserva en inventario y no altera indicadores |

Un objeto consumido libera su espacio y actualiza el peso transportado. El feedback del HUD muestra el efecto real (incluido cuando el indicador ya estaba al máximo).

## 7. Portal, teletransporte y distancias

- **Avance a pie:** cada paso de locomoción efectiva suma a `walked_distance_m` y a `virtual_distance_m`, y aplica el desgaste de la sección 4.
- **Portal `e01 → e02` (`apply_portal_transition`):**
  - cancela descanso activo;
  - conserva resistencia, hidratación, energía, fatiga, inventario y peso;
  - no modifica `walked_distance_m`;
  - suma la distancia omitida a `portal_skipped_distance_m` y a `virtual_distance_m`;
  - actualiza `current_scenario_id` y `current_geo_km`;
  - el salto del portal no consume recursos.
- **Teletransporte intraescenario (`T`):** mantiene el contrato previo de avance efectivo: desplaza al jugador y aplica el desgaste correspondiente a la distancia avanzada; cancela descanso.
- Identidad conservada: `virtual_distance_m = walked_distance_m + portal_skipped_distance_m`, sin doble conteo.

## 8. Avisos y feedback

- Hidratación `≤ 25`: aviso textual `! HIDRATACION BAJA`.
- Energía `≤ 25`: aviso textual `! ENERGIA BAJA`.
- Descanso activo: `>> DESCANSO ACTIVO | Recuperando resistencia | Fatiga disminuyendo | [E] Finalizar`.
- Los avisos se muestran en HUD 2D y en el panel XR.
- El HUD informa peso, porcentaje de carga y multiplicador de velocidad, además de mensajes contextuales de recogida, rechazo, consumo, soltado y portal.

## 9. Evidencia de pruebas

- `tests/test_fase3_supervivencia.gd`: **58 PASS / 0 FAIL**. Valores iniciales y límites, fórmulas de peso, efecto del peso en desgaste y velocidad, penalización por resistencia baja, independencia de FPS en movimiento y descanso, ausencia de recuperación pasiva, descanso explícito, consumo con topes, portal sin desgaste y configurabilidad.
- `tests/test_fase3_integracion.gd`: **182 PASS / 0 FAIL**. Descanso en zona real, recuperación en tiempo real, cancelación por movimiento/salida/teletransporte/portal, conservación de estado e inventario al cruzar el portal, avisos HUD/XR.
- Regresión: `test_fase1_godot.gd` 24/24 y `test_fisica_hotfix11.gd` 24/24.
