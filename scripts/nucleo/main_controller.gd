class_name MainController
extends Node3D

## Orquestador principal de la demo GPE S8 (e01 <-> e02 via lnk_01) con supervivencia e inventario.

const FEEDBACK_INFO := "info"
const FEEDBACK_SUCCESS := "success"
const FEEDBACK_WARNING := "warning"
const FEEDBACK_ERROR := "error"
const DEFAULT_MAX_REACH_M: float = 2.6

@onready var scenario_generator: ScenarioGenerator = $ScenarioGenerator
@onready var player: HybridPlayer = $jugador_hibrido
@onready var portal: TeleportPortal = $teleport_portal
@onready var hud: HudBasico = $hud_basico
@onready var webxr_manager: WebXRManager = $WebXRManager
@onready var interaction_detector: InteractionDetector = $InteractionDetector
@onready var world_items_root: Node3D = $ElementosMundo
@onready var xr_panel: XrSurvivalPanel = $PanelSupervivenciaXR

@export var debug_physics_enabled: bool = false
## Bloqueo de entrada de jugabilidad solo mientras el benchmark experimental esta activo.
var experimental_input_locked: bool = false

var route_repo := RouteRepository.new()
var player_condition := PlayerCondition.new()
var world_state := WorldItemState.new()
var safe_spawn_resolver := SafeSpawnResolver.new()
var current_scenario_dict: Dictionary = {}
var current_link_dict: Dictionary = {}
var last_spawn_resolution: Dictionary = {}
var _transition_in_progress: bool = false
var _inventory_open: bool = true
var _active_rest_station: RestStation = null
var _drop_counter: int = 0


func _ready() -> void:
	if not route_repo.load_all():
		hud.set_vr_status(false, "Error: no se pudieron cargar los datos GPX procesados.")
		return

	player.player_condition = player_condition
	player_condition.condition_changed.connect(_on_condition_changed)
	player_condition.rest_changed.connect(_on_rest_changed)
	player.interact_requested.connect(_on_interact_requested)
	player.consume_requested.connect(_on_consume_requested)
	player.drop_requested.connect(_on_drop_requested)
	player.xr_panel_toggle_requested.connect(_on_xr_panel_toggle_requested)
	player.xr_slot_cycle_requested.connect(_on_xr_slot_cycle_requested)
	portal.portal_activated.connect(_on_portal_activated)

	interaction_detector.setup(player)
	interaction_detector.target_changed.connect(_on_interaction_target_changed)

	hud.enter_vr_pressed.connect(func(): webxr_manager.enter_vr())
	hud.touch_move_changed.connect(func(v: Vector2):
		if not experimental_input_locked:
			player.set_touch_move_input(v)
	)
	hud.touch_interact_pressed.connect(_on_interact_requested)
	hud.touch_teleport_pressed.connect(func(): player.request_teleport())
	hud.inventory_toggle_pressed.connect(_toggle_inventory)
	hud.slot_selected.connect(_on_slot_selected)
	hud.consume_pressed.connect(_on_consume_requested)
	hud.drop_pressed.connect(_on_drop_requested)

	webxr_manager.vr_support_checked.connect(_on_vr_support_checked)
	webxr_manager.vr_session_changed.connect(_on_vr_session_changed)

	_inventory_open = true
	hud.set_inventory_open(_inventory_open)

	var initial_message: String
	if webxr_manager.is_vr_supported():
		initial_message = "WebXR immersive-vr disponible. Pulse 'Entrar en RV'."
	else:
		initial_message = "Modo ventana activo (escritorio). WebXR disponible en exportacion Web HTTPS."
	_on_vr_support_checked(webxr_manager.is_vr_supported(), initial_message)

	await _load_scenario("e01")
	hud.set_feedback("Explora la ruta. Acercate a un suministro y pulsa [E] para recogerlo.", FEEDBACK_INFO)


