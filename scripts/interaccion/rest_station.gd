class_name RestStation
extends Area3D

## Zona interactiva de descanso. Solo habilita la accion explicita cuando el jugador esta dentro.

signal player_proximity_changed(inside: bool)

var _player_inside: bool = false
var _resting_active: bool = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	add_to_group("interactables")
	add_to_group("rest_stations")
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)


func is_player_inside() -> bool:
	return _player_inside


func set_resting_active(active: bool) -> void:
	_resting_active = active


func can_interact() -> bool:
	return _player_inside and not is_queued_for_deletion()


func get_interaction_point() -> Vector3:
	return global_position + Vector3.UP * 0.9


func get_interaction_priority() -> int:
	return 10


func get_interaction_prompt() -> String:
	if _resting_active:
		return "[E] Finalizar descanso"
	return "[E] Iniciar descanso (recupera resistencia y reduce fatiga)"


func get_interaction_key() -> String:
	return "rest_" + str(get_instance_id()) + ("_active" if _resting_active else "_idle")


func _on_body_entered(body: Node3D) -> void:
	if not (body is CharacterBody3D):
		return
	_player_inside = true
	player_proximity_changed.emit(true)


func _on_body_exited(body: Node3D) -> void:
	if not (body is CharacterBody3D):
		return
	_player_inside = false
	player_proximity_changed.emit(false)
