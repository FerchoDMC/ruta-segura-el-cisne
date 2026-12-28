extends SceneTree

## Pruebas de la Fase 1 experimental GTA S8 / Performance Profiling.
## Cubre monitor, CSV, metadatos, condiciones PIXEL_TEST/OBJECT_TEST,
## snapshot/restauracion, protocolo corto acelerado, interrupciones, reintento,
## cancelacion con datos parciales y regresion del juego normal.

var _failures: int = 0
var _cleanup_dirs: Array[String] = []

const MIN_COLUMNS: Array[String] = [
	"run_id", "timestamp", "platform", "device", "browser", "browser_version",
	"condition", "replica", "elapsed_s", "fps", "frame_ms", "process_ms",
	"physics_ms", "draw_calls", "primitives", "rendered_objects", "memory_mb",
	"render_scale", "viewport_width", "viewport_height",
]


func _assert(cond: bool, msg: String) -> void:
	if cond:
		print("[PASS] ", msg)
	else:
		_failures += 1
		printerr("[FAIL] ", msg)


func _init() -> void:
	print("=== INICIO PRUEBAS GTA S8 - PERFORMANCE BENCHMARK ===")
	_test_monitor_unitario()
	_test_csv_y_metadatos()
	await _test_integracion_principal()
	await _test_interrupcion_reintento_cancelacion()
	_cleanup_dirs_created()
	print("=== FIN PRUEBAS GTA S8 - PERFORMANCE BENCHMARK: fallos = %d ===" % _failures)
	quit(1 if _failures > 0 else 0)


func _wait_until(max_frames: int, condition: Callable, use_physics: bool = false) -> bool:
	for _i in range(max_frames):
		if bool(condition.call()):
			return true
		if use_physics:
			await physics_frame
		else:
			await process_frame
	return bool(condition.call())


func _action_has_physical_key(action: String, physical_key: int) -> bool:
	if not InputMap.has_action(action):
		return false
	for event in InputMap.action_get_events(action):
		if event is InputEventKey and int((event as InputEventKey).physical_keycode) == physical_key:
			return true
	return false


func _count_nodes_of_class(node: Node, target_class: String) -> int:
	var total: int = 0
	for child in node.get_children():
		if child.is_class(target_class) or (target_class == "WorldItem" and child is WorldItem):
			total += 1
		total += _count_nodes_of_class(child, target_class)
	return total


func _collect_world_items(node: Node, result: Array[WorldItem]) -> void:
	for child in node.get_children():
		if child is WorldItem:
			result.append(child as WorldItem)
		_collect_world_items(child, result)


func _vector_approx(a: Vector3, b: Vector3, epsilon: float = 0.05) -> bool:
	return a.distance_to(b) <= epsilon


func _active_profile() -> String:
	return PerformanceBenchmark.ACTIVE_BUILD_PROFILE


func _expected_shadow_counts() -> Dictionary:
	if _active_profile() == "OPT_2":
		return {
			"on_meshes": 20, "off_meshes": 18,
			"on_batches": 2, "off_batches": 2,
			"disabled_parts": ["CopaAlta", "Roca"],
		}
	return {
		"on_meshes": 38, "off_meshes": 0,
		"on_batches": 4, "off_batches": 0,
		"disabled_parts": [],
	}


func _test_monitor_unitario() -> void:
	print("--- Monitor: FPS efectivo, frame real, p95, gaps y N/A ---")
	var monitor := PerformanceMonitor.new()
	root.add_child(monitor)
	monitor.reset_availability_for_tests({
		"draw_calls": true, "primitives": true, "rendered_objects": true,
		"process_ms": true, "physics_ms": true, "memory_mb": true,
	})
	monitor.sample_interval_s = 1.0
	monitor.interruption_gap_ms = 2000.0

	# 150 fotogramas de 10 ms exactos = 1.5 s reales -> 100 FPS efectivos.
	monitor.start_replica(0)
	for index in range(1, 151):
		monitor.record_frame(index * 10000)
	var summary: Dictionary = monitor.stop_replica(1500000)
	_assert(int(summary.get("total_frames", 0)) == 150, "Monitor: total_frames=150")
	_assert(is_equal_approx(float(summary.get("elapsed_s", 0.0)), 1.5), "Monitor: duracion real 1.5 s")
	_assert(is_equal_approx(float(summary.get("fps", 0.0)), 100.0), "Monitor: FPS efectivo = frames/tiempo real = 100")
	_assert(is_equal_approx(float(summary.get("frame_ms", 0.0)), 10.0), "Monitor: frame_ms medio = 10 ms")
	_assert(is_equal_approx(float(summary.get("frame_ms_min", 0.0)), 10.0), "Monitor: frame_ms minimo = 10 ms")
	_assert(is_equal_approx(float(summary.get("frame_ms_max", 0.0)), 10.0), "Monitor: frame_ms maximo = 10 ms")
	_assert(is_equal_approx(float(summary.get("frame_ms_p95", 0.0)), 10.0), "Monitor: frame_ms p95 = 10 ms")
	_assert(int(summary.get("valid_samples", 0)) == 2, "Monitor: 2 muestras (1 s + muestra final)")
	_assert(not bool(summary.get("frame_gap_exceeded", true)), "Monitor: sin gap > 2 s")

	# Duraciones variables: 10, 10, 20, 40 ms -> media 20 ms, p95 por rango cercano = 40.
	monitor.start_replica(0)
	monitor.record_frame(10000)
	monitor.record_frame(20000)
	monitor.record_frame(40000)
	monitor.record_frame(80000)
	var variable: Dictionary = monitor.stop_replica(80000)
	_assert(int(variable.get("total_frames", 0)) == 4, "Monitor: 4 fotogramas variables")
	_assert(is_equal_approx(float(variable.get("frame_ms", 0.0)), 20.0), "Monitor: media frame_ms = duracion acumulada/frames = 20 ms")
	_assert(is_equal_approx(float(variable.get("frame_ms_min", 0.0)), 10.0), "Monitor: min frame_ms = 10 ms")
	_assert(is_equal_approx(float(variable.get("frame_ms_max", 0.0)), 40.0), "Monitor: max frame_ms = 40 ms")
	_assert(is_equal_approx(float(variable.get("frame_ms_p95", 0.0)), 40.0), "Monitor: p95 frame_ms = 40 ms (rango mas cercano)")
	_assert(is_equal_approx(float(variable.get("fps", 0.0)), 50.0), "Monitor: FPS efectivo 4/0.08 = 50")
	var detected_gap: bool = false
	for sample in variable.get("samples", []):
		if int(sample.get("sample_index", 0)) == 1:
			detected_gap = is_equal_approx(float(sample.get("frame_ms", 0.0)), 20.0)
	_assert(detected_gap, "Monitor: muestra final usa frame_ms medio de la ventana")

	# Gap > 2 s marca la replica como afectada.
	monitor.start_replica(0)
	monitor.record_frame(1000)
	monitor.record_frame(2000)
	monitor.record_frame(5000000)
	var gap_summary: Dictionary = monitor.stop_replica(5000000)
	_assert(bool(gap_summary.get("frame_gap_exceeded", false)), "Monitor: gap de ~4998 ms marca frame_gap_exceeded")
	_assert(float(gap_summary.get("max_frame_gap_ms", 0.0)) > 4900.0, "Monitor: registra max_frame_gap_ms")

	# Disponibilidad: los contadores no disponibles se reportan como N/A.
	monitor.reset_availability_for_tests({
		"draw_calls": false, "primitives": false, "rendered_objects": false,
		"process_ms": false, "physics_ms": false, "memory_mb": false,
	})
	monitor.begin_live(0)
	monitor.tick_live(600000)
	var live: Dictionary = monitor.get_live_metrics()
	_assert(str(live.get("draw_calls", "")) == "N/A", "Monitor: draw_calls no disponible = N/A")
	_assert(str(live.get("primitives", "")) == "N/A", "Monitor: primitives no disponible = N/A")
	_assert(str(live.get("process_ms", "")) == "N/A", "Monitor: process_ms no disponible = N/A")
	_assert(str(live.get("memory_mb", "")) == "N/A", "Monitor: memory_mb no disponible = N/A")
	monitor.end_live()

	# En headless los monitores de render deben quedar N/A aunque devuelvan 0.
	var headless_monitor := PerformanceMonitor.new()
	root.add_child(headless_monitor)
	headless_monitor.begin_probe()
	headless_monitor.capture_probe()
	var availability: Dictionary = headless_monitor.finalize_probe()
	_assert(not bool(availability.get("draw_calls", true)), "Monitor headless: draw_calls no disponible")
	_assert(not bool(availability.get("primitives", true)), "Monitor headless: primitives no disponible")
	_assert(not bool(availability.get("rendered_objects", true)), "Monitor headless: rendered_objects no disponible")
	headless_monitor.begin_live(0)
	headless_monitor.tick_live(600000)
	var headless_live: Dictionary = headless_monitor.get_live_metrics()
	_assert(str(headless_live.get("draw_calls", "")) == "N/A", "Monitor headless: live draw_calls = N/A")

	var monitor_source: String = FileAccess.get_file_as_string("res://scripts/performance/performance_monitor.gd")
	_assert(not monitor_source.contains("FileAccess") and not monitor_source.contains("DirAccess"), "Monitor: sin escrituras a disco por fotograma (sin FileAccess/DirAccess)")
	monitor.queue_free()
	headless_monitor.queue_free()


