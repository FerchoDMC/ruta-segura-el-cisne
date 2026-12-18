class_name PlayerCondition
extends RefCounted

## Estado basico del jugador desacoplado de renderizado y entrada.
## Los coeficientes de desgaste son parametros de jugabilidad, no predicciones fisiologicas reales.

signal condition_changed

var stamina: float = 100.0
var hydration: float = 100.0
var energy: float = 100.0
var fatigue: float = 0.0
var carried_weight_kg: float = 4.5

var walked_distance_m: float = 0.0
var portal_skipped_distance_m: float = 0.0
var virtual_distance_m: float = 0.0

var current_scenario_id: String = "e01"
var current_geo_km: float = 2.8703

## Contrato inicial para inventario y consumibles (sin logica completa de supervivencia aun)
var inventory_slots: Array[Dictionary] = [
	{"id": "agua_botella", "nombre": "Botella de agua", "cantidad": 1, "peso_kg": 0.6}
]

const STAMINA_DRAIN_PER_METER: float = 0.45
const STAMINA_RECOVERY_PER_SEC: float = 6.5


func apply_locomotion_step(step_meters: float, slope_pct: float, delta: float) -> void:
	if step_meters > 0.001:
		walked_distance_m += step_meters
		virtual_distance_m += step_meters
		var slope_factor: float = 1.0 + maxf(0.0, slope_pct) * 0.04
		var weight_factor: float = 1.0 + carried_weight_kg * 0.02
		var drain: float = step_meters * STAMINA_DRAIN_PER_METER * slope_factor * weight_factor
		stamina = clampf(stamina - drain, 0.0, 100.0)
	else:
		stamina = clampf(stamina + STAMINA_RECOVERY_PER_SEC * delta, 0.0, 100.0)
	condition_changed.emit()


func apply_portal_transition(target_scenario_id: String, target_geo_km: float, omitted_meters: float) -> void:
	var safe_omitted: float = maxf(0.0, omitted_meters)
	portal_skipped_distance_m += safe_omitted
	virtual_distance_m += safe_omitted
	current_scenario_id = target_scenario_id
	current_geo_km = target_geo_km
	condition_changed.emit()


func register_inventory_item(item: Dictionary) -> void:
	inventory_slots.append(item)
	condition_changed.emit()


func can_use_consumable(item_id: String) -> bool:
	for slot in inventory_slots:
		if slot.get("id", "") == item_id and int(slot.get("cantidad", 0)) > 0:
			return true
	return false


func get_speed_multiplier() -> float:
	return 0.6 if stamina < 15.0 else 1.0
