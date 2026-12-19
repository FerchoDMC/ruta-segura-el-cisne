class_name WorldItem
extends Area3D

## Objeto fisico recolectable del escenario. Su identidad unica (pickup_uid) evita duplicados.

const CATALOG: ItemCatalog = preload("res://recursos/objetos/catalogo_objetos.tres")

@export var item_id: String = ""
@export var pickup_uid: String = ""
@export var scenario_id: String = ""
@export var model_scale: float = 1.0

var collected: bool = false
var _definition: ItemDefinition = null
var _model_root: Node3D = null


func _ready() -> void:
	collision_layer = 0
	collision_mask = 0
	monitoring = false
	monitorable = false
	if not is_in_group("interactables"):
		add_to_group("interactables")
	_ensure_model()


func configure(p_item_id: String, p_pickup_uid: String, p_scenario_id: String = "", p_model_scale: float = 1.0) -> void:
	item_id = p_item_id
	pickup_uid = p_pickup_uid
	scenario_id = p_scenario_id
	model_scale = p_model_scale
	_definition = null
	if is_inside_tree():
		_ensure_model()


func get_definition() -> ItemDefinition:
	if _definition == null or _definition.item_id != item_id:
		_definition = CATALOG.get_item(item_id)
	return _definition


func _ensure_model() -> void:
	var definition := get_definition()
	if definition == null:
		push_warning("WorldItem: objeto '%s' no existe en el catalogo." % item_id)
		return
	if _model_root == null and definition.model_scene != null:
		_model_root = Node3D.new()
		_model_root.name = "Modelo"
		_model_root.scale = Vector3.ONE * maxf(0.1, model_scale)
		add_child(_model_root)
		_model_root.add_child(definition.model_scene.instantiate())


func can_interact() -> bool:
	return not collected and not is_queued_for_deletion() and get_definition() != null


func get_interaction_point() -> Vector3:
	return global_position + Vector3.UP * 0.12


func get_interaction_priority() -> int:
	return 5


func get_interaction_prompt() -> String:
	var definition := get_definition()
	if definition == null:
		return "[E] Recoger objeto"
	return "[E] Recoger %s (%.2f kg)" % [definition.display_name, definition.unit_weight_kg]


func get_interaction_key() -> String:
	return pickup_uid


func mark_collected() -> void:
	collected = true
	remove_from_group("interactables")
	visible = false
