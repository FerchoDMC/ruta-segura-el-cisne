extends SceneTree

## Pruebas unitarias Fase 3: catalogo, inventario, limites, consumo y duplicados.

const CATALOG_PATH := "res://recursos/objetos/catalogo_objetos.tres"

var _failures: int = 0


func _assert(cond: bool, msg: String) -> void:
	if cond:
		print("[PASS] ", msg)
	else:
		_failures += 1
		printerr("[FAIL] ", msg)


func _init() -> void:
	print("=== INICIO PRUEBAS FASE 3 - INVENTARIO ===")
	_test_catalog()
	_test_initial_state_and_pickup()
	_test_duplicates_and_same_type()
	_test_slot_limit()
	_test_weight_limit()
	_test_consumption_and_clamping()
	_test_non_consumables()
	_test_removal_and_configurability()
	print("=== FIN PRUEBAS FASE 3 - INVENTARIO: fallos = %d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _test_catalog() -> void:
	var catalog: ItemCatalog = load(CATALOG_PATH)
	_assert(catalog != null, "Catalogo de objetos carga como Resource")
	if catalog == null:
		return
	_assert(catalog.items.size() == 7, "Catalogo contiene 7 objetos")
	var expected := {
		"agua": [0.5, 25.0, 0.0, true],
		"manzana": [0.2, 5.0, 15.0, true],
		"sandwich": [0.3, 0.0, 30.0, true],
		"bebida_isotonica": [0.6, 20.0, 10.0, true],
		"botiquin": [0.5, 0.0, 0.0, false],
		"agua_grande": [1.5, 60.0, 0.0, true],
		"kit_suministros": [2.5, 0.0, 0.0, false],
	}
	for item_id in expected.keys():
		var definition := catalog.get_item(str(item_id))
		var values: Array = expected[item_id]
		_assert(definition != null, "Objeto '%s' existe en catalogo" % item_id)
		if definition == null:
			continue
		_assert(is_equal_approx(definition.unit_weight_kg, float(values[0])), "%s: peso %.2f kg" % [definition.display_name, definition.unit_weight_kg])
		_assert(is_equal_approx(definition.hydration_delta, float(values[1])), "%s: hidratacion +%.0f" % [definition.display_name, definition.hydration_delta])
		_assert(is_equal_approx(definition.energy_delta, float(values[2])), "%s: energia +%.0f" % [definition.display_name, definition.energy_delta])
		_assert(definition.consumable == bool(values[3]), "%s: consumible=%s" % [definition.display_name, str(definition.consumable)])
		_assert(definition.icon != null and definition.icon.resource_path.ends_with(".svg"), "%s: icono original SVG cargado" % definition.display_name)
		_assert(definition.model_scene != null and definition.model_scene.can_instantiate(), "%s: modelo 3D reutilizable cargado" % definition.display_name)
		_assert(not definition.description.is_empty(), "%s: descripcion presente" % definition.display_name)


func _test_initial_state_and_pickup() -> void:
	var cond := PlayerCondition.new()
	var inv: InventoryModel = cond.inventory
	_assert(is_equal_approx(cond.stamina, 100.0) and is_equal_approx(cond.hydration, 70.0) and is_equal_approx(cond.energy, 75.0) and is_zero_approx(cond.fatigue), "Estado inicial confirmado: 100/70/75/0")
	_assert(inv.slot_count == 6 and is_equal_approx(inv.max_weight_kg, 8.0), "Inventario inicial: 6 espacios y 8.0 kg")
	_assert(inv.get_occupied_count() == 0 and is_zero_approx(inv.get_carried_weight_kg()), "Inventario inicial vacio y 0.0 kg")
	_assert(is_zero_approx(cond.carried_weight_kg), "Peso transportado inicial 0.0 kg")

	var pickup := inv.add_item("agua", "test_agua_01")
	_assert(bool(pickup.get("ok", false)), "Recogida de botella de agua aceptada")
	_assert(inv.get_occupied_count() == 1, "La botella ocupa un espacio")
	_assert(is_equal_approx(inv.get_carried_weight_kg(), 0.5) and is_equal_approx(cond.carried_weight_kg, 0.5), "Peso actualizado a 0.50 kg")
	_assert(inv.selected_index == 0, "Primer objeto recogido queda seleccionado en espacio vacio")
	_assert(str(inv.get_selected_item().get("item_id", "")) == "agua", "Objeto seleccionado es agua")

	var consume := cond.consume_selected()
	_assert(bool(consume.get("ok", false)), "Consumo de agua aceptado")
	_assert(is_equal_approx(cond.hydration, 95.0), "Hidratacion 70 -> 95 tras consumir agua")
	_assert(is_equal_approx(cond.energy, 75.0), "Energia no cambia al consumir agua")
	_assert(inv.get_occupied_count() == 0 and is_zero_approx(inv.get_carried_weight_kg()), "El agua desaparece del inventario y el peso vuelve a 0")
	_assert(inv.get_selected_item().is_empty(), "Espacio seleccionado queda vacio tras consumir")


func _test_duplicates_and_same_type() -> void:
	var inv := InventoryModel.new(load(CATALOG_PATH), 6, 8.0)
	var first := inv.add_item("manzana", "manzana_uid_1")
	var second := inv.add_item("manzana", "manzana_uid_2")
	_assert(bool(first.get("ok", false)) and bool(second.get("ok", false)), "Se aceptan dos manzanas de instancias distintas")
	_assert(inv.get_occupied_count() == 2 and is_equal_approx(inv.get_carried_weight_kg(), 0.4), "Dos manzanas ocupan dos espacios y pesan 0.40 kg")

	var duplicate := inv.add_item("manzana", "manzana_uid_1")
	_assert(not bool(duplicate.get("ok", false)) and str(duplicate.get("reason", "")) == InventoryModel.REASON_DUPLICATE, "Misma instancia (pickup_uid) rechazada por duplicado")
	_assert(inv.get_occupied_count() == 2 and is_equal_approx(inv.get_carried_weight_kg(), 0.4), "Duplicado rechazado no altera espacios ni peso")


func _test_slot_limit() -> void:
	var inv := InventoryModel.new(load(CATALOG_PATH), 6, 8.0)
	var entries := [
		["agua", "s1"], ["manzana", "s2"], ["sandwich", "s3"],
		["bebida_isotonica", "s4"], ["manzana", "s5"], ["sandwich", "s6"],
	]
	for entry in entries:
		var result := inv.add_item(str(entry[0]), str(entry[1]))
		_assert(bool(result.get("ok", false)), "Entrada ligera %s aceptada" % str(entry[1]))
	_assert(inv.get_occupied_count() == 6 and is_equal_approx(inv.get_carried_weight_kg(), 2.1), "Seis objetos ligeros llenan espacios con solo 2.10 kg")
	var rejected := inv.add_item("agua", "s7")
	_assert(not bool(rejected.get("ok", false)) and str(rejected.get("reason", "")) == InventoryModel.REASON_NO_SLOTS, "Septimo objeto rechazado por limite de espacios")
	_assert(inv.get_occupied_count() == 6 and is_equal_approx(inv.get_carried_weight_kg(), 2.1), "Rechazo por espacios no modifica el inventario")


func _test_weight_limit() -> void:
	var inv := InventoryModel.new(load(CATALOG_PATH), 6, 8.0)
	_assert(bool(inv.add_item("kit_suministros", "w1").get("ok", false)), "Kit 1 (2.50 kg) aceptado")
	_assert(bool(inv.add_item("kit_suministros", "w2").get("ok", false)), "Kit 2 (5.00 kg) aceptado")
	_assert(bool(inv.add_item("agua_grande", "w3").get("ok", false)), "Agua grande 1 (6.50 kg) aceptada")
	_assert(bool(inv.add_item("agua_grande", "w4").get("ok", false)), "Agua grande 2 alcanza exactamente 8.00 kg")
	_assert(is_equal_approx(inv.get_carried_weight_kg(), 8.0) and inv.get_occupied_count() == 4, "Peso maximo exacto permitido con 2 espacios libres")
	var rejected := inv.add_item("agua", "w5")
	_assert(not bool(rejected.get("ok", false)) and str(rejected.get("reason", "")) == InventoryModel.REASON_OVERWEIGHT, "Quinto objeto rechazado por exceso de peso aunque hay espacios")
	_assert(is_equal_approx(float(rejected.get("projected_weight_kg", 0.0)), 8.5), "Rechazo por peso informa 8.50 kg proyectados")
	_assert(inv.get_occupied_count() == 4 and is_equal_approx(inv.get_carried_weight_kg(), 8.0), "Rechazo por peso no modifica el inventario")


func _test_consumption_and_clamping() -> void:
	var cond := PlayerCondition.new()
	var inv: InventoryModel = cond.inventory
	cond.hydration = 98.0
	inv.add_item("agua", "cap_agua")
	var water := cond.consume_selected()
	_assert(bool(water.get("ok", false)) and is_equal_approx(cond.hydration, 100.0), "Agua con hidratacion 98 limita el resultado a 100")
	_assert(is_equal_approx(float(water.get("hydration_gain", 0.0)), 2.0), "Ganancia efectiva de agua informada: +2 (nominal +25)")

	cond.energy = 95.0
	inv.add_item("sandwich", "cap_sandwich")
	var sandwich := cond.consume_selected()
	_assert(bool(sandwich.get("ok", false)) and is_equal_approx(cond.energy, 100.0), "Sandwich con energia 95 limita el resultado a 100")
	_assert(is_equal_approx(float(sandwich.get("energy_gain", 0.0)), 5.0), "Ganancia efectiva de sandwich informada: +5 (nominal +30)")

	var cond2 := PlayerCondition.new()
	cond2.energy = 80.0
	cond2.inventory.add_item("manzana", "efecto_manzana")
	var apple := cond2.consume_selected()
	_assert(bool(apple.get("ok", false)) and is_equal_approx(cond2.hydration, 75.0) and is_equal_approx(cond2.energy, 95.0), "Manzana aplica +5 hidratacion y +15 energia")
	cond2.inventory.add_item("bebida_isotonica", "efecto_iso")
	cond2.hydration = 70.0
	cond2.energy = 75.0
	var isotonic := cond2.consume_selected()
	_assert(bool(isotonic.get("ok", false)) and is_equal_approx(cond2.hydration, 90.0) and is_equal_approx(cond2.energy, 85.0), "Bebida isotonica aplica +20 hidratacion y +10 energia")


func _test_non_consumables() -> void:
	var cond := PlayerCondition.new()
	var inv: InventoryModel = cond.inventory
	inv.add_item("botiquin", "no_consumible_botiquin")
	var before_hydration := cond.hydration
	var before_energy := cond.energy
	var botiquin := cond.consume_selected()
	_assert(not bool(botiquin.get("ok", false)) and str(botiquin.get("reason", "")) == "not_consumable", "Botiquin no se puede consumir")
	_assert(inv.get_occupied_count() == 1 and is_equal_approx(cond.hydration, before_hydration) and is_equal_approx(cond.energy, before_energy), "Rechazo de botiquin conserva objeto e indicadores")

	inv.add_item("kit_suministros", "no_consumible_kit")
	inv.select_slot(1)
	var kit := cond.consume_selected()
	_assert(not bool(kit.get("ok", false)) and str(kit.get("reason", "")) == "not_consumable", "Kit de suministros no se puede consumir")
	_assert(inv.get_occupied_count() == 2 and is_equal_approx(inv.get_carried_weight_kg(), 3.0), "Botiquin y kit permanecen en inventario (3.00 kg)")


func _test_removal_and_configurability() -> void:
	var inv := InventoryModel.new(load(CATALOG_PATH), 6, 8.0)
	inv.add_item("manzana", "drop_unit")
	var removal := inv.remove_selected("drop")
	_assert(bool(removal.get("ok", false)) and str(removal.get("item_id", "")) == "manzana", "Eliminacion/soltado devuelve el objeto seleccionado")
	_assert(inv.get_occupied_count() == 0 and is_zero_approx(inv.get_carried_weight_kg()), "Eliminacion actualiza espacios y peso")
	_assert(not bool(inv.remove_selected("drop").get("ok", false)), "No se puede eliminar un espacio vacio")

	var config := SurvivalConfig.new()
	config.inventory_slots = 3
	config.max_carried_weight_kg = 1.0
	var cond := PlayerCondition.new(config, load(CATALOG_PATH))
	var small: InventoryModel = cond.inventory
	_assert(small.slot_count == 3 and is_equal_approx(small.max_weight_kg, 1.0), "Espacios y capacidad maxima son configurables")
	_assert(bool(small.add_item("bebida_isotonica", "c1").get("ok", false)), "Config 3 espacios / 1 kg: isotonica 0.60 kg aceptada")
	_assert(bool(small.add_item("sandwich", "c2").get("ok", false)), "Config 3 espacios / 1 kg: sandwich 0.30 kg aceptada (0.90 kg)")
	var over := small.add_item("manzana", "c3")
	_assert(not bool(over.get("ok", false)) and str(over.get("reason", "")) == InventoryModel.REASON_OVERWEIGHT, "Config 3 espacios / 1 kg: manzana rechazada por peso (1.10 kg)")
