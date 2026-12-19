class_name TeleportPortal
extends Node3D

## Portal de ruta reutilizable que conecta escenarios y evita doble conteo de distancia.

signal portal_activated(link_id: String, target_scenario_id: String)
signal player_proximity_changed(in_range: bool, prompt_text: String)

@export var link_id: String = "lnk_01"
@export var target_scenario_id: String = "e02"
@export var target_name: String = "Punto 2"
@export var represented_distance_m: float = 1596.091
@export var portal_color: Color = Color("#38BDF8")

@onready var area: Area3D = $Area3D
@onready var disc_mesh: MeshInstance3D = $CirculoSuelo
@onready var info_label: Label3D = $InfoLabel3D

var _player_inside: bool = false
var _locked: bool = false


func _ready() -> void:
	add_to_group("interactables")
	area.body_entered.connect(_on_body_entered)
	area.body_exited.connect(_on_body_exited)
	_apply_visuals()


func can_interact() -> bool:
	return visible and not _locked and _player_inside and not is_queued_for_deletion()


func get_interaction_point() -> Vector3:
	return global_position + Vector3.UP * 1.0


func get_interaction_priority() -> int:
	return 0


func get_interaction_prompt() -> String:
	return "[E] Cruzar portal hacia %s (%.0f m representados)" % [target_name, represented_distance_m]


func get_interaction_key() -> String:
	return "portal_" + link_id


func configure_from_link(link_dict: Dictionary) -> void:
	link_id = str(link_dict.get("link_id", "lnk_01"))
	target_scenario_id = str(link_dict.get("to_event_id", "e02"))
	target_name = str(link_dict.get("to_name", "Punto 2"))
	represented_distance_m = float(link_dict.get("omitted_distance_nominal_m", 0.0))
	portal_color = Color(str(link_dict.get("portal_color", "#38BDF8")))
	_locked = false
	_player_inside = false
	if is_node_ready():
		_apply_visuals()


func set_locked(locked: bool) -> void:
	_locked = locked


func try_activate() -> bool:
	if _locked or not _player_inside:
		return false
	_locked = true
	portal_activated.emit(link_id, target_scenario_id)
	return true


func _apply_visuals() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = portal_color
	mat.emission_enabled = true
	mat.emission = portal_color
	mat.emission_energy_multiplier = 0.85
	mat.roughness = 0.3
	disc_mesh.material_override = mat

	info_label.text = "PORTAL -> %s\nDistancia representada: %.0f m\n[E] o [Tocar] para cruzar" % [
		target_name,
		represented_distance_m
	]


func _on_body_entered(body: Node3D) -> void:
	if body is CharacterBody3D:
		_player_inside = true
		player_proximity_changed.emit(true, "[E] Cruzar portal hacia %s (%.0f m)" % [target_name, represented_distance_m])


func _on_body_exited(body: Node3D) -> void:
	if body is CharacterBody3D:
		_player_inside = false
		player_proximity_changed.emit(false, "")
