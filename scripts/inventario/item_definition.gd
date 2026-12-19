class_name ItemDefinition
extends Resource

## Definicion de un objeto recolectable. No contiene estado de partida.


@export var item_id: String = ""
@export var display_name: String = ""
@export_multiline var description: String = ""
@export var category: String = "general"
@export_range(0.0, 100.0, 0.01) var unit_weight_kg: float = 0.0
@export var icon: Texture2D = null
@export var model_scene: PackedScene = null
@export var hydration_delta: float = 0.0
@export var energy_delta: float = 0.0
@export var consumable: bool = false
@export var droppable: bool = true


func is_valid() -> bool:
	return not item_id.is_empty() and not display_name.is_empty() and unit_weight_kg >= 0.0