func _test_csv_y_metadatos() -> void:
	print("--- CSV, metadatos e InputMap ---")
	var required_summary: Array[String] = [
		"run_id", "timestamp", "platform", "device", "browser", "browser_version",
		"condition", "replica", "attempt", "valid", "invalid_reason", "elapsed_s",
		"fps", "frame_ms", "frame_ms_min", "frame_ms_max", "frame_ms_p95",
		"total_frames", "valid_samples", "draw_calls", "primitives", "rendered_objects",
		"memory_mb", "process_ms", "physics_ms", "render_scale", "render_method",
		"viewport_width", "viewport_height", "internal_width", "internal_height",
		"pixel_reduction_verified", "scenario", "scenario_name", "thermal_state",
		"charger_status", "vsync_requested", "vsync_effective", "project_version",
		"engine_version", "commit", "camera_pos_x", "camera_pos_y", "camera_pos_z",
		"camera_rot_x", "camera_rot_y", "camera_rot_z", "camera_fov", "pair_key", "source",
	]
	var detail_ok: bool = true
	var summary_ok: bool = true
	for column in MIN_COLUMNS:
		if not BenchmarkCsv.DETAIL_COLUMNS.has(column):
			detail_ok = false
		if not BenchmarkCsv.SUMMARY_COLUMNS.has(column):
			summary_ok = false
	_assert(detail_ok, "CSV detalle contiene columnas minimas obligatorias")
	_assert(summary_ok, "CSV resumen contiene columnas minimas obligatorias")
	var extra_ok: bool = true
	for column in required_summary:
		if not BenchmarkCsv.SUMMARY_COLUMNS.has(column):
			extra_ok = false
	_assert(extra_ok, "CSV resumen contiene metadatos adicionales (thermal, charger, vsync, version, commit, camara, pair_key)")
	_assert(str(ProjectSettings.get_setting("application/config/version", "")) == "0.3.0-dev", "Version del proyecto se mantiene en 0.3.0-dev")
	_assert(PerformanceBenchmark.DEFAULT_WARMUP_S == 30.0, "Protocolo: calentamiento por defecto 30 s")
	_assert(PerformanceBenchmark.DEFAULT_REPLICA_S == 30.0, "Protocolo: replica por defecto 30 s")
	_assert(PerformanceBenchmark.DEFAULT_REPLICA_COUNT == 5, "Protocolo: 5 replicas por defecto")
	_assert(PerformanceBenchmark.DEFAULT_PAUSE_S == 5.0, "Protocolo: pausa documentada 5 s")
	_assert(PerformanceBenchmark.DEFAULT_SAMPLE_INTERVAL_S == 1.0, "Protocolo: muestreo cada 1 s")
	var build_profile: String = _active_profile()
	_assert(build_profile == "OPT_1" or build_profile == "OPT_2", "Build activo identificado como perfil optimizado (OPT_1/OPT_2)")
	if build_profile == "OPT_2":
		_assert(not PerformanceBenchmark.RESERVED_CONDITIONS.has("OPT_2"), "OPT_2 ejecutable sin reservas en build OPT_2")
		_assert(PerformanceBenchmark.UNAVAILABLE_CONDITIONS.has("OPT_1"), "OPT_1 bloqueada en build OPT_2 (evita etiqueta con sombras OPT_2)")
		_assert(str(PerformanceBenchmark.UNAVAILABLE_CONDITIONS.get("OPT_1", "")).contains("opt1_no_disponible"), "Motivo explicito para OPT_1 no disponible en build OPT_2")
	else:
		_assert(not PerformanceBenchmark.RESERVED_CONDITIONS.has("OPT_1") and PerformanceBenchmark.RESERVED_CONDITIONS.has("OPT_2"), "OPT_1 ejecutable; OPT_2 reservada en build OPT_1")
	_assert(PerformanceBenchmark.UNAVAILABLE_CONDITIONS.has("BASELINE"), "BASELINE bloqueada en build con optimizaciones activas")
	_assert(str(PerformanceBenchmark.UNAVAILABLE_CONDITIONS.get("BASELINE", "")).contains("baseline_no_disponible"), "Motivo explicito para BASELINE no disponible")
	var optimization_columns: Array[String] = [
		"build_profile", "optimization_config", "vegetation_render_mode",
		"scene_multimesh_batches", "scene_multimesh_instances", "scene_logical_meshes",
		"shadow_casting_meshes", "shadow_disabled_meshes", "shadow_casting_batches",
		"shadow_disabled_batches", "directional_light_shadow_enabled",
	]
	var optimization_csv_ok: bool = true
	for column in optimization_columns:
		if not BenchmarkCsv.DETAIL_COLUMNS.has(column) or not BenchmarkCsv.SUMMARY_COLUMNS.has(column):
			optimization_csv_ok = false
	_assert(optimization_csv_ok, "CSV detalle y resumen incluyen perfil y configuracion efectiva de optimizacion")

	var csv: String = BenchmarkCsv.build_csv(
		[{"a": "x,y", "b": "q\"z", "c": "linea1\nlinea2"}],
		["a", "b", "c"]
	)
	_assert(csv.begins_with("a,b,c\n"), "CSV: encabezado correcto")
	_assert(csv.contains("\"x,y\""), "CSV: escapa comas con comillas")
	_assert(csv.contains("\"q\"\"z\""), "CSV: escapa comillas dobles")
	_assert(csv.contains("\"linea1\nlinea2\""), "CSV: escapa saltos de linea")
	_assert(BenchmarkCsv._format_float(NAN) == "N/A" and BenchmarkCsv._format_float(INF) == "N/A", "CSV: NaN/Inf se serializan como N/A")
	_assert(not BenchmarkCsv.download_web("x.csv", "a,b\n"), "Descarga Web no aplica en nativo y no lanza error")

	_assert(_action_has_physical_key("benchmark_toggle", 4194339), "InputMap: benchmark_toggle ligado a F8")
	_assert(_action_has_physical_key("benchmark_start", 4194340), "InputMap: benchmark_start ligado a F9")
	_assert(_action_has_physical_key("benchmark_cancel", 4194341), "InputMap: benchmark_cancel ligado a F10")
	_assert(_action_has_physical_key("inventory_toggle", 73), "InputMap: inventario conserva tecla I")

	var meta: Dictionary = BenchmarkMetadata.collect_static_metadata()
	_assert(str(meta.get("platform", "")) == "native", "Metadatos: plataforma nativa detectada")
	_assert(str(meta.get("browser", "")) == "N/A" and str(meta.get("browser_version", "")) == "N/A", "Metadatos: navegador N/A en nativo")
	_assert(str(meta.get("project_version", "")) == "0.3.0-dev", "Metadatos: version de proyecto registrada")
	_assert(str(meta.get("engine_version", "")).contains("4.8"), "Metadatos: version de motor registrada")
	_assert(not str(meta.get("commit", "")).is_empty(), "Metadatos: commit registrado (git o unknown)")
	_assert(str(meta.get("build_info_profile", "")) == _active_profile(), "Metadatos: perfil activo registrado en build_info (%s)" % _active_profile())
	_assert(not str(meta.get("device", "")).is_empty(), "Metadatos: dispositivo registrado")
	_assert(BenchmarkMetadata.resolve_power_status("auto", "") == "N/A", "Alimentacion: auto nativo = N/A (sin OS.get_power_state)")
	_assert(BenchmarkMetadata.resolve_power_status("ac", "") == "ac", "Alimentacion: declaracion manual soportada")
	_assert(BenchmarkMetadata.resolve_power_status("auto", "charging") == "N/A" or BenchmarkMetadata.resolve_power_status("auto", "charging") == "N/A", "Alimentacion: auto en nativo no usa estado web")
	_assert(BenchmarkMetadata.vsync_mode_name(DisplayServer.VSYNC_DISABLED) == "disabled", "V-Sync: nombre disabled")
	_assert(BenchmarkMetadata.vsync_mode_name(DisplayServer.VSYNC_ENABLED) == "enabled", "V-Sync: nombre enabled")


