extends SceneTree

## Pruebas fisicas multiframe obligatorias para Hotfix 1.1 (colisiones y SafeSpawnResolver).

var _failures: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		print("[PASS] ", msg)
	else:
		_failures += 1
		printerr("[FAIL] ", msg)


func _init() -> void:
	print("=== INICIO PRUEBAS FISICAS HOTFIX 1.1 ===")

	var main_packed: PackedScene = load("res://escenas/main.tscn")
	_assert(main_packed != null, "Escena principal carga")
	var main_inst: MainController = main_packed.instantiate() as MainController
	root.add_child(main_inst)

	# Esperar a que SafeSpawnResolver resuelva e01
	for _i in range(8):
		await physics_frame

	var gen: ScenarioGenerator = main_inst.scenario_generator
	var player: HybridPlayer = main_inst.player
	var cond: PlayerCondition = main_inst.player_condition

	# 1. Verificar normales de malla de carretera hacia arriba (+Y)
	var road_mi: MeshInstance3D = gen.get_node_or_null("CarreteraGPX") as MeshInstance3D
	_assert(road_mi != null and road_mi.mesh != null, "CarreteraGPX presente con malla")
	if road_mi and road_mi.mesh:
		var arrays: Array = road_mi.mesh.surface_get_arrays(0)
		var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
		_assert(normals.size() > 0 and normals[0].y > 0.7, "Normal de carretera apunta hacia arriba (+Y = %.3f)" % (normals[0].y if normals.size() > 0 else -1.0))

	# 2. Verificar resolucion de SafeSpawnResolver en e01
	var res: Dictionary = main_inst.last_spawn_resolution
	_assert(bool(res.get("ok", false)), "SafeSpawnResolver resolvio aparicion valida en e01")
	_assert(Vector3(res.get("hit_normal", Vector3.ZERO)).y >= 0.7, "Normal detectada por raycast es caminable")
	_assert(player.locomotion_enabled, "Locomocion habilitada tras validar spawn")

	var start_y: float = player.global_position.y
	var start_z: float = player.global_position.z

	# 3. Estabilidad durante 300 frames fisicos (~5 segundos a 60 Hz) sin entradas
	for _f in range(300):
		await physics_frame

	var y_after_5s: float = player.global_position.y
	_assert(absf(y_after_5s - start_y) < 0.25, "Jugador estable 5s sin atravesar suelo (start_y=%.3f, y_5s=%.3f)" % [start_y, y_after_5s])
	_assert(player.is_on_floor(), "is_on_floor() es true tras 5 segundos en e01")
	_assert(player.fall_recovery_count == 0, "Cero recuperaciones de caida en estado estable")
	_assert(cond.walked_distance_m < 0.05, "Sin movimiento horizontal no se contabiliza distancia (%.4f m)" % cond.walked_distance_m)

	# 4. Desplazamiento por la carretera durante 60 frames fisicos
	player.set_touch_move_input(Vector2(0, 1))
	for _m in range(60):
		await physics_frame
	player.set_touch_move_input(Vector2.ZERO)

	_assert(player.global_position.z < start_z - 1.0, "Jugador avanza por la carretera (z: %.2f -> %.2f)" % [start_z, player.global_position.z])
	_assert(player.is_on_floor(), "Jugador permanece sobre el suelo tras caminar")
	_assert(cond.walked_distance_m > 1.0, "Distancia caminada registrada (%.2f m)" % cond.walked_distance_m)

	var walked_before_portal: float = cond.walked_distance_m
	var stamina_before_portal: float = cond.stamina

	# 5. Transicion por portal a e02 y verificacion de estabilidad fisica en e02
	main_inst._complete_portal_transition("e02", 4.4864, 1596.091)
	_assert(is_equal_approx(cond.stamina, stamina_before_portal), "Resistencia conservada inmediatamente tras portal (%.2f)" % cond.stamina)
	for _t in range(10):
		await physics_frame

	_assert(cond.current_scenario_id == "e02", "Transicion de portal completada a e02")
	_assert(cond.stamina >= stamina_before_portal and cond.stamina < 100.0, "Resistencia no se reinicia a 100 tras portal (%.2f)" % cond.stamina)
	_assert(is_equal_approx(cond.walked_distance_m, walked_before_portal), "Portal no altera walked_distance_m")
	_assert(is_equal_approx(cond.virtual_distance_m, cond.walked_distance_m + cond.portal_skipped_distance_m), "Sin doble contabilizacion")
	_assert(bool(main_inst.last_spawn_resolution.get("ok", false)), "SafeSpawnResolver valido en e02")

	for _f2 in range(60):
		await physics_frame
	_assert(player.is_on_floor(), "Jugador estable en el suelo de e02 (is_on_floor() == true)")

	# 6. Prueba de recuperacion ante caida fuera del escenario
	var walked_pre_fall: float = cond.walked_distance_m
	var safe_y_e02: float = player.global_position.y
	player.global_position.y = safe_y_e02 - 15.0
	await physics_frame
	await physics_frame
	_assert(player.fall_recovery_count == 1, "Recuperacion de caida activada (count=1)")
	_assert(absf(player.global_position.y - safe_y_e02) < 1.0, "Jugador recuperado sobre el escenario (y=%.2f, esperado=%.2f)" % [player.global_position.y, safe_y_e02])
	_assert(is_equal_approx(player.velocity.y, 0.0), "Velocidad vertical reiniciada tras recuperacion")
	_assert(is_equal_approx(cond.walked_distance_m, walked_pre_fall), "Caida vertical no se contabiliza como distancia caminada")

	main_inst.queue_free()
	await process_frame

	print("=== FIN PRUEBAS FISICAS HOTFIX 1.1: fallos = %d ===" % _failures)
	quit(1 if _failures > 0 else 0)
