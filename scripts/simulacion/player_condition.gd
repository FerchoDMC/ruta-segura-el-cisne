class_name PlayerCondition
extends RefCounted

## Estado fisico y de supervivencia del jugador, desacoplado de renderizado y entrada.
## Todos los parametros son mecanicas de juego; no constituyen un modelo fisiologico clinico.

signal condition_changed
signal rest_changed(active: bool)

const DEFAULT_CONFIG: SurvivalConfig = preload("res://recursos/config/supervivencia.tres")
const DEFAULT_CATALOG: ItemCatalog = preload("res://recursos/objetos/catalogo_objetos.tres")

var config: SurvivalConfig = null
var inventory: InventoryModel = null

var stamina: float = 100.0
var hydration: float = 70.0
var energy: float = 75.0
var fatigue: float = 0.0
var carried_weight_kg: float = 0.0
var is_resting: bool = false

var walked_distance_m: float = 0.0
var portal_skipped_distance_m: float = 0.0
var virtual_distance_m: float = 0.0

var current_scenario_id: String = "e01"
var current_geo_km: float = 2.8703


func _init(p_config: SurvivalConfig = null, p_catalog: ItemCatalog = null) -> void:
	config = p_config if p_config != null else DEFAULT_CONFIG
	var catalog: ItemCatalog = p_catalog if p_catalog != null else DEFAULT_CATALOG
	inventory = InventoryModel.new(catalog, config.inventory_slots, config.max_carried_weight_kg)
	inventory.inventory_changed.connect(_on_inventory_changed)
	inventory.selection_changed.connect(_on_inventory_selection_changed)
	stamina = _clamp_stat(config.initial_stamina)
	hydration = _clamp_stat(config.initial_hydration)
	energy = _clamp_stat(config.initial_energy)
	fatigue = _clamp_stat(config.initial_fatigue)
	carried_weight_kg = inventory.get_carried_weight_kg()


func _clamp_stat(value: float) -> float:
	return clampf(value, 0.0, config.max_stat_value)


func apply_locomotion_step(step_meters: float, slope_pct: float, delta: float = 0.0) -> void:
	if is_resting:
		apply_rest_step(delta)
		return
	if step_meters <= 0.001:
		return

	walked_distance_m += step_meters
	virtual_distance_m += step_meters

	var slope_factor: float = 1.0 + maxf(0.0, slope_pct) * config.slope_stamina_factor_per_percent
	var weight_consumption := get_weight_consumption_multiplier()
	var stamina_drain: float = step_meters * config.stamina_drain_per_meter * slope_factor * weight_consumption
	var hydration_drain: float = step_meters * config.hydration_drain_per_meter * weight_consumption
	var energy_drain: float = step_meters * config.energy_drain_per_meter * weight_consumption
	var fatigue_gain: float = step_meters * config.fatigue_gain_per_meter * slope_factor * weight_consumption

	stamina = _clamp_stat(stamina - stamina_drain)
	hydration = _clamp_stat(hydration - hydration_drain)
	energy = _clamp_stat(energy - energy_drain)
	fatigue = _clamp_stat(fatigue + fatigue_gain)
	condition_changed.emit()


func apply_rest_step(delta: float) -> void:
	if not is_resting or delta <= 0.0:
		return
	stamina = _clamp_stat(stamina + config.rest_stamina_recovery_per_sec * delta)
	fatigue = _clamp_stat(fatigue - config.rest_fatigue_recovery_per_sec * delta)
	condition_changed.emit()


func start_resting() -> bool:
	if is_resting:
		return false
	is_resting = true
	rest_changed.emit(true)
	condition_changed.emit()
	return true


func stop_resting() -> bool:
	if not is_resting:
		return false
	is_resting = false
	rest_changed.emit(false)
	condition_changed.emit()
	return true


func consume_selected() -> Dictionary:
	var selected: Dictionary = inventory.get_selected_item()
	if selected.is_empty():
		return {"ok": false, "reason": InventoryModel.REASON_EMPTY_SLOT, "message": "No hay objeto seleccionado."}
	var definition: ItemDefinition = inventory.get_selected_definition()
	if definition == null:
		return {"ok": false, "reason": InventoryModel.REASON_INVALID_ITEM, "message": "Objeto no valido."}
	if not definition.consumable:
		return {
			"ok": false,
			"reason": "not_consumable",
			"message": "%s no es consumible en esta fase." % definition.display_name,
			"definition": definition,
		}

	var hydration_before := hydration
	var energy_before := energy
	var removal: Dictionary = inventory.remove_selected("consume")
	if not bool(removal.get("ok", false)):
		return removal

	hydration = _clamp_stat(hydration + definition.hydration_delta)
	energy = _clamp_stat(energy + definition.energy_delta)
	condition_changed.emit()
	return {
		"ok": true,
		"reason": "consumed",
		"item_id": definition.item_id,
		"definition": definition,
		"slot": int(removal.get("slot", -1)),
		"uid": str(removal.get("uid", "")),
		"hydration_before": hydration_before,
		"energy_before": energy_before,
		"hydration_after": hydration,
		"energy_after": energy,
		"hydration_gain": hydration - hydration_before,
		"energy_gain": energy - energy_before,
	}


func apply_portal_transition(target_scenario_id: String, target_geo_km: float, omitted_meters: float) -> void:
	if is_resting:
		stop_resting()
	var safe_omitted: float = maxf(0.0, omitted_meters)
	# El tramo omitido no consume recursos ni modifica walked_distance_m.
	portal_skipped_distance_m += safe_omitted
	virtual_distance_m += safe_omitted
	current_scenario_id = target_scenario_id
	current_geo_km = target_geo_km
	condition_changed.emit()


func can_use_consumable(item_id: String) -> bool:
	for slot in inventory.slots:
		if slot.is_empty() or str(slot.get("item_id", "")) != item_id:
			continue
		var definition: ItemDefinition = inventory.catalog.get_item(item_id)
		return definition != null and definition.consumable
	return false


func get_load_ratio() -> float:
	if config.max_carried_weight_kg <= 0.0:
		return 0.0
	return clampf(carried_weight_kg / config.max_carried_weight_kg, 0.0, 1.0)


func get_weight_speed_multiplier() -> float:
	return 1.0 - config.weight_speed_penalty_at_max * get_load_ratio()


func get_weight_consumption_multiplier() -> float:
	return 1.0 + config.weight_consumption_increase_at_max * get_load_ratio()


func get_speed_multiplier() -> float:
	var multiplier := get_weight_speed_multiplier()
	if stamina < config.exhaustion_stamina_threshold:
		multiplier *= config.exhaustion_speed_multiplier
	return clampf(multiplier, 0.1, 1.0)


func _on_inventory_changed() -> void:
	carried_weight_kg = inventory.get_carried_weight_kg() if inventory != null else 0.0
	condition_changed.emit()


func _on_inventory_selection_changed(_index: int) -> void:
	condition_changed.emit()
