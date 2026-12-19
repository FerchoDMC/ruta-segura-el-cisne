extends SceneTree

## Pruebas de integracion Fase 3 sobre la escena principal:
## estaciones, interaccion, limites, persistencia, descanso, portal, HUD, tactil y XR.

var _failures: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		print("[PASS] ", msg)
	else:
		_failures += 1
		printerr("[FAIL] ", msg)


func _init() -> void:
	print("=== INICIO PRUEBAS FASE 3 - INTEGRACION ===")
	await _run_main_a()
	await _run_main_b()
	await _run_main_c()
	print("=== FIN PRUEBAS FASE 3 - INTEGRACION: fallos = %d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _wait_physics_until(max_frames: int, condition: Callable) -> bool:
	for _i in range(max_frames):
		if bool(condition.call()):
			return true
		await physics_frame
	return bool(condition.call())


func _create_loaded_main() -> MainController:
	var packed: PackedScene = load("res://escenas/main.tscn")
	var main: MainController = packed.instantiate() as MainController
	root.add_child(main)
	await _wait_physics_until(360, func() -> bool:
		return str(main.current_scenario_dict.get("id", "")) == "e01" and main.player.locomotion_enabled
	)
	return main


func _destroy_main(main: MainController) -> void:
	main.queue_free()
	await process_frame
	await physics_frame


func _place_player_at(player: HybridPlayer, target: Vector3) -> void:
	player.velocity = Vector3.ZERO
	player.global_position = target
	await physics_frame
	await physics_frame
	await _wait_physics_until(180, func() -> bool: return player.is_on_floor())


func _place_player_on_ground(player: HybridPlayer, x: float, z: float, ground_y: float) -> void:
	await _place_player_at(player, Vector3(x, ground_y + 0.12, z))


func _collect_items(node: Node, result: Array[WorldItem]) -> void:
	for child in node.get_children():
		if child is WorldItem:
			result.append(child as WorldItem)
		_collect_items(child, result)


func _items_by_uid(node: Node) -> Dictionary:
	var items: Array[WorldItem] = []
	_collect_items(node, items)
	var by_uid: Dictionary = {}
	for item in items:
		if item != null and is_instance_valid(item):
			by_uid[item.pickup_uid] = item
	return by_uid


func _count_meshes(node: Node) -> int:
	var total: int = 0
	for child in node.get_children():
		if child is MeshInstance3D:
			total += 1
		total += _count_meshes(child)
	return total


func _action_has_physical_key(action: String, physical_key: int) -> bool:
	if not InputMap.has_action(action):
		return false
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and int((event as InputEventKey).physical_keycode) == physical_key:
			return true
	return false


func _run_main_a() -> void:
	print("--- Integracion A: inicio, descanso, portal, persistencia, XR ---")
	var main: MainController = await _create_loaded_main()
	var player: HybridPlayer = main.player
	var cond: PlayerCondition = main.player_condition
	var hud: HudBasico = main.hud
	var portal: TeleportPortal = main.portal

	_assert(main.get_node_or_null("InteractionDetector") != null, "InteractionDetector presente en Main")
	_assert(main.get_node_or_null("ElementosMundo") != null, "Capa persistente ElementosMundo presente")
	_assert(main.get_node_or_null("PanelSupervivenciaXR") != null, "Panel XR 3D presente en Main")
	_assert(is_equal_approx(cond.stamina, 100.0) and is_equal_approx(cond.hydration, 70.0), "Integracion: estado inicial 100/70")
	_assert(is_equal_approx(cond.energy, 75.0) and is_zero_approx(cond.fatigue), "Integracion: estado inicial 75/0")
	_assert(cond.inventory.get_occupied_count() == 0 and is_zero_approx(cond.carried_weight_kg), "Integracion: inventario inicial vacio, 0.0 kg")
	_assert(str(ProjectSettings.get_setting("application/config/version", "")) == "0.3.0-dev", "Version del proyecto actualizada a 0.3.0-dev")
	_assert(HudBasico.VERSION_LABEL == "v0.3.0-dev" and hud.title_label.text.contains("v0.3.0-dev"), "HUD muestra version v0.3.0-dev")

	# Input Map PC
	var expected_keys := {
		"inventory_toggle": 73, "consume_item": 70, "drop_item": 71,
		"slot_1": 49, "slot_2": 50, "slot_3": 51, "slot_4": 52, "slot_5": 53, "slot_6": 54,
	}
	for action_name in expected_keys.keys():
		_assert(_action_has_physical_key(str(action_name), int(expected_keys[action_name])), "InputMap: %s ligado a tecla fisica esperada" % action_name)
	_assert(_action_has_physical_key("interact", 69), "InputMap: interact incluye E")
	_assert(_action_has_physical_key("teleport", 84), "InputMap: teleport conserva T")

	# HUD: seis espacios, iconos, botones tactiles y textos de estado
	_assert(hud.slot_buttons.size() == 6, "HUD construye 6 espacios de inventario")
	_assert(hud.slots_container.get_child_count() == 6, "Contenedor HUD contiene 6 botones de espacio")
	_assert(hud.touch_inventory_button != null and hud.touch_consume_button != null and hud.touch_drop_button != null, "HUD expone botones tactiles de mochila, consumir y soltar")
	_assert(hud.get_node_or_null("ControlesTactiles/BtnInteractuar") != null and hud.get_node_or_null("ControlesTactiles/BtnTeletransporte") != null, "HUD conserva botones tactiles de interaccion y avance")
	_assert(hud.is_inventory_open() and hud.inventory_panel.visible, "Panel de inventario abierto al inicio")

	cond.hydration = 20.0
	cond.energy = 20.0
	main._on_condition_changed()
	_assert(hud.warning_label.visible, "Aviso visible con hidratacion y energia bajas")
	_assert(hud.warning_label.text.contains("HIDRATACION BAJA") and hud.warning_label.text.contains("ENERGIA BAJA"), "Avisos usan texto explicito ademas de color")
	_assert(hud.warning_label.text.contains("!"), "Avisos incluyen simbolo ademas de texto")
	cond.hydration = 70.0
	cond.energy = 75.0
	main._on_condition_changed()
	_assert(not hud.warning_label.visible, "Avisos desaparecen al recuperar indicadores")

	# Descanso explicito, recuperacion por delta, cancelaciones
	var station: Node3D = main.scenario_generator.get_node_or_null("Estacion_e01") as Node3D
	var rest_zone: RestStation = station.get_node_or_null("ZonaDescanso") as RestStation if station != null else null
	_assert(rest_zone != null, "e01 contiene RestStation ZonaDescanso")
	if rest_zone != null:
		await _place_player_on_ground(player, station.global_position.x, station.global_position.z, station.global_position.y)
		var entered_rest: bool = await _wait_physics_until(180, func() -> bool: return rest_zone.is_player_inside())
		_assert(entered_rest, "Jugador detectado dentro de la zona de descanso")
		main.interaction_detector.refresh_now()
		_assert(main.interaction_detector.get_current_target() == rest_zone, "Detector contextual prioriza la zona de descanso")
		_assert(hud.interaction_prompt_panel.visible and hud.interact_label.text.contains("descanso"), "HUD muestra prompt contextual de descanso")

		cond.stamina = 50.0
		cond.fatigue = 50.0
		var hydration_before := cond.hydration
		var energy_before := cond.energy
		main._on_interact_requested()
		_assert(cond.is_resting, "Interaccion inicia descanso explicito")
		_assert(hud.rest_label.visible and hud.rest_label.text.contains("DESCANSO ACTIVO"), "HUD indica descanso activo con texto")
		_assert(rest_zone.get_interaction_prompt().contains("Finalizar"), "Prompt de estacion cambia a finalizar descanso")
		await create_timer(0.5).timeout
		_assert(cond.stamina > 50.0 and cond.fatigue < 50.0, "Descanso recupera resistencia y reduce fatiga en tiempo real")
		_assert(is_equal_approx(cond.hydration, hydration_before) and is_equal_approx(cond.energy, energy_before), "Descanso no recupera hidratacion ni energia")

		Input.action_press("move_forward")
		await process_frame
		await process_frame
		Input.action_release("move_forward")
		_assert(not cond.is_resting, "Movimiento detectado cancela descanso")
		_assert(hud.feedback_label.text.contains("movimiento detectado"), "Feedback informa cancelacion por movimiento")

		# Reiniciar y salir de la zona
		await physics_frame
		main.interaction_detector.refresh_now()
		if main.interaction_detector.get_current_target() == rest_zone:
			main._on_interact_requested()
		if not cond.is_resting:
			cond.start_resting()
		_assert(cond.is_resting, "Descanso reactivado antes de probar salida de zona")
		await _place_player_at(player, main.scenario_generator.spawn_local_pos)
		var left_rest: bool = await _wait_physics_until(180, func() -> bool: return not rest_zone.is_player_inside())
		_assert(left_rest and not cond.is_resting, "Salir de la zona cancela descanso")
		_assert(hud.feedback_label.text.contains("saliste de la zona"), "Feedback informa salida de zona")

		# Teletransporte intraescenario cancela descanso activo
		cond.start_resting()
		_assert(cond.is_resting, "Descanso activo antes de teletransportar")
		var before_teleport: Vector3 = player.global_position
		player.request_teleport()
		_assert(not cond.is_resting, "Teletransporte cancela descanso activo")
		_assert(player.global_position.distance_to(before_teleport) > 1.0, "Teletransporte intraescenario desplaza al jugador")

	# Soltar en e01 y cruzar portal conservando estado
	var added_sandwich: Dictionary = cond.inventory.add_item("sandwich", "sesion_e01_sandwich")
	var added_apple: Dictionary = cond.inventory.add_item("manzana", "sesion_e01_apple")
	_assert(bool(added_sandwich.get("ok", false)) and bool(added_apple.get("ok", false)), "Inventario recibe objetos de sesion en e01")
	await _place_player_at(player, main.scenario_generator.spawn_local_pos)
	main._on_slot_selected(1)
	main._on_drop_requested()
	_assert(cond.inventory.get_occupied_count() == 1 and is_equal_approx(cond.carried_weight_kg, 0.3), "Soltar manzana deja solo sandwich (0.30 kg)")
	_assert(main.world_state.get_dropped_count("e01") == 1, "WorldItemState registra objeto soltado en e01")
	_assert(main.world_items_root.get_child_count() == 1, "Objeto soltado se instancia en ElementosMundo")
	_assert(hud.feedback_label.text.contains("Soltado"), "Feedback confirma objeto soltado en posicion segura")

	var stats_before := {
		"stamina": cond.stamina, "hydration": cond.hydration, "energy": cond.energy,
		"fatigue": cond.fatigue, "walked": cond.walked_distance_m,
		"skipped": cond.portal_skipped_distance_m, "virtual": cond.virtual_distance_m,
	}
	await _place_player_on_ground(player, portal.global_position.x, portal.global_position.z, portal.global_position.y)
	var entered_portal: bool = await _wait_physics_until(180, func() -> bool: return portal.can_interact())
	_assert(entered_portal, "Jugador detectado dentro del portal")
	main.interaction_detector.refresh_now()
	_assert(main.interaction_detector.get_current_target() == portal, "Detector contextual selecciona el portal")
	_assert(hud.interact_label.text.contains("Cruzar portal"), "Prompt contextual invita a cruzar el portal")
	main._on_interact_requested()
	_assert(main._transition_in_progress, "Interaccion del portal inicia transicion")
	var arrived: bool = await _wait_physics_until(720, func() -> bool:
		return str(main.current_scenario_dict.get("id", "")) == "e02" and not main._transition_in_progress and player.locomotion_enabled
	)
	_assert(arrived, "Portal completa transicion a e02")
	_assert(cond.current_scenario_id == "e02" and is_equal_approx(cond.current_geo_km, 4.4864), "Estado actualiza escenario e02 y kilometraje")
	_assert(is_equal_approx(cond.stamina, float(stats_before["stamina"])) and is_equal_approx(cond.hydration, float(stats_before["hydration"])), "Portal conserva resistencia e hidratacion")
	_assert(is_equal_approx(cond.energy, float(stats_before["energy"])) and is_equal_approx(cond.fatigue, float(stats_before["fatigue"])), "Portal conserva energia y fatiga")
	_assert(cond.inventory.has_instance("sesion_e01_sandwich") and cond.inventory.get_occupied_count() == 1, "Portal conserva inventario")
	_assert(is_equal_approx(cond.walked_distance_m, float(stats_before["walked"])), "Portal no altera walked_distance_m")
	_assert(cond.portal_skipped_distance_m > 1500.0, "Portal suma distancia omitida (%.1f m)" % cond.portal_skipped_distance_m)
	_assert(is_equal_approx(cond.virtual_distance_m, cond.walked_distance_m + cond.portal_skipped_distance_m), "Distancia virtual conserva contrato sin doble conteo")

	# Persistencia de objetos soltados al regenerar e01
	await main._load_scenario("e01")
	await physics_frame
	var e01_items := _items_by_uid(main.world_items_root)
	_assert(e01_items.has("drop_e01_001"), "Objeto soltado en e01 persiste al regenerar el escenario")
	_assert(cond.inventory.has_instance("sesion_e01_sandwich"), "Inventario persiste tras regenerar escenario")
	_assert(not cond.is_resting, "Escenario regenerado sin descanso residual")

	# Panel XR bajo demanda, anclado al mundo y sin tocar la camara
	var cam: XRCamera3D = player.xr_camera
	var xr_panel: XrSurvivalPanel = main.xr_panel
	main._on_vr_session_changed(true, "Sesion XR simulada")
	_assert(player.xr_active, "Handler WebXR activa modo XR de jugador")
	_assert(xr_panel.get_parent() == main and xr_panel.get_parent() != cam, "Panel XR no esta anclado a XRCamera3D")
	_assert(not xr_panel.is_panel_open() and not xr_panel.visible, "Panel XR inicia cerrado")
	var cam_basis_before := cam.global_transform.basis
	main._on_xr_panel_toggle_requested()
	_assert(xr_panel.is_panel_open() and xr_panel.visible, "Panel XR se abre bajo demanda")
	var dxz := Vector2(xr_panel.global_position.x - cam.global_position.x, xr_panel.global_position.z - cam.global_position.z).length()
	_assert(dxz > 0.9 and dxz < 1.5, "Panel XR se coloca delante de la camara a ~1.2 m (%.2f)" % dxz)
	_assert(cam.global_transform.basis.is_equal_approx(cam_basis_before), "Abrir panel XR no altera rotacion de XRCamera3D")
	var panel_transform := xr_panel.global_transform
	player.rotation.y += 0.45
	await process_frame
	await physics_frame
	_assert(xr_panel.global_transform.is_equal_approx(panel_transform), "Panel XR permanece anclado al mundo al mover/rotar camara")
	_assert(cam.global_transform.basis != cam_basis_before, "Camara XR cambia con el jugador mientras el panel queda fijo")
	player.rotation.y -= 0.45

	cond.hydration = 20.0
	cond.energy = 20.0
	main._update_xr_panel()
	var display_text: String = xr_panel.get_display_text()
	_assert(display_text.contains("HIDRATACION BAJA") and display_text.contains("ENERGIA BAJA"), "Panel XR muestra avisos textuales de indicadores bajos")
	_assert(display_text.contains("Inventario") and display_text.contains("Sandwich") and display_text.contains("v0.3.0-dev"), "Panel XR muestra inventario y version")
	cond.start_resting()
	main._update_xr_panel()
	_assert(xr_panel.get_display_text().contains("DESCANSO ACTIVO"), "Panel XR refleja descanso activo")
	cond.stop_resting()
	main._on_xr_panel_toggle_requested()
	_assert(not xr_panel.is_panel_open() and not xr_panel.visible, "Panel XR se cierra bajo demanda")
	main._update_xr_panel()

	# Controles XR equivalentes sin teclado (simulados por senales de controladores)
	cond.energy = 50.0
	main._on_slot_selected(0)
	var energy_before_xr: float = cond.energy
	player.left_controller.button_pressed.emit("trigger_click")
	_assert(cond.energy > energy_before_xr and cond.inventory.get_occupied_count() == 0, "Control XR izquierdo trigger consume objeto seleccionado")
	player.left_controller.button_pressed.emit("ax_button")
	_assert(xr_panel.is_panel_open(), "Control XR izquierdo ax_button abre panel")
	player.left_controller.button_pressed.emit("ax_button")
	_assert(not xr_panel.is_panel_open(), "Control XR izquierdo ax_button cierra panel")
	cond.inventory.add_item("agua", "xr_agua")
	cond.inventory.add_item("manzana", "xr_manzana")
	main._on_slot_selected(0)
	player.left_controller.button_pressed.emit("by_button")
	_assert(cond.inventory.selected_index == 1, "Control XR izquierdo by_button cicla espacio ocupado")
	player.left_controller.button_pressed.emit("grip_click")
	_assert(cond.inventory.get_occupied_count() == 1 and cond.inventory.has_instance("xr_agua"), "Control XR izquierdo grip_click suelta objeto seleccionado")
	_assert(main.world_state.get_dropped_count("e01") == 2, "Soltado por XR registra nueva instancia persistente")

	var current_station: Node3D = main.scenario_generator.get_node_or_null("Estacion_e01") as Node3D
	var current_rest_zone: RestStation = current_station.get_node_or_null("ZonaDescanso") as RestStation if current_station != null else null
	_assert(current_station != null and current_rest_zone != null, "Estacion e01 regenerada con zona de descanso")
	if current_station != null and current_rest_zone != null:
		await _place_player_on_ground(player, current_station.global_position.x, current_station.global_position.z, current_station.global_position.y)
		await _wait_physics_until(180, func() -> bool: return current_rest_zone.is_player_inside())
	main.interaction_detector.refresh_now()
	player.right_controller.button_pressed.emit("trigger_click")
	_assert(cond.is_resting, "Control XR derecho trigger_click interactua con estacion de descanso")
	await physics_frame
	main.interaction_detector.refresh_now()
	player.right_controller.button_pressed.emit("trigger_click")
	_assert(not cond.is_resting, "Segundo trigger_click derecho finaliza descanso")

	var pos_before_tp: Vector3 = player.global_position
	var walked_before_tp: float = cond.walked_distance_m
	player.right_controller.button_pressed.emit("by_button")
	_assert(player.global_position.distance_to(pos_before_tp) > 1.0, "Control XR derecho by_button ejecuta teletransporte intraescenario")
	_assert(cond.walked_distance_m > walked_before_tp, "Teletransporte XR conserva contrato de avance efectivo")

	main._on_vr_session_changed(false, "Fin de sesion XR simulada")
	_assert(not player.xr_active and not xr_panel.visible, "Salir de XR restaura modo ventana y cierra panel")
	await _destroy_main(main)


func _run_main_b() -> void:
	print("--- Integracion B: estacion e02, limite de peso, soltado y persistencia ---")
	var main: MainController = await _create_loaded_main()
	var player: HybridPlayer = main.player
	var cond: PlayerCondition = main.player_condition
	var hud: HudBasico = main.hud
	await main._load_scenario("e02")
	await physics_frame

	var items_by_uid := _items_by_uid(main.scenario_generator)
	_assert(str(main.scenario_generator.generated_scenario_id) == "e02", "Escenario e02 generado con estacion de hidratacion")
	var expected_counts := {
		"kit_suministros": 2, "agua_grande": 2, "agua": 2,
		"manzana": 2, "sandwich": 2, "bebida_isotonica": 1,
	}
	var actual_counts: Dictionary = {}
	var unique_uids: Dictionary = {}
	var heavy_weight := 0.0
	var light_weight := 0.0
	for uid in items_by_uid.keys():
		var item: WorldItem = items_by_uid[uid]
		var definition := item.get_definition()
		_assert(definition != null, "Suministro %s resuelve definicion de catalogo" % str(uid))
		if definition == null:
			continue
		actual_counts[definition.item_id] = int(actual_counts.get(definition.item_id, 0)) + 1
		unique_uids[item.pickup_uid] = true
		var model_root: Node = item.get_node_or_null("Modelo")
		_assert(model_root != null and _count_meshes(model_root) > 0, "Suministro %s instancia modelo 3D low-poly" % str(uid))
		if definition.item_id == "kit_suministros" or definition.item_id == "agua_grande":
			heavy_weight += definition.unit_weight_kg
		else:
			light_weight += definition.unit_weight_kg
	_assert(items_by_uid.size() == 11 and unique_uids.size() == 11, "Estacion e02 contiene 11 suministros con UIDs unicos")
	for item_id in expected_counts.keys():
		_assert(int(actual_counts.get(item_id, 0)) == int(expected_counts[item_id]), "Estacion e02: %s x%d" % [item_id, int(expected_counts[item_id])])
	_assert(is_equal_approx(heavy_weight, 8.0), "Cuatro suministros pesados suman exactamente 8.00 kg")
	_assert(is_equal_approx(light_weight, 2.6), "Siete suministros ligeros suman 2.60 kg")
	_assert(not items_by_uid.has("botiquin"), "Botiquin permanece en catalogo sin suministro fisico en esta estacion")

	var kit_01: WorldItem = items_by_uid["e02_kit_01"] as WorldItem
	var kit_02: WorldItem = items_by_uid["e02_kit_02"] as WorldItem
	var big_01: WorldItem = items_by_uid["e02_agua_grande_01"] as WorldItem
	var big_02: WorldItem = items_by_uid["e02_agua_grande_02"] as WorldItem
	var water_01: WorldItem = items_by_uid["e02_agua_01"] as WorldItem

	var station_e02: Node3D = main.scenario_generator.get_node_or_null("Estacion_e02") as Node3D
	# Interaccion contextual real con un objeto del mundo
	await _place_player_on_ground(player, kit_01.global_position.x, kit_01.global_position.z - 0.9, station_e02.global_position.y)
	main.interaction_detector.refresh_now()
	_assert(main.interaction_detector.get_current_target() == kit_01, "Detector contextual selecciona el kit mas cercano")
	_assert(hud.interaction_prompt_panel.visible and hud.interact_label.text.contains("Recoger Kit de suministros"), "Prompt contextual muestra objeto y peso")
	main._on_interact_requested()
	_assert(cond.inventory.has_instance("e02_kit_01") and cond.inventory.get_occupied_count() == 1, "Interaccion recoge kit_01 y lo asigna a un espacio")
	_assert(is_equal_approx(cond.carried_weight_kg, 2.5), "Recoger kit actualiza peso a 2.50 kg")
	_assert(not kit_01.can_interact(), "Objeto recogido deja de ser interactuable")
	_assert(hud.feedback_label.text.contains("Recogido: Kit de suministros") and hud.feedback_label.text.contains("2.50 / 8.00 kg"), "Feedback confirma recogida y peso")
	_assert(hud.slot_buttons[0].icon != null and hud.selected_icon.texture != null, "HUD muestra icono del objeto recogido")
	_assert(hud.selected_item_label.text.contains("NO CONSUMIBLE"), "HUD indica que el kit no es consumible")
	_assert(hud.consume_button.disabled and hud.touch_consume_button.disabled, "Botones de consumir deshabilitados para no consumibles")

	# Completar 8.0 kg y verificar rechazo por sobrepeso
	main._pickup_world_item(kit_02)
	main._pickup_world_item(big_01)
	main._pickup_world_item(big_02)
	_assert(cond.inventory.get_occupied_count() == 4 and is_equal_approx(cond.carried_weight_kg, 8.0), "Cuatro pesados ocupan 4 espacios con 8.00 kg")
	main._pickup_world_item(water_01)
	_assert(cond.inventory.get_occupied_count() == 4 and is_equal_approx(cond.carried_weight_kg, 8.0), "Quinto objeto rechazado por peso no altera inventario")
	_assert(water_01.can_interact() and not main.world_state.is_collected("e02_agua_01"), "Objeto rechazado por peso permanece en el mundo")
	_assert(hud.feedback_label.text.contains("Exceso de peso") and hud.feedback_label.text.contains("8.50 / 8.00 kg"), "Feedback de sobrepeso explica el rechazo")
	_assert(hud.slot_buttons[3].icon != null and is_equal_approx(cond.get_load_ratio(), 1.0), "HUD refleja carga maxima (ratio 1.0)")

	# Soltar objeto seguro y persistir en sesion
	main._on_slot_selected(0)
	main._on_drop_requested()
	_assert(cond.inventory.get_occupied_count() == 3 and is_equal_approx(cond.carried_weight_kg, 5.5), "Soltar kit reduce inventario a 3 objetos y 5.50 kg")
	_assert(main.world_state.get_dropped_count("e02") == 1, "Soltado en e02 registrado en estado de sesion")
	_assert(hud.feedback_label.text.contains("Soltado: Kit de suministros"), "Feedback confirma soltado seguro")
	var dropped_items := _items_by_uid(main.world_items_root)
	_assert(dropped_items.has("drop_e02_001"), "Objeto soltado aparece en ElementosMundo con UID de sesion")

	await main._load_scenario("e02")
	await physics_frame
	var all_items := _items_by_uid(main)
	_assert(all_items.size() == 8, "Recargar e02 conserva 7 suministros no recogidos + 1 soltado")
	for collected_uid in ["e02_kit_01", "e02_kit_02", "e02_agua_grande_01", "e02_agua_grande_02"]:
		_assert(not all_items.has(collected_uid), "Objeto recogido %s no reaparece al regenerar" % collected_uid)
	_assert(all_items.has("drop_e02_001"), "Objeto soltado sigue presente al regenerar e02")
	_assert(cond.inventory.has_instance("e02_kit_02") and cond.inventory.get_occupied_count() == 3, "Inventario persiste al regenerar e02")
	var dropped_again: WorldItem = all_items["drop_e02_001"] as WorldItem
	main._pickup_world_item(dropped_again)
	_assert(cond.inventory.has_instance("drop_e02_001") and is_equal_approx(cond.carried_weight_kg, 8.0), "Objeto soltado puede volver a recogerse (8.00 kg)")
	_assert(main.world_state.get_dropped_count("e02") == 0, "Recoger objeto soltado elimina su registro de soltado")
	await _destroy_main(main)


func _run_main_c() -> void:
	print("--- Integracion C: limite de espacios, consumo y controles tactiles ---")
	var main: MainController = await _create_loaded_main()
	var player: HybridPlayer = main.player
	var cond: PlayerCondition = main.player_condition
	var hud: HudBasico = main.hud
	await main._load_scenario("e02")
	await physics_frame

	var items := _items_by_uid(main.scenario_generator)
	var light_order := [
		"e02_agua_01", "e02_agua_02", "e02_manzana_01",
		"e02_manzana_02", "e02_sandwich_01", "e02_sandwich_02",
	]
	for uid in light_order:
		main._pickup_world_item(items[uid] as WorldItem)
	_assert(cond.inventory.get_occupied_count() == 6 and is_equal_approx(cond.carried_weight_kg, 2.0), "Seis ligeros llenan 6 espacios con 2.00 kg")
	var isotonic: WorldItem = items["e02_isotonic_01"] as WorldItem
	main._pickup_world_item(isotonic)
	_assert(cond.inventory.get_occupied_count() == 6 and is_equal_approx(cond.carried_weight_kg, 2.0), "Septimo objeto rechazado por espacios no altera inventario")
	_assert(isotonic.can_interact() and not main.world_state.is_collected("e02_isotonic_01"), "Objeto rechazado por espacios permanece en el mundo")
	_assert(hud.feedback_label.text.contains("Mochila llena") and hud.feedback_label.text.contains("Bebida isotonica"), "Feedback de mochila llena explica el rechazo")
	_assert(cond.inventory.selected_index == 0, "Primer espacio ocupado permanece seleccionado")

	for index in range(6):
		_assert(hud.slot_buttons[index].icon != null, "HUD espacio %d muestra icono original" % (index + 1))
	_assert(hud.slot_buttons[0].text.contains(">") and hud.slot_buttons[0].text.contains("Agua"), "HUD marca espacio seleccionado con simbolo y texto")
	_assert(hud.selected_icon.texture != null and hud.selected_item_label.text.contains("Agua") and hud.selected_item_label.text.contains("Hidratacion +25"), "HUD detalla objeto seleccionado y efecto")
	_assert(not hud.consume_button.disabled and not hud.drop_button.disabled, "Acciones habilitadas para consumible seleccionado")

	# Botones tactiles equivalentes sin teclado
	hud.touch_inventory_button.pressed.emit()
	_assert(not main._inventory_open and not hud.inventory_panel.visible, "Boton tactil cierra mochila")
	hud.touch_inventory_button.pressed.emit()
	_assert(main._inventory_open and hud.inventory_panel.visible, "Boton tactil reabre mochila")
	hud.slot_buttons[1].pressed.emit()
	_assert(cond.inventory.selected_index == 1, "Boton tactil de espacio selecciona indice 1")
	hud.slot_buttons[0].pressed.emit()
	_assert(cond.inventory.selected_index == 0 and hud.selected_item_label.text.contains("Seleccion [1]"), "Volver al espacio 1 actualiza seleccion visible")

	cond.hydration = 50.0
	main._on_condition_changed()
	hud.touch_consume_button.pressed.emit()
	_assert(is_equal_approx(cond.hydration, 75.0), "Boton tactil consumir aplica agua +25 (50 -> 75)")
	_assert(cond.inventory.get_occupied_count() == 5 and is_equal_approx(cond.carried_weight_kg, 1.5), "Consumir libera espacio y actualiza peso a 1.50 kg")
	_assert(hud.feedback_label.text.contains("Consumido: Agua") and hud.feedback_label.text.contains("Hidratacion +25"), "Feedback de consumo informa efecto efectivo")
	_assert(cond.inventory.get_slot(0).is_empty() and hud.consume_button.disabled and hud.touch_consume_button.disabled, "Espacio vacio deshabilita consumir y soltar")
	_assert(hud.selected_item_label.text.contains("vacio"), "HUD muestra estado vacio con texto")

	# Soltar con boton tactil en posicion segura
	await _place_player_at(player, main.scenario_generator.spawn_local_pos)
	hud.slot_buttons[1].pressed.emit()
	_assert(not hud.touch_drop_button.disabled, "Boton tactil soltar se habilita con objeto dropeable")
	hud.touch_drop_button.pressed.emit()
	_assert(cond.inventory.get_occupied_count() == 4 and is_equal_approx(cond.carried_weight_kg, 1.0), "Soltar tactil reduce inventario a 4 objetos y 1.00 kg")
	_assert(main.world_state.get_dropped_count("e02") == 1 and hud.feedback_label.text.contains("Soltado"), "Soltar tactil registra objeto persistente")

	# Interaccion tactil recoge la bebida isotonica cercana
	var station_e02: Node3D = main.scenario_generator.get_node_or_null("Estacion_e02") as Node3D
	await _place_player_on_ground(player, isotonic.global_position.x, isotonic.global_position.z + 0.9, station_e02.global_position.y)
	main.interaction_detector.refresh_now()
	_assert(main.interaction_detector.get_current_target() == isotonic, "Detector selecciona bebida isotonica cercana")
	var touch_interact := hud.get_node("ControlesTactiles/BtnInteractuar") as Button
	touch_interact.pressed.emit()
	_assert(cond.inventory.has_instance("e02_isotonic_01") and cond.inventory.get_occupied_count() == 5, "Boton tactil interactuar recoge suministro")
	_assert(cond.inventory.selected_index == 0, "Nuevo objeto ocupa espacio vacio preferente")
	_assert(hud.selected_item_label.text.contains("Bebida isotonica") and hud.selected_item_label.text.contains("Hidratacion +20") and hud.selected_item_label.text.contains("Energia +10"), "HUD muestra efectos dobles de bebida isotonica")

	# Movimiento y teletransporte tactiles
	var btn_forward := hud.get_node("ControlesTactiles/BtnAdelante") as Button
	btn_forward.button_down.emit()
	_assert(player._touch_move.is_equal_approx(Vector2(0, 1)) and player.has_movement_input(), "Boton tactil adelante inyecta movimiento sin teclado")
	btn_forward.button_up.emit()
	_assert(player._touch_move.is_equal_approx(Vector2.ZERO) and not player.has_movement_input(), "Soltar boton tactil detiene movimiento")
	var pos_before_tp: Vector3 = player.global_position
	var walked_before_tp: float = cond.walked_distance_m
	hud.get_node("ControlesTactiles/BtnTeletransporte").pressed.emit()
	_assert(player.global_position.distance_to(pos_before_tp) > 1.0 and cond.walked_distance_m > walked_before_tp, "Boton tactil de avance ejecuta teletransporte con avance efectivo")
	await _destroy_main(main)
