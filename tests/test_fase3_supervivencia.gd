extends SceneTree

## Pruebas unitarias Fase 3: supervivencia, peso, descanso, FPS y portal.

var _failures: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		print("[PASS] ", msg)
	else:
		_failures += 1
		printerr("[FAIL] ", msg)


func _init() -> void:
	print("=== INICIO PRUEBAS FASE 3 - SUPERVIVENCIA ===")
	_test_initial_values_and_limits()
	_test_weight_formulas()
	_test_weight_affects_drain_and_speed()
	_test_low_stamina_penalty()
	_test_fps_independence_movement()
	_test_no_passive_recovery()
	_test_rest_recovery_and_fps_independence()
	_test_consumable_recovery()
	_test_portal_preserves_state_without_drain()
	_test_configurability()
	print("=== FIN PRUEBAS FASE 3 - SUPERVIVENCIA: fallos = %d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _test_initial_values_and_limits() -> void:
	var cond := PlayerCondition.new()
	var cfg := cond.config
	_assert(is_equal_approx(cond.stamina, 100.0) and is_equal_approx(cond.hydration, 70.0), "Valores iniciales: resistencia 100, hidratacion 70")
	_assert(is_equal_approx(cond.energy, 75.0) and is_zero_approx(cond.fatigue), "Valores iniciales: energia 75, fatiga 0")
	_assert(is_zero_approx(cond.carried_weight_kg) and is_zero_approx(cond.get_load_ratio()), "Peso y carga iniciales nulos")
	_assert(is_equal_approx(cfg.rest_stamina_recovery_per_sec, 6.5), "Recuperacion de resistencia de descanso configurada (6.5/s)")
	_assert(is_equal_approx(LocomotionController.new().base_walk_speed, 3.2), "Velocidad base existente conservada en 3.2 m/s")

	cond.apply_locomotion_step(100000.0, 40.0, 0.0)
	_assert(is_zero_approx(cond.stamina) and is_zero_approx(cond.hydration) and is_zero_approx(cond.energy), "Desgaste extremo mantiene indicadores en limite inferior 0")
	_assert(is_equal_approx(cond.fatigue, cfg.max_stat_value), "Fatiga extrema limitada a 100")
	cond.start_resting()
	cond.apply_rest_step(100000.0)
	_assert(is_equal_approx(cond.stamina, 100.0) and is_zero_approx(cond.fatigue), "Descanso prolongado limita resistencia a 100 y fatiga a 0")


func _test_weight_formulas() -> void:
	var cond := PlayerCondition.new()
	var cfg := cond.config
	_assert(is_equal_approx(cond.get_weight_speed_multiplier(), 1.0), "Sin carga: multiplicador de velocidad 1.0")
	_assert(is_equal_approx(cond.get_weight_consumption_multiplier(), 1.0), "Sin carga: multiplicador de consumo 1.0")

	cond.inventory.add_item("kit_suministros", "peso_1")
	cond.inventory.add_item("agua_grande", "peso_2")
	_assert(is_equal_approx(cond.carried_weight_kg, 4.0) and is_equal_approx(cond.get_load_ratio(), 0.5), "Carga de 4.0 kg sobre 8.0 kg: ratio 0.5")
	_assert(is_equal_approx(cond.get_weight_speed_multiplier(), 1.0 - 0.35 * 0.5), "Ratio 0.5: velocidad = 1 - 0.35*0.5 = 0.825")
	_assert(is_equal_approx(cond.get_weight_consumption_multiplier(), 1.0 + 0.60 * 0.5), "Ratio 0.5: consumo = 1 + 0.60*0.5 = 1.30")

	cond.inventory.add_item("kit_suministros", "peso_3")
	cond.inventory.add_item("agua_grande", "peso_4")
	_assert(is_equal_approx(cond.carried_weight_kg, 8.0) and is_equal_approx(cond.get_load_ratio(), 1.0), "Carga maxima: 8.0 kg, ratio 1.0")
	_assert(is_equal_approx(cond.get_weight_speed_multiplier(), 0.65), "Carga maxima: velocidad = 0.65")
	_assert(is_equal_approx(cond.get_weight_consumption_multiplier(), 1.60), "Carga maxima: consumo = 1.60")
	_assert(is_equal_approx(cfg.max_carried_weight_kg, 8.0), "Capacidad maxima configurada en 8.0 kg")


func _test_weight_affects_drain_and_speed() -> void:
	var empty := PlayerCondition.new()
	var loaded := PlayerCondition.new()
	loaded.inventory.add_item("kit_suministros", "drenaje_1")
	loaded.inventory.add_item("agua_grande", "drenaje_2")
	loaded.inventory.add_item("kit_suministros", "drenaje_3")
	loaded.inventory.add_item("agua_grande", "drenaje_4")
	_assert(is_equal_approx(loaded.carried_weight_kg, 8.0), "Condicion cargada a 8.0 kg para prueba de desgaste")

	empty.apply_locomotion_step(10.0, 0.0, 1.0)
	loaded.apply_locomotion_step(10.0, 0.0, 1.0)
	var empty_drain: float = 100.0 - empty.stamina
	var loaded_drain: float = 100.0 - loaded.stamina
	_assert(is_equal_approx(empty_drain, 10.0 * 0.45), "Sin carga: 10 m consumen 4.50 de resistencia")
	_assert(is_equal_approx(loaded_drain, 10.0 * 0.45 * 1.60), "Con 8.0 kg: 10 m consumen 7.20 de resistencia (x1.60)")
	_assert(loaded_drain > empty_drain * 1.59, "El incremento de carga produce mayor consumo perceptible")

	var loco := LocomotionController.new()
	var empty_velocity: Vector3 = loco.compute_horizontal_velocity(Vector2(0, 1), Vector3.FORWARD, Vector3.RIGHT, empty.get_speed_multiplier())
	var loaded_velocity: Vector3 = loco.compute_horizontal_velocity(Vector2(0, 1), Vector3.FORWARD, Vector3.RIGHT, loaded.get_speed_multiplier())
	_assert(is_equal_approx(empty_velocity.length(), 3.2), "Velocidad efectiva sin carga = 3.2 m/s")
	_assert(is_equal_approx(loaded_velocity.length(), 3.2 * 0.65), "Velocidad efectiva con 8.0 kg = 2.08 m/s (x0.65)")


func _test_low_stamina_penalty() -> void:
	var cond := PlayerCondition.new()
	cond.stamina = 10.0
	_assert(is_equal_approx(cond.get_speed_multiplier(), 0.6), "Resistencia baja sin carga conserva penalizacion x0.60")
	cond.inventory.add_item("kit_suministros", "low_1")
	cond.inventory.add_item("agua_grande", "low_2")
	cond.inventory.add_item("kit_suministros", "low_3")
	cond.inventory.add_item("agua_grande", "low_4")
	_assert(is_equal_approx(cond.get_speed_multiplier(), 0.65 * 0.6), "Carga maxima y resistencia baja combinan multiplicadores (0.39)")


func _test_fps_independence_movement() -> void:
	var slow := PlayerCondition.new()
	var fast := PlayerCondition.new()
	# Mismo recorrido total (1.2 m) repartido en 120 pasos vs 30 pasos.
	for _i in range(120):
		slow.apply_locomotion_step(0.01, 5.0, 1.0 / 60.0)
	for _i in range(30):
		fast.apply_locomotion_step(0.04, 5.0, 1.0 / 15.0)
	_assert(absf(slow.walked_distance_m - fast.walked_distance_m) < 0.0001, "Misma distancia efectiva con 60 y 15 FPS simulados")
	_assert(absf(slow.stamina - fast.stamina) < 0.0001, "Consumo de resistencia depende de distancia, no de FPS (%.4f vs %.4f)" % [slow.stamina, fast.stamina])
	_assert(absf(slow.hydration - fast.hydration) < 0.0001, "Consumo de hidratacion independiente de FPS")
	_assert(absf(slow.energy - fast.energy) < 0.0001, "Consumo de energia independiente de FPS")
	_assert(absf(slow.fatigue - fast.fatigue) < 0.0001, "Ganancia de fatiga independiente de FPS")


func _test_no_passive_recovery() -> void:
	var cond := PlayerCondition.new()
	cond.stamina = 95.0
	cond.fatigue = 40.0
	var hydration_before := cond.hydration
	var energy_before := cond.energy
	for _i in range(600):
		cond.apply_locomotion_step(0.0, 5.0, 1.0 / 60.0)
	_assert(is_equal_approx(cond.stamina, 95.0), "Sin desplazamiento ni descanso explicito no hay recuperacion pasiva de resistencia")
	_assert(is_equal_approx(cond.fatigue, 40.0), "Sin descanso explicito la fatiga no disminuye")
	_assert(is_equal_approx(cond.hydration, hydration_before) and is_equal_approx(cond.energy, energy_before), "Quietud sin descanso no altera hidratacion ni energia")


func _test_rest_recovery_and_fps_independence() -> void:
	var cond := PlayerCondition.new()
	cond.stamina = 40.0
	cond.fatigue = 60.0
	var hydration_before := cond.hydration
	var energy_before := cond.energy
	_assert(cond.start_resting(), "Inicio de descanso explicito aceptado")
	_assert(cond.is_resting, "Estado de descanso activo")
	cond.apply_rest_step(2.0)
	_assert(is_equal_approx(cond.stamina, 40.0 + 6.5 * 2.0), "Descanso 2 s recupera 13.0 de resistencia")
	_assert(is_equal_approx(cond.fatigue, 60.0 - 4.0 * 2.0), "Descanso 2 s reduce 8.0 de fatiga")
	_assert(is_equal_approx(cond.hydration, hydration_before) and is_equal_approx(cond.energy, energy_before), "Descanso no recupera hidratacion ni energia por si solo")
	cond.stamina = 99.0
	cond.fatigue = 1.0
	cond.apply_rest_step(5.0)
	_assert(is_equal_approx(cond.stamina, 100.0) and is_zero_approx(cond.fatigue), "Descanso respeta limites 0..100")
	_assert(cond.stop_resting() and not cond.is_resting, "Fin de descanso explicito")
	var after_stop_stamina := cond.stamina
	cond.apply_rest_step(1.0)
	_assert(is_equal_approx(cond.stamina, after_stop_stamina), "Sin descanso activo no se aplica recuperacion")

	var slow := PlayerCondition.new()
	var fast := PlayerCondition.new()
	slow.stamina = 40.0
	slow.fatigue = 60.0
	fast.stamina = 40.0
	fast.fatigue = 60.0
	slow.start_resting()
	fast.start_resting()
	for _i in range(120):
		slow.apply_rest_step(1.0 / 120.0)
	for _i in range(6):
		fast.apply_rest_step(1.0 / 6.0)
	_assert(absf(slow.stamina - fast.stamina) < 0.001 and absf(slow.fatigue - fast.fatigue) < 0.001, "Recuperacion de descanso independiente de FPS para 1 s simulado (%.4f vs %.4f)" % [slow.stamina, fast.stamina])


func _test_consumable_recovery() -> void:
	var cond := PlayerCondition.new()
	cond.hydration = 30.0
	cond.energy = 20.0
	cond.inventory.add_item("agua", "rec_agua")
	cond.consume_selected()
	_assert(is_equal_approx(cond.hydration, 55.0), "Agua recupera +25 de hidratacion (30 -> 55)")
	cond.inventory.add_item("sandwich", "rec_sandwich")
	cond.consume_selected()
	_assert(is_equal_approx(cond.energy, 50.0), "Sandwich recupera +30 de energia (20 -> 50)")
	cond.inventory.add_item("bebida_isotonica", "rec_iso")
	cond.consume_selected()
	_assert(is_equal_approx(cond.hydration, 75.0) and is_equal_approx(cond.energy, 60.0), "Bebida isotonica recupera +20 hidratacion y +10 energia")
	cond.hydration = 90.0
	cond.energy = 90.0
	cond.inventory.add_item("agua_grande", "rec_grande")
	var big := cond.consume_selected()
	_assert(bool(big.get("ok", false)) and is_equal_approx(cond.hydration, 100.0) and is_equal_approx(cond.energy, 90.0), "Agua grande +60 respeta limite 100 de hidratacion")


func _test_portal_preserves_state_without_drain() -> void:
	var cond := PlayerCondition.new()
	cond.apply_locomotion_step(8.0, 5.0, 1.0)
	cond.inventory.add_item("kit_suministros", "portal_1")
	cond.inventory.add_item("manzana", "portal_2")
	var stamina_before := cond.stamina
	var hydration_before := cond.hydration
	var energy_before := cond.energy
	var fatigue_before := cond.fatigue
	var walked_before := cond.walked_distance_m
	var weight_before := cond.carried_weight_kg
	cond.start_resting()
	cond.apply_portal_transition("e02", 4.4864, 1596.091)
	_assert(not cond.is_resting, "Portal cancela descanso activo")
	_assert(is_equal_approx(cond.stamina, stamina_before) and is_equal_approx(cond.hydration, hydration_before), "Portal no descuenta resistencia ni hidratacion")
	_assert(is_equal_approx(cond.energy, energy_before) and is_equal_approx(cond.fatigue, fatigue_before), "Portal no descuenta energia ni aumenta fatiga")
	_assert(cond.inventory.get_occupied_count() == 2 and cond.inventory.has_instance("portal_1") and cond.inventory.has_instance("portal_2"), "Portal conserva inventario e identidades")
	_assert(is_equal_approx(cond.carried_weight_kg, weight_before) and is_equal_approx(cond.carried_weight_kg, 2.7), "Portal conserva peso transportado (2.70 kg)")
	_assert(cond.current_scenario_id == "e02" and is_equal_approx(cond.current_geo_km, 4.4864), "Portal actualiza escenario y kilometraje")
	_assert(is_equal_approx(cond.walked_distance_m, walked_before), "Portal no altera walked_distance_m")
	_assert(is_equal_approx(cond.portal_skipped_distance_m, 1596.091), "Portal registra distancia omitida")
	_assert(is_equal_approx(cond.virtual_distance_m, walked_before + 1596.091), "Contrato virtual = caminado + omitido se conserva")


func _test_configurability() -> void:
	var cfg := SurvivalConfig.new()
	cfg.initial_hydration = 80.0
	cfg.max_carried_weight_kg = 4.0
	cfg.weight_speed_penalty_at_max = 0.5
	cfg.rest_stamina_recovery_per_sec = 10.0
	var cond := PlayerCondition.new(cfg)
	_assert(is_equal_approx(cond.hydration, 80.0), "Config: hidratacion inicial personalizada (80)")
	cond.inventory.add_item("kit_suministros", "cfg1")
	cond.inventory.add_item("agua_grande", "cfg2")
	_assert(is_equal_approx(cond.get_load_ratio(), 1.0) and is_equal_approx(cond.get_weight_speed_multiplier(), 0.5), "Config: peso maximo y penalizacion personalizados")
	cond.stamina = 50.0
	cond.start_resting()
	cond.apply_rest_step(1.0)
	_assert(is_equal_approx(cond.stamina, 60.0), "Config: tasa de recuperacion de descanso personalizada")
