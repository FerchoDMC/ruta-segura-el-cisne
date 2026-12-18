extends SceneTree

## Suite de pruebas automatizadas de Fase 1 en Godot 4.8 headless.

var _failures: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		print("[PASS] ", msg)
	else:
		_failures += 1
		printerr("[FAIL] ", msg)


func _init() -> void:
	print("=== INICIO PRUEBAS FASE 1 GODOT ===")

	# 1. Repositorio geoespacial
	var repo := RouteRepository.new()
	_assert(repo.load_all(), "RouteRepository carga los 6 JSON reales")
	var e01: Dictionary = repo.get_scenario("e01")
	var e02: Dictionary = repo.get_scenario("e02")
	var lnk01: Dictionary = repo.get_link("lnk_01")
	_assert(not e01.is_empty() and not e02.is_empty(), "Escenarios e01 y e02 existen en scenarios.json")
	_assert(not lnk01.is_empty() and lnk01.get("from_event_id") == "e01" and lnk01.get("to_event_id") == "e02", "Enlace lnk_01 conecta e01 -> e02")

	# 2. Carga de escena principal
	var main_packed: PackedScene = load("res://escenas/main.tscn")
	_assert(main_packed != null, "res://escenas/main.tscn carga correctamente")
	var main_inst: Node = main_packed.instantiate()
	root.add_child(main_inst)
	await process_frame
	await process_frame

	var gen: ScenarioGenerator = main_inst.get_node("ScenarioGenerator")
	var player: HybridPlayer = main_inst.get_node("jugador_hibrido")
	var portal: TeleportPortal = main_inst.get_node("teleport_portal")
	var hud: HudBasico = main_inst.get_node("hud_basico")
	var webxr: WebXRManager = main_inst.get_node("WebXRManager")

	_assert(gen != null and player != null and portal != null and hud != null and webxr != null, "Nodos principales instanciados en Main")

	# 3. Verificacion de escenario e01, colisiones e instancias reutilizables
	_assert(gen.generated_scenario_id == "e01", "Escenario inicial generado es e01")
	var road_node: Node = gen.get_node_or_null("CarreteraGPX")
	var terrain_node: Node = gen.get_node_or_null("TerrenoProceduralProvisional")
	_assert(road_node != null and _has_static_collision(road_node), "Carretera e01 tiene StaticBody3D con colision")
	_assert(terrain_node != null and _has_static_collision(terrain_node), "Terreno e01 tiene StaticBody3D con colision")
	_assert(gen.get_node_or_null("Estacion_e01") != null, "Estacion_e01 instanciada")
	_assert(gen.instanced_props_count >= 18, "Objetos reutilizables instanciados (%d >= 18)" % gen.instanced_props_count)
	_assert(gen.spawn_local_pos.is_finite() and gen.portal_local_pos.is_finite(), "Posiciones de aparicion y portal validas")
	_assert(player.global_position.distance_to(gen.spawn_local_pos) < 1.0, "Jugador posicionado en spawn valido de e01")

	# 4. Verificacion de reproducibilidad con semilla
	var spawn_a: Vector3 = gen.spawn_local_pos
	gen.generate_from_scenario(repo, e01)
	_assert(gen.spawn_local_pos.is_equal_approx(spawn_a), "Generacion procedural reproducible con misma semilla")

	# 5. Verificacion de PlayerCondition (sin doble conteo)
	var cond := PlayerCondition.new()
	cond.apply_locomotion_step(8.0, 5.0, 1.0)
	var stamina_after_walk: float = cond.stamina
	_assert(is_equal_approx(cond.walked_distance_m, 8.0), "walked_distance_m registra 8.0 m")
	_assert(stamina_after_walk < 100.0, "Resistencia disminuye al caminar (%.2f)" % stamina_after_walk)
	cond.apply_portal_transition("e02", 4.4864, 1596.091)
	_assert(is_equal_approx(cond.stamina, stamina_after_walk), "Estado de resistencia conservado tras portal")
	_assert(is_equal_approx(cond.walked_distance_m, 8.0), "Portal no modifica walked_distance_m")
	_assert(is_equal_approx(cond.portal_skipped_distance_m, 1596.091), "portal_skipped_distance_m registra 1596.091 m")
	_assert(is_equal_approx(cond.virtual_distance_m, cond.walked_distance_m + cond.portal_skipped_distance_m), "Sin doble contabilizacion de distancia")

	# 6. Verificacion de generacion de e02 (Estacion de hidratacion)
	gen.generate_from_scenario(repo, e02)
	await process_frame
	_assert(gen.generated_scenario_id == "e02", "Escenario e02 generado correctamente")
	_assert(gen.get_node_or_null("Estacion_e02") != null, "Estacion_e02 instanciada")

	# 7. HUD, FPS 2D/3D y WebXR fallback
	_assert(hud.fps_label != null and hud.vr_button != null and hud.stamina_bar != null, "HUD 2D y contador FPS 2D presentes")
	_assert(player.fps_label_3d != null and player.xr_camera != null and player.window_camera != null, "Camaras duales y Label3D FPS 3D presentes")
	_assert(not webxr.is_vr_supported() and not webxr.is_vr_active(), "WebXR maneja ausencia en escritorio sin bloquear modo ventana")

	main_inst.queue_free()
	await process_frame

	print("=== FIN PRUEBAS FASE 1 GODOT: fallos = %d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _has_static_collision(node: Node) -> bool:
	for child in node.get_children():
		if child is StaticBody3D:
			for sub in child.get_children():
				if sub is CollisionShape3D and sub.shape != null:
					return true
	return false
