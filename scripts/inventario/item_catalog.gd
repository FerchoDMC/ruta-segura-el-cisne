class_name ItemCatalog
extends Resource

## Catalogo de objetos indexado por identificador unico.


@export var items: Array[ItemDefinition] = []


func get_item(item_id: String) -> ItemDefinition:
	for definition in items:
		if definition != null and definition.item_id == item_id:
			return definition
	return null


func has_item(item_id: String) -> bool:
	return get_item(item_id) != null


func get_item_ids() -> PackedStringArray:
	var ids := PackedStringArray()
	for definition in items:
		if definition != null and not definition.item_id.is_empty():
			ids.append(definition.item_id)
	return ids