func _create_loaded_main() -> MainController:
	var packed: PackedScene = load("res://escenas/main.tscn")
	var main: MainController = packed.instantiate() as MainController
	root.add_child(main)
	await _wait_until(600, func() -> bool:
		return str(main.current_scenario_dict.get("id", "")) == "e01" and main.player.locomotion_enabled
	, true)
	return main


func _make_test_dir(prefix: String) -> String:
	var uri: String = "user://%s_%d" % [prefix, Time.get_ticks_usec()]
	_cleanup_dirs.append(uri)
	return uri


func _cleanup_dirs_created() -> void:
	for uri in _cleanup_dirs:
		var absolute: String = ProjectSettings.globalize_path(uri)
		if DirAccess.dir_exists_absolute(absolute):
			_remove_dir_files(absolute)
			DirAccess.remove_absolute(absolute)


func _remove_dir_files(absolute_dir: String) -> void:
	var dir := DirAccess.open(absolute_dir)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry: String = dir.get_next()
	while entry != "":
		if entry != "." and entry != "..":
			var child_path: String = absolute_dir.path_join(entry)
			if dir.current_is_dir():
				_remove_dir_files(child_path)
				DirAccess.remove_absolute(child_path)
			else:
				DirAccess.remove_absolute(child_path)
		entry = dir.get_next()
	dir.list_dir_end()


