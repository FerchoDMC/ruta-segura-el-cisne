class_name MainController
extends Node3D

## Orquestador principal de la escena GPE S8 (e01 <-> e02 via lnk_01).

@onready var scenario_generator: ScenarioGenerator = $ScenarioGenerator
@onready var player: HybridPlayer = $jugador_hibrido
@onready var portal: TeleportPortal = $teleport_portal
@onready var hud: HudBasico = $hud_basico
@onready var webxr_manager: WebXRManager = $WebXRManager

@export var debug_physics_enabled: bool = false

var route_repo := RouteRepository.new()
var player_condition := PlayerCondition.new()
var safe_spawn_resolver := SafeSpawnResolver.new()
var current_scenario_dict: Dictionary = {}
var current_link_dict: Dictionary = {}
var last_spawn_resolution: Dictionary = {}
var _transition_in_progress: bool = false


func _ready() -> void:
	if not route_repo.load_all():
		hud.set_vr_status(false, "Error: no se pudieron cargar los datos GPX procesados.")
		return

	player.player_condition = player_condition
	player_condition.condition_changed.connect(_on_condition_changed)
	player.interact_requested.connect(_on_interact_requested)
	portal.portal_activated.connect(_on_portal_activated)
	portal.player_proximity_changed.connect(_on_portal_proximity_changed)

	hud.enter_vr_pressed.connect(func(): webxr_manager.enter_vr())
	hud.touch_move_changed.connect(func(v: Vector2): player.set_touch_move_input(v))
	hud.touch_interact_pressed.connect(_on_interact_requested)
	hud.touch_teleport_pressed.connect(func(): player.request_teleport())

	webxr_manager.vr_support_checked.connect(_on_vr_support_checked)
	webxr_manager.vr_session_changed.connect(_on_vr_session_changed)

	# Sincronizar estado inicial de VR (el signal ya pudo haber sido emitido en _ready de WebXRManager)
	var initial_message: String
	if webxr_manager.is_vr_supported():
		initial_message = "WebXR immersive-vr disponible. Pulse 'Entrar en RV'."
	else:
		initial_message = "Modo ventana activo (escritorio). WebXR disponible en exportacion Web HTTPS."
	_on_vr_support_checked(webxr_manager.is_vr_supported(), initial_message)

	await _load_scenario("e01")


func _load_scenario(scenario_id: String) -> void:
	current_scenario_dict = route_repo.get_scenario(scenario_id)
	if current_scenario_dict.is_empty():
		push_error("MainController: escenario no encontrado: %s" % scenario_id)
		return

	var gpx_info: Dictionary = current_scenario_dict.get("gpx", {})
	player_condition.current_scenario_id = scenario_id
	player_condition.current_geo_km = float(gpx_info.get("route_dist_m", 0.0)) / 1000.0

	scenario_generator.generate_from_scenario(route_repo, current_scenario_dict)
	player.set_scenario_bounds(
		-2.4,
		6.2,
		scenario_generator.scenario_bounds_min_z,
		scenario_generator.scenario_bounds_max_z,
		scenario_generator.spawn_local_pos,
		scenario_generator.current_slope_pct
	)

	if scenario_id == "e01":
		current_link_dict = route_repo.get_link("lnk_01")
		portal.visible = true
		portal.position = scenario_generator.portal_local_pos
		portal.configure_from_link(current_link_dict)
		portal.set_locked(false)
	else:
		# En e02 (fin de demo GPE S8) ocultamos portal de avance para evitar activacion repetida
		current_link_dict = {}
		portal.visible = false
		portal.set_locked(true)
		hud.set_interaction_prompt(false, "")

	last_spawn_resolution = await safe_spawn_resolver.resolve_and_place(
		get_tree(), player, scenario_generator.spawn_local_pos
	)
	if not bool(last_spawn_resolution.get("ok", false)):
		hud.set_vr_status(
			webxr_manager.is_vr_supported(),
			"Error de colision/spawn en %s: %s" % [scenario_id, str(last_spawn_resolution.get("reason", "desconocido"))]
		)

	_on_condition_changed()


func _on_interact_requested() -> void:
	if _transition_in_progress or not portal.visible:
		return
	portal.try_activate()


func _on_portal_activated(_link_id: String, target_scenario_id: String) -> void:
	if _transition_in_progress:
		return
	_transition_in_progress = true

	var geo_dist: float = float(current_link_dict.get("geographic_distance_m", 1616.091))
	var walk_before_target: float = float(current_link_dict.get("walk_before_target_m", 10.0))
	# Distancia caminada mas alla del hito central (z <= 0 en espacio local del escenario)
	var walked_past_anchor: float = clampf(-player.global_position.z, 0.0, 15.0)
	var omitted_m: float = maxf(0.0, geo_dist - walked_past_anchor - walk_before_target)

	var target_sc: Dictionary = route_repo.get_scenario(target_scenario_id)
	var target_km: float = float(target_sc.get("gpx", {}).get("route_dist_m", 4486.411)) / 1000.0

	player.set_locomotion_enabled(false)
	hud.play_fade_transition(func():
		_complete_portal_transition(target_scenario_id, target_km, omitted_m)
	)


func _complete_portal_transition(target_scenario_id: String, target_km: float, omitted_m: float) -> void:
	player_condition.apply_portal_transition(target_scenario_id, target_km, omitted_m)
	await _load_scenario(target_scenario_id)
	_transition_in_progress = false


func _process(_delta: float) -> void:
	if debug_physics_enabled and player:
		var hit_pt: Variant = last_spawn_resolution.get("hit_point", Vector3.ZERO)
		var txt := "DEBUG FISICA [F3] | Pos: (%.2f, %.2f, %.2f) | Vy: %.2f | Floor: %s | Hit: %s" % [
			player.global_position.x,
			player.global_position.y,
			player.global_position.z,
			player.velocity.y,
			str(player.is_on_floor()),
			str(hit_pt)
		]
		hud.set_physics_debug_text(true, txt)
	elif hud:
		hud.set_physics_debug_text(false, "")


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		debug_physics_enabled = not debug_physics_enabled


func _on_portal_proximity_changed(in_range: bool, prompt_text: String) -> void:
	hud.set_interaction_prompt(in_range, prompt_text)


func _on_condition_changed() -> void:
	var sc_name: String = str(current_scenario_dict.get("nombre", "Escenario"))
	hud.update_condition(player_condition, sc_name)


func _on_vr_support_checked(supported: bool, message: String) -> void:
	hud.set_vr_status(supported, message)


func _on_vr_session_changed(active: bool, message: String) -> void:
	player.set_xr_mode(active)
	hud.set_vr_status(webxr_manager.is_vr_supported(), message)
