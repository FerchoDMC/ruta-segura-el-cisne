class_name InteractionDetector
extends Node

## Detecta el interactuable valido mas cercano dentro del alcance.
## No conoce teclado, tactil ni WebXR: solo emite el objetivo contextual actual.

signal target_changed(target: Node3D, prompt: String)

@export var max_reach_m: float = 2.6
@export var priority_bias_m: float = 0.75

var _player: Node3D = null
var _current_target: Node3D = null
var _current_prompt: String = ""
var _target_key: String = ""


func _ready() -> void:
	set_physics_process(true)


func setup(player: Node3D) -> void:
	_player = player
	refresh_now()


func get_current_target() -> Node3D:
	return _current_target


func _physics_process(_delta: float) -> void:
	refresh_target()


func refresh_now() -> void:
	refresh_target()


func refresh_target() -> void:
	var best_target: Node3D = null
	var best_prompt: String = ""
	var best_key: String = ""
	var best_score: float = INF

	if _player == null or not is_instance_valid(_player) or not is_inside_tree():
		_apply_target(null, "", "")
		return

	var origin: Vector3 = _player.global_position + Vector3(0.0, 1.1, 0.0)
	for candidate in get_tree().get_nodes_in_group("interactables"):
		if not (candidate is Node3D) or not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		if not candidate.has_method("can_interact") or not candidate.has_method("get_interaction_point"):
			continue
		if not bool(candidate.call("can_interact")):
			continue
		var point: Vector3 = candidate.call("get_interaction_point")
		var distance: float = origin.distance_to(point)
		if distance > max_reach_m:
			continue
		var priority: int = 0
		if candidate.has_method("get_interaction_priority"):
			priority = int(candidate.call("get_interaction_priority"))
		var score: float = distance - float(priority) * priority_bias_m
		if score >= best_score:
			continue
		best_target = candidate as Node3D
		best_score = score
		best_prompt = str(candidate.call("get_interaction_prompt")) if candidate.has_method("get_interaction_prompt") else "[E] Interactuar"
		best_key = str(candidate.call("get_interaction_key")) if candidate.has_method("get_interaction_key") else str(candidate.get_instance_id())

	_apply_target(best_target, best_prompt, best_key)


func _apply_target(target: Node3D, prompt: String, key: String) -> void:
	if target == _current_target and prompt == _current_prompt and key == _target_key:
		return
	_current_target = target
	_current_prompt = prompt
	_target_key = key
	target_changed.emit(_current_target, _current_prompt)