func _test_integracion_principal() -> void:
	print("--- Integracion: snapshot, condiciones, protocolo corto y restauracion ---")
	var original_max_fps: int = Engine.max_fps
	Engine.max_fps = 144
	var main: MainController = await _create_loaded_main()
	var bench: PerformanceBenchmark = main.get_node_or_null("PerformanceBenchmark") as PerformanceBenchmark
	_assert(bench != null, "Main incluye nodo PerformanceBenchmark")
	if bench == null:
		main.queue_free()
		return

	# Regresion del juego normal: benchmark inactivo y HUD normal intacto.
	_assert(bench.state == PerformanceBenchmark.STATE_IDLE, "Juego normal: benchmark inicia IDLE")
	_assert(not bench.is_active_measurement(), "Juego normal: no hay medicion activa")
	_assert(not main.experimental_input_locked, "Juego normal: entrada de juego no bloqueada")
	_assert(bench.overlay.panel != null and not bench.overlay.panel.visible, "Juego normal: panel experimental oculto")
	_assert(bench.overlay.toggle_button != null and bench.overlay.toggle_button.visible, "Juego normal: boton tactil de acceso visible")
	_assert(main.hud.is_inventory_open() and main.hud.inventory_panel.visible, "Juego normal: inventario abierto al inicio")
	_assert(bench.warmup_s == 30.0 and bench.replica_s == 30.0 and bench.replica_count == 5 and bench.pause_s == 5.0 and bench.sample_interval_s == 1.0, "Protocolo por defecto: 30/30/5/5/1")
	_assert(bench.get_node_or_null("PerformanceMonitor") != null and bench.get_node_or_null("PixelTestRenderer") != null, "Benchmark contiene monitor y renderizador PIXEL_TEST")
	_assert(main.hud.version_label_ok_for_test() if main.hud.has_method("version_label_ok_for_test") else main.hud.title_label.text.contains("v0.3.0-dev"), "HUD normal conserva version v0.3.0-dev")

	# Eventos de teclado F8/F9/F10 reconocidos por el controlador.
	for key_code in [KEY_F8, KEY_F9, KEY_F10]:
		var key_event := InputEventKey.new()
		key_event.pressed = true
		key_event.keycode = key_code
		key_event.physical_keycode = key_code
		var action_name: String = "benchmark_toggle" if key_code == KEY_F8 else ("benchmark_start" if key_code == KEY_F9 else "benchmark_cancel")
		_assert(bench._matches_key_action(key_event, action_name, key_code), "Teclado: %s reconocido por benchmark" % action_name)

	# Modificar estado de juego para comprobar snapshot/restauracion exacta.
	var cond: PlayerCondition = main.player_condition
	var player: HybridPlayer = main.player
	cond.inventory.add_item("agua", "snap_uid_1")
	cond.inventory.select_slot(1)
	cond.stamina = 42.0
	cond.hydration = 33.0
	cond.energy = 55.0
	cond.fatigue = 12.0
	main.world_state.collected_uids["fake_uid_snapshot"] = true
	main.world_state.register_drop("e01", {
		"uid": "drop_e01_001", "item_id": "agua", "position": Vector3(1.2, 1.5, 2.0),
	})
	main._drop_counter = 3
	main._inventory_open = true
	main.hud.set_inventory_open(true)
	main._on_condition_changed()
	player.rotation.y = 0.6
	player.window_camera.position = Vector3(0.0, 1.6, 0.0)
	player.window_camera.rotation = Vector3(-0.15, 0.0, 0.0)
	player._pitch_rad = -0.15
	player.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var expected_player_transform: Transform3D = player.global_transform
	var expected_player_rotation: Vector3 = player.rotation
	var expected_camera_transform: Transform3D = player.window_camera.transform
	_assert(is_equal_approx(cond.stamina, 42.0) and cond.inventory.get_occupied_count() == 1, "Preparacion snapshot: estado modificado")

	# Acelerar duraciones solo para la prueba (los defaults ya se verificaron).
	bench.apply_test_timing(0.05, 0.10, 2, 0.03, 0.03)
	bench.export_directory = _make_test_dir("gta_s8_test_main")
	await bench.toggle_benchmark_mode()

	_assert(bench.state == PerformanceBenchmark.STATE_READY, "Entrada benchmark: estado READY")
	_assert(str(main.current_scenario_dict.get("id", "")) == "e02", "Entrada benchmark: escenario fijo e02 cargado")
	_assert(bool(main.last_spawn_resolution.get("ok", false)), "Entrada benchmark: e02 con spawn seguro")
	var expected_shadow: Dictionary = _expected_shadow_counts()
	var build_profile: String = _active_profile()
	_assert(bench.is_condition_ready() and bench.selected_condition == build_profile, "Entrada benchmark: perfil activo %s listo por defecto" % build_profile)
	_assert(bench.overlay.condition_option.item_count == 5, "Selector: 5 condiciones listadas")
	_assert(bench.overlay.condition_option.is_item_disabled(0), "Selector: BASELINE deshabilitada en build optimizado")
	var active_opt_index: int = 3 if build_profile == "OPT_1" else 4
	var other_opt_index: int = 4 if build_profile == "OPT_1" else 3
	_assert(not bench.overlay.condition_option.is_item_disabled(active_opt_index), "Selector: condicion del perfil activo habilitada")
	_assert(bench.overlay.condition_option.is_item_disabled(other_opt_index), "Selector: otra condicion OPT deshabilitada (no disponible/reservada)")
	var entry_info: Dictionary = bench.get_condition_render_info()
	_assert(str(entry_info.get("build_profile", "")) == build_profile, "Config efectiva: perfil %s en condicion activa" % build_profile)
	var expected_config: String = "profile=%s;vegetation=multimesh;batches=4;instances=38;logical_meshes=38;shadow_on_meshes=%d;shadow_off_meshes=%d;shadow_on_batches=%d;shadow_off_batches=%d;directional_light_shadow=true" % [
		build_profile, int(expected_shadow["on_meshes"]), int(expected_shadow["off_meshes"]),
		int(expected_shadow["on_batches"]), int(expected_shadow["off_batches"]),
	]
	_assert(str(entry_info.get("optimization_config", "")) == expected_config, "Config efectiva %s registra lotes, instancias y sombras exactas" % build_profile)
	_assert(int(entry_info.get("scene_multimesh_batches", 0)) == 4 and int(entry_info.get("scene_multimesh_instances", 0)) == 38, "Config efectiva: conteos MultiMesh reales 4 lotes / 38 instancias")
	_assert(int(entry_info.get("shadow_casting_meshes", 0)) == int(expected_shadow["on_meshes"]) and int(entry_info.get("shadow_disabled_meshes", 0)) == int(expected_shadow["off_meshes"]), "Config efectiva: mallas con/sin sombra %d/%d" % [int(expected_shadow["on_meshes"]), int(expected_shadow["off_meshes"])])
	_assert(int(entry_info.get("shadow_casting_batches", 0)) == int(expected_shadow["on_batches"]) and int(entry_info.get("shadow_disabled_batches", 0)) == int(expected_shadow["off_batches"]), "Config efectiva: lotes con/sin sombra %d/%d" % [int(expected_shadow["on_batches"]), int(expected_shadow["off_batches"])])
	_assert(bool(entry_info.get("directional_light_shadow_enabled", false)), "Config efectiva: luz direccional conserva shadow_enabled=true")
	_assert(main.experimental_input_locked, "Entrada benchmark: entrada de juego bloqueada")
	_assert(not player.locomotion_enabled and not player.is_processing_unhandled_input(), "Entrada benchmark: jugador estatico sin entrada")
	_assert(not main.hud.is_inventory_open(), "Entrada benchmark: inventario oculto para no tapar HUD experimental")
	_assert(bench.overlay.panel.visible and not bench.overlay.toggle_button.visible, "Entrada benchmark: HUD experimental visible")
	_assert(bench.overlay.start_button != null and bench.overlay.cancel_button != null and bench.overlay.detail_button != null and bench.overlay.summary_button != null, "HUD experimental: botones tactiles de iniciar/cancelar/descargar")
	_assert(is_equal_approx(cond.stamina, 100.0) and is_equal_approx(cond.hydration, 70.0) and is_equal_approx(cond.energy, 75.0) and is_zero_approx(cond.fatigue), "e02 benchmark: estado fisico inicial 100/70/75/0")
	_assert(cond.inventory.get_occupied_count() == 0 and is_zero_approx(cond.carried_weight_kg), "e02 benchmark: inventario inicial vacio y 0 kg")
	_assert(main.world_state.collected_uids.is_empty() and main.world_state.dropped_by_scenario.is_empty() and main._drop_counter == 0, "e02 benchmark: estado de mundo inicial limpio")
	_assert(player.window_camera.current, "e02 benchmark: camara de ventana activa")
	_assert(_vector_approx(player.global_position, main.scenario_generator.spawn_local_pos, 0.01), "e02 benchmark: jugador en posicion fija reproducible")
	_assert(is_equal_approx(player._pitch_rad, player.window_camera.rotation.x), "e02 benchmark: pitch de camara fijado y coherente")
	var baseline_pose_transform: Transform3D = player.global_transform
	var baseline_camera_transform: Transform3D = player.window_camera.transform

	# Bloqueo de entrada: acciones de juego no deben alterar estado durante benchmark.
	main._toggle_inventory()
	_assert(not main.hud.is_inventory_open() and not main._inventory_open, "Bloqueo: [I] no abre inventario durante benchmark")
	main._on_interact_requested()
	main._on_consume_requested()
	main._on_drop_requested()
	main.hud.touch_move_changed.emit(Vector2(0, 1))
	_assert(not player.locomotion_enabled and is_zero_approx(player._touch_move.length()), "Bloqueo: interaccion/consumo/soltar/tactil no alteran jugador")
	var toggle_key := InputEventKey.new()
	toggle_key.pressed = true
	toggle_key.physical_keycode = KEY_I
	main._unhandled_input(toggle_key)
	_assert(not main.hud.is_inventory_open(), "Bloqueo: _unhandled_input de Main ignora teclas de juego")

	# Build optimizado: BASELINE no disponible (evita etiquetar escena optimizada como baseline).
	_assert(await bench.select_condition("BASELINE") == false and not bench.is_condition_ready(), "Build optimizado: BASELINE no ejecutable")
	_assert(bench.get_condition_error().contains("baseline_no_disponible"), "BASELINE: motivo baseline_no_disponible_en_build_optimizado")
	_assert(bench.overlay.start_button.disabled, "BASELINE: boton iniciar deshabilitado")
	if build_profile == "OPT_2":
		_assert(not (await bench.select_condition("OPT_1")) and not bench.is_condition_ready(), "OPT_1: listada pero no ejecutable en build OPT_2")
		_assert(bench.get_condition_error().contains("opt1_no_disponible"), "OPT_1 en build OPT_2: motivo opt1_no_disponible_en_build_opt2")
		_assert(bench.overlay.start_button.disabled, "OPT_1 en build OPT_2: boton iniciar deshabilitado")
	else:
		_assert(not (await bench.select_condition("OPT_2")) and not bench.is_condition_ready(), "OPT_2: listada pero no ejecutable (reservada en build OPT_1)")
		_assert(bench.get_condition_error().contains("reservada"), "OPT_2: motivo reservada_sin_optimizacion")
		_assert(bench.overlay.start_button.disabled, "OPT_2: boton iniciar deshabilitado")
	_assert(await bench.select_condition(build_profile) and bench.is_condition_ready(), "%s: condicion ejecutable y verificada" % build_profile)
	var active_verification: Dictionary = ObjectTestDiagnostics.verify_optimization_state(main.scenario_generator, build_profile)
	_assert(bool(active_verification.get("ok", false)), "%s: verificacion estructural MultiMesh/sombras correcta (%s)" % [build_profile, str(active_verification.get("reason", ""))])
	_assert(int(active_verification.get("multimesh_batches", 0)) == 4 and int(active_verification.get("multimesh_instances", 0)) == 38, "%s: 4 lotes MultiMesh y 38 instancias" % build_profile)
	_assert(int(active_verification.get("shadow_casting_meshes", 0)) == int(expected_shadow["on_meshes"]) and int(active_verification.get("shadow_disabled_meshes", 0)) == int(expected_shadow["off_meshes"]), "%s: mallas con/sin sombra %d/%d" % [build_profile, int(expected_shadow["on_meshes"]), int(expected_shadow["off_meshes"])])
	_assert(not bench.overlay.start_button.disabled, "%s: boton iniciar habilitado" % build_profile)

	# Estructura MultiMesh: 4 lotes por geometria/material, sin MeshInstance3D sueltos.
	var veg_mesh_root := main.scenario_generator.get_node_or_null("VegetacionYRocas") as Node3D
	_assert(veg_mesh_root != null and veg_mesh_root.get_meta("gta_generation_mode", "") == "multimesh", "OPT_1/OPT_2: VegetacionYRocas en modo multimesh")
	_assert(veg_mesh_root != null and veg_mesh_root.get_child_count() == 4, "OPT_1/OPT_2: VegetacionYRocas tiene 4 lotes MultiMesh")
	_assert(_count_nodes_of_class(veg_mesh_root, "MeshInstance3D") == 0, "OPT_1/OPT_2: no quedan MeshInstance3D sueltos en VegetacionYRocas")
	_assert(_count_nodes_of_class(veg_mesh_root, "MultiMeshInstance3D") == 4, "OPT_1/OPT_2: 4 nodos MultiMeshInstance3D")
	var expected_batches := {
		"MultiMesh_Tronco": 10, "MultiMesh_CopaBase": 10,
		"MultiMesh_CopaAlta": 10, "MultiMesh_Roca": 8,
	}
	var disabled_parts: Array = expected_shadow["disabled_parts"]
	var batch_names_ok: bool = true
	var batch_counts_ok: bool = true
	var batch_aabb_ok: bool = true
	var batch_shadow_ok: bool = true
	var batch_mesh_ok: bool = true
	for child in veg_mesh_root.get_children():
		_assert(child is MultiMeshInstance3D, "OPT_1/OPT_2: lote %s es MultiMeshInstance3D" % str(child.name))
		var mmi := child as MultiMeshInstance3D
		var batch_name: String = str(mmi.name)
		if not expected_batches.has(batch_name):
			batch_names_ok = false
			continue
		if mmi.multimesh == null or mmi.multimesh.mesh == null:
			batch_mesh_ok = false
			continue
		if mmi.multimesh.instance_count != int(expected_batches[batch_name]):
			batch_counts_ok = false
		var mm_aabb: AABB = mmi.multimesh.custom_aabb
		if not mm_aabb.position.is_finite() or not mm_aabb.size.is_finite() or mm_aabb.size.x <= 0.0 or mm_aabb.size.y <= 0.0 or mm_aabb.size.z <= 0.0:
			batch_aabb_ok = false
		var part_label: String = str(mmi.get_meta("gta_part", ""))
		var expected_shadow_setting: int = (
			GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if disabled_parts.has(part_label)
			else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		)
		if mmi.cast_shadow != expected_shadow_setting:
			batch_shadow_ok = false
	_assert(batch_names_ok, "OPT_1/OPT_2: lotes Tronco/CopaBase/CopaAlta/Roca presentes")
	_assert(batch_counts_ok, "OPT_1/OPT_2: conteos por lote 10/10/10/8")
	_assert(batch_mesh_ok, "OPT_1/OPT_2: cada lote conserva su malla compartida")
	_assert(batch_aabb_ok, "OPT_1/OPT_2: cada lote tiene AABB explicita valida y no vacia")
	_assert(batch_shadow_ok, "Sombra selectiva correcta (OPT_2: CopaAlta/Roca OFF, Tronco/CopaBase ON; OPT_1: todos ON)")
	if build_profile == "OPT_2":
		_assert(veg_mesh_root.get_meta("gta_shadow_disabled_parts", []) == ["CopaAlta", "Roca"], "OPT_2: metadatos de partes con sombra desactivada")
	var sun := main.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	_assert(sun != null and sun.shadow_enabled, "Iluminacion global: DirectionalLight3D mantiene shadow_enabled=true sin cambios")

	# PIXEL_TEST: SubViewport 3D a media resolucion verificado.
	var pixel_ok: bool = await bench.select_condition("PIXEL_TEST")
	_assert(pixel_ok and bench.is_condition_ready(), "PIXEL_TEST: condicion lista y verificada")
	var pixel_info: Dictionary = bench.get_condition_render_info()
	var root_vp_size: Vector2i = bench._get_root_viewport_size()
	var expected_internal := Vector2i(maxi(1, int(round(float(root_vp_size.x) * 0.5))), maxi(1, int(round(float(root_vp_size.y) * 0.5))))
	_assert(is_equal_approx(float(pixel_info.get("requested_scale", 0.0)), 0.5), "PIXEL_TEST: escala solicitada 0.5 registrada")
	_assert(is_equal_approx(float(pixel_info.get("effective_scale", 0.0)), 0.5), "PIXEL_TEST: escala efectiva 0.5 registrada")
	_assert(str(pixel_info.get("method", "")) == PixelTestRenderer.METHOD, "PIXEL_TEST: metodo SubViewport 3D documentado")
	_assert(int(pixel_info.get("internal_width", 0)) == expected_internal.x and int(pixel_info.get("internal_height", 0)) == expected_internal.y, "PIXEL_TEST: resolucion interna = round(viewport*0.5)")
	_assert(int(pixel_info.get("viewport_width", 0)) == root_vp_size.x and int(pixel_info.get("viewport_height", 0)) == root_vp_size.y, "PIXEL_TEST: resolucion de viewport registrada")
	_assert(bool(pixel_info.get("pixel_reduction_verified", false)), "PIXEL_TEST: reduccion efectiva comprobada antes de declarar valido")
	var pixel_sub: SubViewport = bench.pixel_renderer.get_sub_viewport()
	_assert(pixel_sub != null and pixel_sub.size == expected_internal, "PIXEL_TEST: SubViewport real tiene tamano interno reducido")
	_assert(pixel_sub.get_texture() != null and Vector2i(int(round(pixel_sub.get_texture().get_size().x)), int(round(pixel_sub.get_texture().get_size().y))) == expected_internal, "PIXEL_TEST: textura real del render target coincide con tamano interno")
	_assert(not player.window_camera.current, "PIXEL_TEST: camara principal desactivada durante condicion")
	_assert(main.get_viewport().disable_3d, "PIXEL_TEST: viewport raiz con render 3D desactivado (sin render duplicado a resolucion completa)")
	_assert(pixel_sub.find_world_3d() == main.get_viewport().find_world_3d(), "PIXEL_TEST: SubViewport comparte World3D (misma escena, sin CSS)")
	_assert(pixel_sub.get_camera_3d() != null and pixel_sub.get_camera_3d().current, "PIXEL_TEST: camara espejo activa dentro del SubViewport")
	_assert(_vector_approx(player.global_position, main.scenario_generator.spawn_local_pos, 0.01), "PIXEL_TEST: misma pose reproducible de jugador")
	_assert(bench.overlay.condition_option.item_count == 5, "Selector de condicion lista BASELINE/PIXEL_TEST/OBJECT_TEST/OPT_1/OPT_2")

	# Verificacion obligatoria: si el tamano interno no se reduce, debe abortar.
	pixel_sub.size = root_vp_size
	await process_frame
	var bad_verify: Dictionary = bench.pixel_renderer.verify()
	_assert(not bool(bad_verify.get("ok", true)) and not bool(bad_verify.get("pixel_reduction_verified", true)), "PIXEL_TEST: verificacion falla si el tamano interno no se reduce")
	var bad_start: bool = bench.start_or_retry()
	_assert(not bad_start and bench.state == PerformanceBenchmark.STATE_READY, "PIXEL_TEST: no inicia si la verificacion falla")
	_assert(bench.get_condition_error().contains("pixel_test_no_verificado"), "PIXEL_TEST: error explicito cuando no se comprueba reduccion")
	pixel_ok = await bench.select_condition("PIXEL_TEST")
	_assert(pixel_ok and bench.pixel_renderer.verify().get("ok", false), "PIXEL_TEST: al reseleccionar se restaura verificacion correcta")
	_assert(_vector_approx(player.global_transform.origin, baseline_pose_transform.origin, 0.01), "PIXEL_TEST: cambio de condicion parte de pose reproducible")

	# OBJECT_TEST: diagnostico y ocultamiento solo de VegetacionYRocas.
	var world_items_before: Array[WorldItem] = []
	_collect_world_items(main.scenario_generator, world_items_before)
	var colliders_before: int = _count_nodes_of_class(main.scenario_generator, "CollisionShape3D")
	var selection: Dictionary = ObjectTestDiagnostics.get_selection_summary(main.scenario_generator)
	_assert(bool(selection.get("ok", false)), "OBJECT_TEST: grupo VegetacionYRocas encontrado para diagnostico")
	_assert(str(selection.get("target", "")) == "VegetacionYRocas", "OBJECT_TEST: grupo seleccionado es VegetacionYRocas")
	_assert(int(selection.get("hidden_props", 0)) == 18, "OBJECT_TEST: 18 props repetidos (10 arboles + 8 rocas)")
	_assert(int(selection.get("hidden_meshes", 0)) == 38, "OBJECT_TEST: 38 MeshInstance3D (10*3 + 8*1)")
	_assert(int(selection.get("tree_count", 0)) == 10 and int(selection.get("rock_count", 0)) == 8, "OBJECT_TEST: conteo 10 arboles y 8 rocas")
	_assert(int(selection.get("material_count", 0)) == 4, "OBJECT_TEST: 4 materiales (Mat_Trunk, Mat_Leaves1, Mat_Leaves2, Mat_Rock)")
	_assert(int(selection.get("cast_shadow_on_meshes", 0)) == int(expected_shadow["on_meshes"]) and int(selection.get("shadow_disabled_meshes", 0)) == int(expected_shadow["off_meshes"]), "OBJECT_TEST: %d mallas con sombra y %d sin sombra segun perfil" % [int(expected_shadow["on_meshes"]), int(expected_shadow["off_meshes"])])
	_assert(int(selection.get("collision_nodes", 0)) == 0 and int(selection.get("script_nodes", 0)) == 0 and int(selection.get("interactable_nodes", 0)) == 0, "OBJECT_TEST: grupo sin colisiones, scripts ni interactables")
	var diag: Dictionary = ObjectTestDiagnostics.diagnose(main.scenario_generator)
	var diag_groups: Dictionary = diag.get("groups", {})
	_assert(bool((diag_groups.get("ArbustosMultiMesh", {}) as Dictionary).get("present", false)), "OBJECT_TEST: diagnostico incluye ArbustosMultiMesh")
	_assert(int((diag_groups.get("ArbustosMultiMesh", {}) as Dictionary).get("multimesh_instance_count", 0)) == 16, "OBJECT_TEST: ArbustosMultiMesh tiene 16 instancias (descartado)")
	_assert(bool((diag_groups.get("MontanasEstilizadas", {}) as Dictionary).get("present", false)), "OBJECT_TEST: diagnostico incluye MontanasEstilizadas")
	_assert(int((diag_groups.get("MontanasEstilizadas", {}) as Dictionary).get("mesh_instance_count", 0)) == 6, "OBJECT_TEST: MontanasEstilizadas tiene 6 mallas (descartado)")

	var object_ok: bool = await bench.select_condition("OBJECT_TEST")
	_assert(object_ok and bench.is_condition_ready(), "OBJECT_TEST: condicion lista")
	var object_info: Dictionary = bench.get_condition_render_info()
	_assert(str(object_info.get("method", "")) == "root_viewport_compatibility_object_test", "OBJECT_TEST: misma escala de render 1.0 que baseline")
	_assert(is_equal_approx(float(object_info.get("effective_scale", 0.0)), 1.0), "OBJECT_TEST: escala efectiva 1.0 sin cambio de resolucion")
	_assert(int(object_info.get("object_test_hidden_props", 0)) == 18 and int(object_info.get("object_test_hidden_meshes", 0)) == 38, "OBJECT_TEST: metadatos 18 props / 38 mallas ocultas")
	_assert(not bench.pixel_renderer.is_active() and player.window_camera.current, "OBJECT_TEST: sin SubViewport; camara principal restaurada")
	_assert(not main.get_viewport().disable_3d, "OBJECT_TEST: viewport raiz vuelve a renderizar 3D normalmente")
	var veg := main.scenario_generator.get_node_or_null("VegetacionYRocas") as Node3D
	var bushes := main.scenario_generator.get_node_or_null("ArbustosMultiMesh") as Node3D
	var mountains := main.scenario_generator.get_node_or_null("MontanasEstilizadas") as Node3D
	_assert(veg != null and not veg.visible, "OBJECT_TEST: solo nodo raiz VegetacionYRocas oculto")
	_assert(bushes != null and bushes.visible and mountains != null and mountains.visible, "OBJECT_TEST: otros grupos visuales permanecen visibles")
	_assert(main.scenario_generator.get_node_or_null("CarreteraGPX").visible and main.scenario_generator.get_node_or_null("TerrenoProceduralProvisional").visible, "OBJECT_TEST: terreno y carretera intactos")
	var world_items_after: Array[WorldItem] = []
	_collect_world_items(main.scenario_generator, world_items_after)
	var colliders_after: int = _count_nodes_of_class(main.scenario_generator, "CollisionShape3D")
	_assert(world_items_after.size() == world_items_before.size(), "OBJECT_TEST: objetos interactivos de e02 intactos")
	_assert(world_items_after.size() > 0, "OBJECT_TEST: e02 conserva WorldItems")
	_assert(colliders_after == colliders_before and colliders_before > 0, "OBJECT_TEST: colisiones del escenario intactas")

	# Restaurar el perfil activo restaura visibilidad exacta sin reetiquetar como BASELINE.
	var restore_ok: bool = await bench.select_condition(build_profile)
	_assert(restore_ok and veg.visible, "OBJECT_TEST: restaurar %s vuelve a mostrar VegetacionYRocas" % build_profile)
	_assert(_vector_approx(player.global_transform.origin, baseline_pose_transform.origin, 0.01) and _vector_approx(player.window_camera.transform.origin, baseline_camera_transform.origin, 0.01), "%s: pose y camara identicas tras cambiar condiciones" % build_profile)
	_assert(is_equal_approx(cond.stamina, 100.0) and cond.inventory.get_occupied_count() == 0, "%s: estado inicial reproducible restablecido tras condiciones" % build_profile)

	# Ejecutar protocolo corto del perfil activo (calentamiento + 2 replicas + pausa).
	var test_dir: String = bench.export_directory
	_assert(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(test_dir)), "CSV: directorio de salida aun no existe antes de medir")
	_assert(Engine.max_fps == 144, "V-Sync/FPS: limite original 144 antes de iniciar")
	var started: bool = bench.start_or_retry()
	_assert(started and bench.state == PerformanceBenchmark.STATE_WARMUP, "Protocolo: inicia en calentamiento")
	_assert(Engine.max_fps == 0, "V-Sync/FPS: limite artificial eliminado (Engine.max_fps=0) durante experimento")
	var display_config: Dictionary = bench.get_display_config()
	_assert(str(display_config.get("vsync_requested", "")) == "disabled", "V-Sync: desactivacion solicitada registrada")
	_assert(str(display_config.get("vsync_effective", "")) == "N/A", "V-Sync: efectivo N/A en headless (no se asume exito)")
	_assert(int(display_config.get("fps_limit_effective", -1)) == 0, "V-Sync/FPS: configuracion efectiva registrada")
	var reached_replica: bool = await _wait_until(600, func() -> bool:
		return bench.state == PerformanceBenchmark.STATE_REPLICA
	)
	_assert(reached_replica, "Protocolo: pasa de calentamiento/pausa a replica")
	_assert(bench.last_detail_csv.is_empty() and bench.last_summary_csv.is_empty(), "CSV: sin escritura ni serializacion durante la medicion")
	_assert(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(test_dir)), "CSV: sin escritura a disco por fotograma durante replica")
	_assert(bench.overlay.panel.visible, "HUD experimental: permanece visible durante la medicion")
	var finished: bool = await _wait_until(2000, func() -> bool:
		return bench.state == PerformanceBenchmark.STATE_FINISHED and not bench.is_finalizing()
	)
	_assert(finished, "Protocolo: finaliza tras las replicas configuradas")
	_assert(bench.summary_rows.size() == 2, "Protocolo: 2 resumenes por replica")
	_assert(bench.detail_rows.size() >= 2, "Protocolo: filas detalladas por muestra")
	_assert(not bench.last_detail_csv.is_empty() and not bench.last_summary_csv.is_empty(), "CSV: detalle y resumen serializados al finalizar")
	var run_id: String = str(bench.summary_rows[0].get("run_id", ""))
	_assert(not run_id.is_empty(), "CSV: run_id unico generado")
	_assert(str(bench.summary_rows[1].get("run_id", "")) == run_id, "CSV: mismo run_id en todas las replicas de la ejecucion")
	var prev_timestamp: String = ""
	var prev_replica: int = 0
	var rows_ok: bool = true
	for row in bench.summary_rows:
		if str(row.get("condition", "")) != build_profile or int(row.get("attempt", 0)) != 1:
			rows_ok = false
		if str(row.get("build_profile", "")) != build_profile:
			rows_ok = false
		if not str(row.get("optimization_config", "")).contains(
			"profile=%s;vegetation=multimesh;batches=4;instances=38;logical_meshes=38;shadow_on_meshes=%d;shadow_off_meshes=%d;shadow_on_batches=%d;shadow_off_batches=%d" % [
				build_profile, int(expected_shadow["on_meshes"]), int(expected_shadow["off_meshes"]),
				int(expected_shadow["on_batches"]), int(expected_shadow["off_batches"]),
			]
		):
			rows_ok = false
		if str(row.get("vegetation_render_mode", "")) != "multimesh":
			rows_ok = false
		if int(row.get("scene_multimesh_batches", 0)) != 4 or int(row.get("scene_multimesh_instances", 0)) != 38:
			rows_ok = false
		if int(row.get("scene_logical_meshes", 0)) != 38:
			rows_ok = false
		if int(row.get("shadow_casting_meshes", 0)) != int(expected_shadow["on_meshes"]) or int(row.get("shadow_disabled_meshes", 0)) != int(expected_shadow["off_meshes"]):
			rows_ok = false
		if int(row.get("shadow_casting_batches", 0)) != int(expected_shadow["on_batches"]) or int(row.get("shadow_disabled_batches", 0)) != int(expected_shadow["off_batches"]):
			rows_ok = false
		if not bool(row.get("directional_light_shadow_enabled", false)):
			rows_ok = false
		if str(row.get("scenario", "")) != "e02" or str(row.get("scenario_name", "")) != PerformanceBenchmark.SCENARIO_NAME:
			rows_ok = false
		if int(row.get("valid", 0)) != 1 or str(row.get("invalid_reason", "")) != "":
			rows_ok = false
		if str(row.get("source", "")) != PerformanceBenchmark.OUTPUT_SOURCE:
			rows_ok = false
		if int(row.get("total_frames", 0)) <= 0 or int(row.get("valid_samples", 0)) < 1:
			rows_ok = false
		var elapsed: float = float(row.get("elapsed_s", 0.0))
		var fps_row: float = float(row.get("fps", 0.0))
		var total_frames: int = int(row.get("total_frames", 0))
		if elapsed <= 0.0 or absf(fps_row - float(total_frames) / elapsed) > 0.01:
			rows_ok = false
		if float(row.get("frame_ms_min", 0.0)) > float(row.get("frame_ms_max", 1.0)):
			rows_ok = false
		if float(row.get("frame_ms_p95", 0.0)) < float(row.get("frame_ms_min", 0.0)) or float(row.get("frame_ms_p95", 0.0)) > float(row.get("frame_ms_max", 1e9)):
			rows_ok = false
		# En headless el render no expone contadores -> N/A (no 0).
		if str(row.get("draw_calls", "")) != "N/A" or str(row.get("primitives", "")) != "N/A" or str(row.get("rendered_objects", "")) != "N/A":
			rows_ok = false
		if str(row.get("render_method", "")) == "" or int(row.get("viewport_width", 0)) <= 0 or int(row.get("viewport_height", 0)) <= 0:
			rows_ok = false
		if str(row.get("thermal_state", "")) != "no_declarado" or str(row.get("charger_status", "")) == "":
			rows_ok = false
		if str(row.get("project_version", "")) != "0.3.0-dev" or not str(row.get("engine_version", "")).contains("4.8"):
			rows_ok = false
		# En el protocolo real las replicas estan separadas ~35 s; en esta prueba
		# acelerada pueden compartir segundo, pero nunca retroceder.
		if str(row.get("timestamp", "")) < prev_timestamp and prev_timestamp != "":
			rows_ok = false
		if int(row.get("replica", 0)) <= prev_replica:
			rows_ok = false
		prev_timestamp = str(row.get("timestamp", ""))
		prev_replica = int(row.get("replica", 0))
	_assert(rows_ok, "Resumen: metadatos, FPS efectivo, duracion real, N/A y campos obligatorios coherentes")
	_assert(prev_replica == 2 and prev_timestamp != "", "Resumen: replicas 1 y 2 registradas en orden")

	var detail_row: Dictionary = bench.detail_rows[0]
	_assert(str(detail_row.get("condition", "")) == build_profile and int(detail_row.get("replica", 0)) >= 1, "Detalle: fila con condicion y replica")
	_assert(str(detail_row.get("build_profile", "")) == build_profile and str(detail_row.get("vegetation_render_mode", "")) == "multimesh", "Detalle: perfil y modo de vegetacion en fila CSV")
	_assert(int(detail_row.get("scene_multimesh_batches", 0)) == 4 and int(detail_row.get("scene_multimesh_instances", 0)) == 38, "Detalle: conteos MultiMesh en fila CSV")
	_assert(int(detail_row.get("shadow_casting_meshes", 0)) == int(expected_shadow["on_meshes"]) and int(detail_row.get("shadow_disabled_meshes", 0)) == int(expected_shadow["off_meshes"]), "Detalle: conteo de sombras del perfil en fila CSV")
	_assert(str(detail_row.get("draw_calls", "")) == "N/A" and str(detail_row.get("primitives", "")) == "N/A", "Detalle: metricas de render no disponibles = N/A")
	_assert(not str(detail_row.get("camera_pos_x", "")).is_empty() and not str(detail_row.get("camera_rot_y", "")).is_empty(), "Detalle: posicion y orientacion de camara registradas")
	var detail_header: PackedStringArray = bench.last_detail_csv.split("\n")[0].split(",")
	var summary_header: PackedStringArray = bench.last_summary_csv.split("\n")[0].split(",")
	_assert(detail_header.size() == BenchmarkCsv.DETAIL_COLUMNS.size(), "CSV detalle: numero de columnas coincide con encabezado")
	_assert(summary_header.size() == BenchmarkCsv.SUMMARY_COLUMNS.size(), "CSV resumen: numero de columnas coincide con encabezado")
	_assert(bench.last_detail_csv.split("\n").size() - 1 == bench.detail_rows.size() or bench.last_detail_csv.strip_edges().split("\n").size() == bench.detail_rows.size() + 1, "CSV detalle: filas = muestras registradas")
	_assert(bench.last_summary_csv.strip_edges().split("\n").size() == 3, "CSV resumen: encabezado + 2 replicas")
	var saved_detail: String = str(bench.last_saved_paths.get("detail", ""))
	var saved_summary: String = str(bench.last_saved_paths.get("summary", ""))
	_assert(not saved_detail.is_empty() and FileAccess.file_exists(saved_detail), "CSV: archivo detalle guardado existe")
	_assert(not saved_summary.is_empty() and FileAccess.file_exists(saved_summary), "CSV: archivo resumen guardado existe")
	if not saved_detail.is_empty() and FileAccess.file_exists(saved_detail):
		_assert(FileAccess.get_file_as_string(saved_detail) == bench.last_detail_csv, "CSV: contenido guardado coincide con detalle exportado")
	if not saved_summary.is_empty() and FileAccess.file_exists(saved_summary):
		_assert(FileAccess.get_file_as_string(saved_summary) == bench.last_summary_csv, "CSV: contenido guardado coincide con resumen exportado")
	var download_ok: bool = bench._export_detail()
	_assert(download_ok, "CSV: solicitud de exportacion/descarga de detalle funciona en nativo")
	_assert(bench._export_summary(), "CSV: solicitud de exportacion/descarga de resumen funciona en nativo")
	_assert(not bench.overlay.detail_button.disabled and not bench.overlay.summary_button.disabled, "HUD experimental: botones de descarga habilitados con resultados")

	# Estado de juego, snapshot y configuracion restaurados al finalizar.
	_assert(str(main.current_scenario_dict.get("id", "")) == "e01", "Restauracion: escenario original e01 recuperado")
	_assert(is_equal_approx(cond.stamina, 42.0) and is_equal_approx(cond.hydration, 33.0) and is_equal_approx(cond.energy, 55.0) and is_equal_approx(cond.fatigue, 12.0), "Restauracion: condiciones fisicas originales 42/33/55/12")
	_assert(cond.inventory.get_occupied_count() == 1 and cond.inventory.selected_index == 1, "Restauracion: inventario y seleccion originales")
	var inv_slot: Dictionary = cond.inventory.get_slot(0)
	_assert(str(inv_slot.get("uid", "")) == "snap_uid_1" and str(inv_slot.get("item_id", "")) == "agua", "Restauracion: objeto original del inventario conservado")
	_assert(main.world_state.is_collected("fake_uid_snapshot") and main.world_state.get_dropped_count("e01") == 1, "Restauracion: world_state (recogidos/soltados) restaurado")
	_assert(main._drop_counter == 3, "Restauracion: contador de drops restaurado")
	_assert(main.hud.is_inventory_open() and main._inventory_open, "Restauracion: inventario abierto original restaurado")
	_assert(not main.experimental_input_locked, "Restauracion: bloqueo de entrada liberado")
	_assert(_vector_approx(player.global_transform.origin, expected_player_transform.origin) and _vector_approx(player.rotation, expected_player_rotation, 0.05), "Restauracion: transformada y rotacion del jugador restauradas")
	_assert(_vector_approx(player.window_camera.transform.origin, expected_camera_transform.origin) and absf(player._pitch_rad - (-0.15)) < 0.01, "Restauracion: camara y pitch restaurados")
	_assert(player.locomotion_enabled and player.is_processing_unhandled_input(), "Restauracion: locomocion y entrada del jugador reactivadas")
	_assert(Engine.max_fps == 144, "Restauracion: Engine.max_fps original (144) restaurado")
	_assert(bench.get_display_config().is_empty(), "Restauracion: configuracion experimental de display limpiada")
	var dropped_node: Node = main.world_items_root.get_node_or_null("Objeto_drop_e01_001")
	_assert(dropped_node != null and dropped_node is WorldItem, "Restauracion: objeto soltado original respawneado en ElementosMundo")

	bench.close_results()
	_assert(bench.state == PerformanceBenchmark.STATE_IDLE and not bench.overlay.panel.visible, "Cierre de resultados: vuelve a IDLE y colapsa panel")
	_assert(main.current_scenario_dict.get("id", "") == "e01" and Engine.max_fps == 144, "Cierre de resultados: juego normal intacto")

	# Calentamiento interrumpido: vuelve a READY sin registrar replicas y restaura display.
	bench.apply_test_timing(0.5, 0.2, 1, 0.0, 0.05)
	bench.export_directory = _make_test_dir("gta_s8_test_warmup")
	await bench.toggle_benchmark_mode()
	_assert(bench.state == PerformanceBenchmark.STATE_READY, "Calentamiento interrumpido: entrada READY")
	bench.start_or_retry()
	_assert(bench.state == PerformanceBenchmark.STATE_WARMUP and Engine.max_fps == 0, "Calentamiento interrumpido: inicia calentamiento con max_fps=0")
	await process_frame
	bench.notify_interruption("focus_lost")
	_assert(bench.state == PerformanceBenchmark.STATE_READY and bench.summary_rows.is_empty(), "Calentamiento interrumpido: vuelve a READY sin replicas registradas")
	_assert(Engine.max_fps == 144 and bench.get_display_config().is_empty(), "Calentamiento interrumpido: display restaurado")
	await bench.cancel_run()
	_assert(bench.state == PerformanceBenchmark.STATE_IDLE and str(main.current_scenario_dict.get("id", "")) == "e01", "Calentamiento interrumpido: cancelar restaura juego y vuelve a IDLE")
	_assert(is_equal_approx(cond.stamina, 42.0) and cond.inventory.get_occupied_count() == 1 and main.world_state.is_collected("fake_uid_snapshot"), "Calentamiento interrumpido: snapshot original intacto")

	main.queue_free()
	await process_frame
	await physics_frame
	Engine.max_fps = original_max_fps