func _load_scenario(scenario_id: String) -> void:
	current_scenario_dict = route_repo.get_scenario(scenario_id)
	if current_scenario_dict.is_empty():
		push_error("MainController: escenario no encontrado: %s" % scenario_id)
		return

	var gpx_info: Dictionary = current_scenario_dict.get("gpx", {})
	player_condition.current_scenario_id = scenario_id
	player_condition.current_geo_km = float(gpx_info.get("route_dist_m", 0.0)) / 1000.0

	scenario_generator.generate_from_scenario(route_repo, current_scenario_dict)
	_apply_world_state(scenario_id)
	_connect_rest_station(scenario_id)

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
		current_link_dict = {}
		portal.visible = false
		portal.set_locked(true)

	last_spawn_resolution = await safe_spawn_resolver.resolve_and_place(
		get_tree(), player, scenario_generator.spawn_local_pos
	)
	if not bool(last_spawn_resolution.get("ok", false)):
		hud.set_vr_status(
			webxr_manager.is_vr_supported(),
			"Error de colision/spawn en %s: %s" % [scenario_id, str(last_spawn_resolution.get("reason", "desconocido"))]
		)

	interaction_detector.refresh_now()
	_on_condition_changed()


func _apply_world_state(scenario_id: String) -> void:
	# Limpiar solo la capa persistente de objetos soltados; las estaciones se regeneran aparte.
	for child in world_items_root.get_children():
		world_items_root.remove_child(child)
		child.queue_free()

	var generated_items: Array[WorldItem] = []
	_collect_world_items(scenario_generator, generated_items)
	for item in generated_items:
		if not is_instance_valid(item) or item.is_queued_for_deletion():
			continue
		if world_state.is_collected(item.pickup_uid):
			item.queue_free()
		elif item.scenario_id.is_empty():
			item.scenario_id = scenario_id

	# Restaurar objetos soltados en este escenario (misma sesion).
	for record in world_state.get_drops_for_scenario(scenario_id):
		_spawn_world_item(
			str(record.get("item_id", "")),
			str(record.get("uid", "")),
			scenario_id,
			Vector3(record.get("position", Vector3.ZERO))
		)


func _collect_world_items(node: Node, result: Array[WorldItem]) -> void:
	for child in node.get_children():
		if child is WorldItem:
			result.append(child as WorldItem)
		_collect_world_items(child, result)


func _connect_rest_station(scenario_id: String) -> void:
	_active_rest_station = null
	var station := scenario_generator.get_node_or_null("Estacion_%s" % scenario_id)
	if station == null:
		return
	var rest_zone := station.get_node_or_null("ZonaDescanso") as RestStation
	if rest_zone == null:
		return
	_active_rest_station = rest_zone
	rest_zone.set_resting_active(false)
	rest_zone.player_proximity_changed.connect(_on_rest_zone_proximity_changed)


func _spawn_world_item(item_id: String, uid: String, scenario_id: String, world_pos: Vector3) -> WorldItem:
	var item := WorldItem.new()
	item.name = "Objeto_" + uid
	item.configure(item_id, uid, scenario_id)
	world_items_root.add_child(item)
	item.global_position = world_pos
	return item


# --- Interaccion contextual -------------------------------------------------

func _on_interaction_target_changed(target: Node3D, prompt: String) -> void:
	hud.set_interaction_prompt(target != null, prompt)


func _on_interact_requested() -> void:
	if experimental_input_locked or _transition_in_progress:
		return
	var target: Node3D = interaction_detector.get_current_target()
	if target == null or not is_instance_valid(target):
		hud.set_feedback("No hay ningun objeto interactuable al alcance.", FEEDBACK_WARNING)
		return

	if target is WorldItem:
		_pickup_world_item(target as WorldItem)
	elif target is RestStation:
		_toggle_rest()
	elif target is TeleportPortal:
		var active_portal := target as TeleportPortal
		if not active_portal.try_activate():
			hud.set_feedback("El portal no esta disponible en este momento.", FEEDBACK_WARNING)


func _pickup_world_item(item: WorldItem) -> void:
	if item == null or not is_instance_valid(item) or not item.can_interact():
		return
	var definition := item.get_definition()
	var result: Dictionary = player_condition.inventory.add_item(item.item_id, item.pickup_uid)
	if not bool(result.get("ok", false)):
		_report_inventory_rejection(result, definition)
		return

	var collected_uid: String = item.pickup_uid
	item.mark_collected()
	world_state.mark_collected(collected_uid)
	item.queue_free()
	interaction_detector.refresh_now()

	hud.set_feedback(
		"Recogido: %s (%.2f kg) | Peso %.2f / %.2f kg" % [
			definition.display_name,
			definition.unit_weight_kg,
			player_condition.carried_weight_kg,
			player_condition.config.max_carried_weight_kg,
		],
		FEEDBACK_SUCCESS
	)


