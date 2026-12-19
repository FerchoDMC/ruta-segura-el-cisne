class_name InventoryModel
extends RefCounted

## Inventario de espacios fijos: un objeto por espacio y sin apilamiento en v0.3.0.
## Las ranuras conservan su indice al vaciarse para que la seleccion sea predecible.

signal inventory_changed
signal selection_changed(index: int)
signal operation_rejected(reason: String)

const REASON_OK := "ok"
const REASON_INVALID_ITEM := "invalid_item"
const REASON_DUPLICATE := "duplicate_instance"
const REASON_NO_SLOTS := "no_slots"
const REASON_OVERWEIGHT := "overweight"
const REASON_EMPTY_SLOT := "empty_slot"
const REASON_INVALID_SLOT := "invalid_slot"

var catalog: ItemCatalog = null
var slot_count: int = 6
var max_weight_kg: float = 8.0
var slots: Array[Dictionary] = []
var selected_index: int = 0

var _local_uid_counter: int = 0


func _init(p_catalog: ItemCatalog, p_slot_count: int = 6, p_max_weight_kg: float = 8.0) -> void:
	catalog = p_catalog
	slot_count = maxi(1, p_slot_count)
	max_weight_kg = maxf(0.0, p_max_weight_kg)
	_initialize_slots()


func _initialize_slots() -> void:
	slots.clear()
	for _i in range(slot_count):
		slots.append({})
	selected_index = 0


func get_occupied_count() -> int:
	var count: int = 0
	for slot in slots:
		if not slot.is_empty():
			count += 1
	return count


func get_free_slots() -> int:
	return slot_count - get_occupied_count()


func find_first_empty_slot() -> int:
	for i in range(slots.size()):
		if slots[i].is_empty():
			return i
	return -1


func has_instance(pickup_uid: String) -> bool:
	if pickup_uid.is_empty():
		return false
	for slot in slots:
		if not slot.is_empty() and str(slot.get("uid", "")) == pickup_uid:
			return true
	return false


func get_slot(index: int) -> Dictionary:
	if index < 0 or index >= slots.size():
		return {}
	return slots[index]


func get_selected_item() -> Dictionary:
	return get_slot(selected_index)


func get_definition_for_slot(index: int) -> ItemDefinition:
	var slot := get_slot(index)
	if slot.is_empty() or catalog == null:
		return null
	return catalog.get_item(str(slot.get("item_id", "")))


func get_selected_definition() -> ItemDefinition:
	return get_definition_for_slot(selected_index)


func get_carried_weight_kg() -> float:
	var total: float = 0.0
	for slot in slots:
		if slot.is_empty() or catalog == null:
			continue
		var definition := catalog.get_item(str(slot.get("item_id", "")))
		if definition != null:
			total += maxf(0.0, definition.unit_weight_kg)
	return total


func can_add_item(item_id: String, pickup_uid: String = "") -> Dictionary:
	if catalog == null:
		return _rejection(REASON_INVALID_ITEM, "Catalogo de objetos no disponible.")
	var definition := catalog.get_item(item_id)
	if definition == null or not definition.is_valid():
		return _rejection(REASON_INVALID_ITEM, "Objeto desconocido: %s" % item_id)
	if not pickup_uid.is_empty() and has_instance(pickup_uid):
		return _rejection(REASON_DUPLICATE, "Este objeto ya fue recogido.")
	var free_slot := find_first_empty_slot()
	if free_slot < 0:
		return _rejection(REASON_NO_SLOTS, "Mochila llena: no hay espacios disponibles.")
	var current_weight := get_carried_weight_kg()
	var projected_weight := current_weight + maxf(0.0, definition.unit_weight_kg)
	if projected_weight > max_weight_kg + 0.0001:
		var rejection := _rejection(
			REASON_OVERWEIGHT,
			"Exceso de peso: %.2f / %.2f kg." % [projected_weight, max_weight_kg]
		)
		rejection["current_weight_kg"] = current_weight
		rejection["projected_weight_kg"] = projected_weight
		rejection["max_weight_kg"] = max_weight_kg
		rejection["definition"] = definition
		return rejection
	return {
		"ok": true,
		"reason": REASON_OK,
		"slot": free_slot,
		"definition": definition,
		"current_weight_kg": current_weight,
		"projected_weight_kg": projected_weight,
		"max_weight_kg": max_weight_kg,
	}


func add_item(item_id: String, pickup_uid: String = "") -> Dictionary:
	var check := can_add_item(item_id, pickup_uid)
	if not bool(check.get("ok", false)):
		operation_rejected.emit(str(check.get("reason", REASON_INVALID_ITEM)))
		return check

	var slot_index: int = int(check.get("slot", -1))
	var uid: String = pickup_uid
	if uid.is_empty():
		_local_uid_counter += 1
		uid = "local_%d" % _local_uid_counter

	var selection_was_empty: bool = get_slot(selected_index).is_empty()
	slots[slot_index] = {"uid": uid, "item_id": item_id}
	check["slot"] = slot_index
	check["uid"] = uid
	check["projected_weight_kg"] = get_carried_weight_kg()
	inventory_changed.emit()

	if selection_was_empty and selected_index != slot_index:
		selected_index = slot_index
		selection_changed.emit(selected_index)
	return check


func remove_at(index: int, reason: String = "") -> Dictionary:
	if index < 0 or index >= slots.size():
		operation_rejected.emit(REASON_INVALID_SLOT)
		return {"ok": false, "reason": REASON_INVALID_SLOT, "message": "Espacio de inventario invalido."}
	if slots[index].is_empty():
		operation_rejected.emit(REASON_EMPTY_SLOT)
		return {"ok": false, "reason": REASON_EMPTY_SLOT, "message": "El espacio seleccionado esta vacio."}

	var item: Dictionary = slots[index].duplicate(true)
	var definition: ItemDefinition = catalog.get_item(str(item.get("item_id", ""))) if catalog != null else null
	slots[index] = {}
	inventory_changed.emit()
	return {
		"ok": true,
		"reason": reason if not reason.is_empty() else REASON_OK,
		"slot": index,
		"item": item,
		"item_id": str(item.get("item_id", "")),
		"uid": str(item.get("uid", "")),
		"definition": definition,
	}


func remove_selected(reason: String = "") -> Dictionary:
	return remove_at(selected_index, reason)


func select_slot(index: int) -> bool:
	if index < 0 or index >= slots.size():
		return false
	var changed := selected_index != index
	selected_index = index
	if changed:
		selection_changed.emit(selected_index)
	return true


func cycle_selection(direction: int = 1) -> int:
	if slot_count <= 0:
		return selected_index
	var step := 1 if direction >= 0 else -1
	var candidate := selected_index
	for _i in range(slot_count):
		candidate = posmod(candidate + step, slot_count)
		if not slots[candidate].is_empty():
			select_slot(candidate)
			return selected_index
	# Sin objetos: recorre todos los espacios igualmente.
	select_slot(posmod(selected_index + step, slot_count))
	return selected_index


func get_slots_snapshot() -> Array[Dictionary]:
	return slots.duplicate(true)


func _rejection(reason: String, message: String) -> Dictionary:
	return {"ok": false, "reason": reason, "message": message}