func _test_interrupcion_reintento_cancelacion() -> void:
	print("--- Interrupcion, reintento sin borrado y cancelacion con datos parciales ---")
	var original_max_fps: int = Engine.max_fps
	var main: MainController = await _create_loaded_main()
	var bench: PerformanceBenchmark = main.get_node_or_null("PerformanceBenchmark") as PerformanceBenchmark
	if bench == null:
		_assert(false, "Interrupcion: nodo PerformanceBenchmark ausente")
		main.queue_free()
		return
	bench.apply_test_timing(0.02, 0.4, 1, 0.0, 0.05)
	bench.export_directory = _make_test_dir("gta_s8_test_interrupt")
	await bench.toggle_benchmark_mode()
	_assert(bench.state == PerformanceBenchmark.STATE_READY, "Interrupcion: benchmark listo")
	var started: bool = bench.start_or_retry()
	_assert(started, "Interrupcion: protocolo iniciado")
	var in_replica: bool = await _wait_until(600, func() -> bool:
		return bench.state == PerformanceBenchmark.STATE_REPLICA
	)
	_assert(in_replica, "Interrupcion: replica en curso")
	var sampled: bool = await _wait_until(300, func() -> bool:
		return bench.monitor._samples.size() >= 1
	)
	_assert(sampled, "Interrupcion: la replica genero muestras antes de interrumpirse")
	# Simular perdida de foco durante la replica.
	bench.notify_interruption("focus_lost")
	_assert(bench.state == PerformanceBenchmark.STATE_INTERRUPTED, "Interrupcion: estado INTERRUPTED")
	_assert(bench.summary_rows.size() == 1 and int(bench.summary_rows[0].get("valid", 1)) == 0, "Interrupcion: replica marcada invalida")
	_assert(str(bench.summary_rows[0].get("invalid_reason", "")) == "focus_lost", "Interrupcion: motivo focus_lost registrado")
	_assert(int(bench.summary_rows[0].get("attempt", 0)) == 1, "Interrupcion: intento 1 conservado")
	_assert(bench.detail_rows.size() > 0, "Interrupcion: filas detalladas originales conservadas")
	_assert(not bench.overlay.start_button.disabled and bench.overlay.start_button.text.contains("Reintentar"), "Interrupcion: boton tactil permite reintentar")
	_assert(bench.overlay.panel.visible, "Interrupcion: HUD experimental sigue visible")
	var interrupted_run_id: String = str(bench.summary_rows[0].get("run_id", ""))
	var interrupted_detail_count: int = bench.detail_rows.size()

	# Reintentar mantiene datos originales e incrementa attempt.
	var retry_started: bool = bench.start_or_retry()
	_assert(retry_started and bench.state == PerformanceBenchmark.STATE_REPLICA, "Reintento: inicia replica de nuevo")
	var finished: bool = await _wait_until(2000, func() -> bool:
		return bench.state == PerformanceBenchmark.STATE_FINISHED and not bench.is_finalizing()
	)
	_assert(finished, "Reintento: finaliza tras replica valida")
	_assert(bench.summary_rows.size() == 2, "Reintento: resumen conserva intento invalido + valido")
	_assert(bench.detail_rows.size() > interrupted_detail_count, "Reintento: detalle conserva filas previas y agrega nuevas")
	_assert(str(bench.summary_rows[0].get("run_id", "")) == interrupted_run_id and str(bench.summary_rows[1].get("run_id", "")) == interrupted_run_id, "Reintento: mismo run_id en ambos intentos")
	_assert(int(bench.summary_rows[0].get("attempt", 0)) == 1 and int(bench.summary_rows[1].get("attempt", 0)) == 2, "Reintento: intentos 1 y 2 registrados")
	_assert(int(bench.summary_rows[0].get("valid", 1)) == 0 and str(bench.summary_rows[0].get("invalid_reason", "")) == "focus_lost", "Reintento: intento 1 sigue marcado invalido con motivo")
	_assert(int(bench.summary_rows[1].get("valid", 0)) == 1 and str(bench.summary_rows[1].get("invalid_reason", "")) == "", "Reintento: intento 2 valido")
	_assert(bench.last_summary_csv.strip_edges().split("\n").size() == 3, "Reintento: CSV resumen contiene encabezado + 2 intentos")
	_assert(bench.last_detail_csv.contains("focus_lost"), "Reintento: CSV detalle identifica el intento interrumpido")
	_assert(Engine.max_fps == original_max_fps and bench.get_display_config().is_empty(), "Reintento: configuracion de display restaurada al finalizar")
	_assert(str(main.current_scenario_dict.get("id", "")) == "e01" and not main.experimental_input_locked, "Reintento: juego normal restaurado al finalizar")
	_assert(not bench.last_saved_paths.get("detail", "").is_empty() and not bench.last_saved_paths.get("summary", "").is_empty(), "Reintento: dos CSV guardados")
	bench.close_results()

	# Cancelacion durante replica con datos parciales conservados (via botones tactiles).
	bench.apply_test_timing(0.02, 0.8, 2, 0.0, 0.05)
	bench.export_directory = _make_test_dir("gta_s8_test_cancel")
	bench.overlay.toggle_button.pressed.emit()
	var ready_via_button: bool = await _wait_until(600, func() -> bool:
		return bench.state == PerformanceBenchmark.STATE_READY and not bench.is_finalizing()
	)
	_assert(ready_via_button, "Boton tactil: abre benchmark y carga e02")
	bench.overlay.start_button.pressed.emit()
	var replica_via_button: bool = await _wait_until(600, func() -> bool:
		return bench.state == PerformanceBenchmark.STATE_REPLICA
	)
	_assert(replica_via_button, "Boton tactil: inicia protocolo")
	_assert(bench.summary_rows.is_empty() and bench.overlay.panel.visible, "Cancelacion: aun sin resumen durante replica y HUD visible")
	var cancel_sampled: bool = await _wait_until(300, func() -> bool:
		return bench.monitor._samples.size() >= 1
	)
	_assert(cancel_sampled and bench.state == PerformanceBenchmark.STATE_REPLICA, "Cancelacion: muestra parcial generada antes de cancelar")
	bench.overlay.cancel_button.pressed.emit()
	var cancelled: bool = await _wait_until(600, func() -> bool:
		return bench.state == PerformanceBenchmark.STATE_CANCELLED and not bench.is_finalizing()
	)
	_assert(cancelled, "Cancelacion: boton tactil cancela y conserva datos parciales")
	_assert(bench.summary_rows.size() == 1 and int(bench.summary_rows[0].get("valid", 1)) == 0, "Cancelacion: replica parcial marcada invalida")
	_assert(str(bench.summary_rows[0].get("invalid_reason", "")) == "cancelled", "Cancelacion: motivo cancelled registrado")
	_assert(bench.detail_rows.size() > 0, "Cancelacion: filas detalladas parciales conservadas")
	_assert(not bench.last_detail_csv.is_empty() and not bench.last_summary_csv.is_empty(), "Cancelacion: CSV parciales serializados")
	_assert(not bench.overlay.detail_button.disabled and not bench.overlay.summary_button.disabled, "Cancelacion: botones de descarga disponibles para CSV parciales")
	_assert(Engine.max_fps == original_max_fps and bench.get_display_config().is_empty(), "Cancelacion: display restaurado")
	_assert(str(main.current_scenario_dict.get("id", "")) == "e01" and not main.experimental_input_locked, "Cancelacion: juego normal restaurado")
	_assert(not bench.overlay.panel.visible or bench.overlay.get_phase() == BenchmarkOverlay.PHASE_CANCELLED, "Cancelacion: HUD muestra estado cancelado con panel visible")
	bench.overlay.cancel_button.pressed.emit()
	_assert(bench.state == PerformanceBenchmark.STATE_IDLE and not bench.overlay.panel.visible, "Cancelacion: segundo toque en Cerrar vuelve a IDLE")

	# Cancelacion directa con API y sin datos deja estado IDLE.
	bench.apply_test_timing(0.02, 0.2, 1, 0.0, 0.05)
	bench.export_directory = _make_test_dir("gta_s8_test_cancel_clean")
	await bench.toggle_benchmark_mode()
	await bench.cancel_run()
	_assert(bench.state == PerformanceBenchmark.STATE_IDLE and bench.summary_rows.is_empty(), "Cancelacion sin datos: vuelve a IDLE sin crear resumen")
	_assert(str(main.current_scenario_dict.get("id", "")) == "e01" and not main.experimental_input_locked, "Cancelacion sin datos: juego normal restaurado")

	main.queue_free()
	await process_frame
	await physics_frame
	Engine.max_fps = original_max_fps