func _report_inventory_rejection(result: Dictionary, definition: ItemDefinition) -> void:
	var item_name: String = definition.display_name if definition != null else "objeto"
	var reason: String = str(result.get("reason", ""))
	var message: String
	match reason:
		InventoryModel.REASON_NO_SLOTS:
			message = "Mochila llena: no hay espacios disponibles para %s." % item_name
		InventoryModel.REASON_OVERWEIGHT:
			message = "Exceso de peso: no puedes recoger %s (%.2f kg). Resultado: %.2f / %.2f kg." % [
				item_name,
				definition.unit_weight_kg if definition != null else 0.0,
				float(result.get("projected_weight_kg", 0.0)),
				float(result.get("max_weight_kg", player_condition.config.max_carried_weight_kg)),
			]
		InventoryModel.REASON_DUPLICATE:
			message = "%s ya fue recogido; no se duplican objetos." % item_name
		_:
			message = str(result.get("message", "No se pudo recoger %s." % item_name))
	hud.set_feedback(message, FEEDBACK_WARNING)


# --- Inventario y consumibles -------------------------------------------------

func _toggle_inventory() -> void:
	if experimental_input_locked:
		return
	_inventory_open = not _inventory_open
	hud.set_inventory_open(_inventory_open)
	_update_xr_panel()
	hud.set_feedback("Inventario %s [I]." % ("abierto" if _inventory_open else "cerrado"), FEEDBACK_INFO)


func _on_slot_selected(index: int) -> void:
	if experimental_input_locked:
		return
	if not player_condition.inventory.select_slot(index):
		hud.set_feedback("Espacio de inventario invalido.", FEEDBACK_WARNING)
		return
	_announce_selected_slot(index)


func _announce_selected_slot(index: int) -> void:
	var definition: ItemDefinition = player_condition.inventory.get_definition_for_slot(index)
	if definition == null:
		hud.set_feedback("Espacio %d seleccionado: vacio." % (index + 1), FEEDBACK_INFO)
	else:
		hud.set_feedback(
			"Espacio %d seleccionado: %s (%.2f kg). [F] Consumir | [G] Soltar" % [
				index + 1, definition.display_name, definition.unit_weight_kg
			],
			FEEDBACK_INFO
		)


func _on_consume_requested() -> void:
	if experimental_input_locked or _transition_in_progress:
		return
	var result: Dictionary = player_condition.consume_selected()
	if not bool(result.get("ok", false)):
		if str(result.get("reason", "")) == "not_consumable":
			hud.set_feedback(str(result.get("message", "Objeto no consumible.")), FEEDBACK_WARNING)
		else:
			hud.set_feedback(str(result.get("message", "No se pudo consumir el objeto.")), FEEDBACK_WARNING)
		return

	var definition: ItemDefinition = result.get("definition") as ItemDefinition
	var effects: PackedStringArray = PackedStringArray()
	var hydration_text := _format_consumption_effect(
		"Hidratacion", float(result.get("hydration_before", 0.0)), float(result.get("hydration_after", 0.0)),
		definition.hydration_delta if definition != null else 0.0
	)
	if not hydration_text.is_empty():
		effects.append(hydration_text)
	var energy_text := _format_consumption_effect(
		"Energia", float(result.get("energy_before", 0.0)), float(result.get("energy_after", 0.0)),
		definition.energy_delta if definition != null else 0.0
	)
	if not energy_text.is_empty():
		effects.append(energy_text)
	var suffix := " | ".join(effects) if not effects.is_empty() else "sin cambios en indicadores"
	hud.set_feedback(
		"Consumido: %s | %s" % [definition.display_name if definition != null else str(result.get("item_id", "")), suffix],
		FEEDBACK_SUCCESS
	)
	interaction_detector.refresh_now()


func _format_consumption_effect(label: String, before: float, after: float, nominal: float) -> String:
	if is_zero_approx(nominal):
		return ""
	if after > before + 0.001:
		return "%s +%.0f (%.0f -> %.0f)" % [label, after - before, before, after]
	return "%s ya estaba al maximo (%.0f)" % [label, after]


