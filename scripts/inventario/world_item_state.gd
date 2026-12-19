class_name WorldItemState
extends RefCounted

## Estado de sesion de objetos del mundo: evita duplicar recogidas y conserva objetos soltados.

var collected_uids: Dictionary = {}
var dropped_by_scenario: Dictionary = {}


func mark_collected(pickup_uid: String) -> void:
	if pickup_uid.is_empty():
		return
	collected_uids[pickup_uid] = true
	for scenario_id in dropped_by_scenario.keys():
		var kept: Array = []
		for record in dropped_by_scenario[scenario_id]:
			if str(record.get("uid", "")) != pickup_uid:
				kept.append(record)
		dropped_by_scenario[scenario_id] = kept


func is_collected(pickup_uid: String) -> bool:
	return collected_uids.has(pickup_uid)


func register_drop(scenario_id: String, record: Dictionary) -> void:
	if not dropped_by_scenario.has(scenario_id):
		dropped_by_scenario[scenario_id] = []
	var records: Array = dropped_by_scenario[scenario_id]
	records.append(record.duplicate(true))
	dropped_by_scenario[scenario_id] = records


func get_drops_for_scenario(scenario_id: String) -> Array:
	if not dropped_by_scenario.has(scenario_id):
		return []
	return (dropped_by_scenario[scenario_id] as Array).duplicate(true)


func get_dropped_count(scenario_id: String) -> int:
	return get_drops_for_scenario(scenario_id).size()