func _on_drop_requested() -> void:
	if experimental_input_locked or _transition_in_progress:
		return
	var inventory: InventoryModel = player_condition.inventory
	var selected: Dictionary = inventory.get_selected_item()
	if selected.is_empty():
		hud.set_feedback("No hay objeto seleccionado para soltar.", FEEDBACK_WARNING)
		return
	var definition: ItemDefinition = inventory.get_selected_definition()
	if definition == null:
		hud.set_feedback("El objeto seleccionado no es valido.", FEEDBACK_ERROR)
		return
	if not definition.droppable:
		hud.set_feedback("%s no se puede soltar." % definition.display_name, FEEDBACK_WARNING)
		return

	var placement := _find_safe_drop_position()
	if not bool(placement.get("ok", false)):
		hud.set_feedback(str(placement.get("message", "No hay una posicion segura para soltar el objeto.")), FEEDBACK_WARNING)
		return

	var removal: Dictionary = inventory.remove_selected("drop")
	if not bool(removal.get("ok", false)):
		hud.set_feedback(str(removal.get("message", "No se pudo soltar el objeto.")), FEEDBACK_WARNING)
		return

	_drop_counter += 1
	var uid := "drop_%s_%03d" % [player_condition.current_scenario_id, _drop_counter]
	var drop_pos: Vector3 = placement.get("position", Vector3.ZERO)
	_spawn_world_item(str(removal.get("item_id", "")), uid, player_condition.current_scenario_id, drop_pos)
	world_state.register_drop(player_condition.current_scenario_id, {
		"uid": uid,
		"item_id": str(removal.get("item_id", "")),
		"position": drop_pos,
	})
	interaction_detector.refresh_now()
	hud.set_feedback(
		"Soltado: %s en posicion segura. Peso %.2f / %.2f kg" % [
			definition.display_name,
			player_condition.carried_weight_kg,
			player_condition.config.max_carried_weight_kg,
		],
		FEEDBACK_SUCCESS
	)


func _find_safe_drop_position() -> Dictionary:
	var world := player.get_world_3d()
	if world == null:
		return {"ok": false, "message": "No se pudo consultar la fisica del escenario."}
	var space_state := world.direct_space_state
	var forward: Vector3 = player._get_active_forward()
	forward.y = 0.0
	if forward.length_squared() < 0.0001:
		forward = Vector3.FORWARD
	forward = forward.normalized()
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	var offsets: Array[Vector2] = [
		Vector2(1.15, 0.0),
		Vector2(0.9, 0.35),
		Vector2(0.9, -0.35),
		Vector2(0.65, 0.0),
	]

	for offset in offsets:
		var candidate: Vector3 = player.global_position + forward * offset.x + right * offset.y
		candidate.x = clampf(candidate.x, player.bounds_min_x + 0.35, player.bounds_max_x - 0.35)
		candidate.z = clampf(candidate.z, player.bounds_min_z + 0.35, player.bounds_max_z - 0.35)

		var ray_from := Vector3(candidate.x, player.global_position.y + 1.5, candidate.z)
		var ray_to := Vector3(candidate.x, player.global_position.y - 3.5, candidate.z)
		var query := PhysicsRayQueryParameters3D.create(ray_from, ray_to, 1, [player.get_rid()])
		query.hit_from_inside = false
		query.hit_back_faces = false
		var hit: Dictionary = space_state.intersect_ray(query)
		if hit.is_empty():
			continue
		var hit_normal: Vector3 = hit.get("normal", Vector3.ZERO)
		if hit_normal.y < 0.7:
			continue
		var hit_point: Vector3 = hit.get("position", Vector3.ZERO)
		if _drop_point_has_nearby_item(hit_point):
			continue
		return {"ok": true, "position": hit_point + Vector3.UP * 0.02}
	return {"ok": false, "message": "No hay una posicion libre y transitable para soltar aqui."}


func _drop_point_has_nearby_item(point: Vector3) -> bool:
	for candidate in get_tree().get_nodes_in_group("interactables"):
		if not (candidate is WorldItem) or not is_instance_valid(candidate) or candidate.is_queued_for_deletion():
			continue
		var world_item := candidate as WorldItem
		if world_item.collected:
			continue
		var other: Vector3 = world_item.global_position
		if Vector2(other.x - point.x, other.z - point.z).length() < 0.28:
			return true
	return false


# --- Descanso explicito -------------------------------------------------------

func _on_rest_zone_proximity_changed(inside: bool) -> void:
	if experimental_input_locked:
		return
	if inside and not _transition_in_progress:
		hud.set_feedback("Zona de descanso: pulsa [E] para iniciar o finalizar el descanso.", FEEDBACK_INFO)
	elif not inside and player_condition.is_resting:
		_stop_rest("Descanso cancelado: saliste de la zona de descanso.")
	else:
		interaction_detector.refresh_now()


func _toggle_rest() -> void:
	if player_condition.is_resting:
		_stop_rest("Descanso finalizado. La recuperacion se detuvo.")
		return
	if _active_rest_station == null or not _active_rest_station.is_player_inside():
		hud.set_feedback("Debes estar dentro de la zona de descanso para descansar.", FEEDBACK_WARNING)
		return
	if player_condition.start_resting():
		hud.set_feedback("Descanso iniciado: resistencia recuperandose y fatiga disminuyendo. [E] Finalizar.", FEEDBACK_SUCCESS)


func _stop_rest(message: String) -> void:
	if not player_condition.is_resting:
		return
	player_condition.stop_resting()
	hud.set_feedback(message, FEEDBACK_INFO)


func _on_rest_changed(active: bool) -> void:
	if _active_rest_station != null and is_instance_valid(_active_rest_station):
		_active_rest_station.set_resting_active(active)
	interaction_detector.refresh_now()
	_update_xr_panel()


# --- Teletransporte y portales -------------------------------------------------

func _on_portal_activated(_link_id: String, target_scenario_id: String) -> void:
	if experimental_input_locked or _transition_in_progress:
		return
	if player_condition.is_resting:
		_stop_rest("Descanso cancelado por cambio de escenario.")
	_transition_in_progress = true

	var geo_dist: float = float(current_link_dict.get("geographic_distance_m", 1616.091))
	var walk_before_target: float = float(current_link_dict.get("walk_before_target_m", 10.0))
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
	hud.set_feedback("Has llegado a %s. Tu estado fisico e inventario se conservan." % str(current_scenario_dict.get("nombre", target_scenario_id)), FEEDBACK_INFO)


# --- XR -------------------------------------------------------------------------

func _on_xr_panel_toggle_requested() -> void:
	if not player.xr_active:
		return
	xr_panel.toggle_panel(player.xr_camera)
	_update_xr_panel()


func _on_xr_slot_cycle_requested() -> void:
	if not player.xr_active:
		return
	var index: int = player_condition.inventory.cycle_selection(1)
	_announce_selected_slot(index)


func _update_xr_panel() -> void:
	if xr_panel == null:
		return
	var scenario_name: String = str(current_scenario_dict.get("nombre", "Escenario"))
	xr_panel.update_panel(player_condition, scenario_name, _inventory_open)


# --- Bucle y entrada -----------------------------------------------------------

func _process(_delta: float) -> void:
	if player_condition.is_resting and player != null and player.has_movement_input():
		_stop_rest("Descanso cancelado: movimiento detectado.")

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
	if experimental_input_locked:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3:
		debug_physics_enabled = not debug_physics_enabled
		get_viewport().set_input_as_handled()
		return
	if _transition_in_progress:
		return
	if event.is_action_pressed("inventory_toggle"):
		_toggle_inventory()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("consume_item"):
		_on_consume_requested()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("drop_item"):
		_on_drop_requested()
		get_viewport().set_input_as_handled()
		return
	for index in range(player_condition.inventory.slot_count):
		if event.is_action_pressed("slot_%d" % (index + 1)):
			_on_slot_selected(index)
			get_viewport().set_input_as_handled()
			return


# --- Senales de condicion, HUD y WebXR -----------------------------------------

func _on_condition_changed() -> void:
	var sc_name: String = str(current_scenario_dict.get("nombre", "Escenario"))
	hud.update_condition(player_condition, sc_name)
	_update_xr_panel()


func _on_vr_support_checked(supported: bool, message: String) -> void:
	hud.set_vr_status(supported, message)


func _on_vr_session_changed(active: bool, message: String) -> void:
	player.set_xr_mode(active)
	hud.set_vr_status(webxr_manager.is_vr_supported(), message)
	xr_panel.set_xr_active(active, player.xr_camera if active else null)
	if active:
		_update_xr_panel()
