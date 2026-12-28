class_name PerformanceBenchmark
extends Node

## Controlador experimental GTA S8 / Performance Profiling.
## Permanece inactivo durante la jugabilidad normal. Al abrirse carga e02 con
## jugador estatico y camara reproducible, aplica una condicion, ejecuta
## calentamiento + replicas + pausas y exporta CSV en memoria (descarga Web).

const STATE_IDLE := "idle"
const STATE_LOADING := "loading"
const STATE_READY := "ready"
const STATE_WARMUP := "warmup"
const STATE_PAUSE := "pause"
const STATE_REPLICA := "replica"
const STATE_INTERRUPTED := "interrupted"
const STATE_FINISHED := "finished"
const STATE_CANCELLED := "cancelled"

const DEFAULT_WARMUP_S: float = 30.0
const DEFAULT_REPLICA_S: float = 30.0
const DEFAULT_REPLICA_COUNT: int = 5
const DEFAULT_PAUSE_S: float = 5.0
const DEFAULT_SAMPLE_INTERVAL_S: float = 1.0

const CONDITION_NAMES := [
	"BASELINE", "PIXEL_TEST", "OBJECT_TEST", "OPT_1", "OPT_2",
]
## Perfil de optimizacion compilado en este build. Evita etiquetar como
## BASELINE una escena que ya contiene MultiMesh u otras optimizaciones activas.
const ACTIVE_BUILD_PROFILE := "OPT_2"
const RESERVED_CONDITIONS: Dictionary = {}
const UNAVAILABLE_CONDITIONS: Dictionary = {
	"BASELINE": "baseline_no_disponible_en_build_optimizado",
	"OPT_1": "opt1_no_disponible_en_build_opt2",
}
const CONDITION_BASELINE := "BASELINE"
const CONDITION_PIXEL_TEST := "PIXEL_TEST"
const CONDITION_OBJECT_TEST := "OBJECT_TEST"
const CONDITION_OPT_1 := "OPT_1"
const CONDITION_OPT_2 := "OPT_2"

const SCENARIO_ID := "e02"
const SCENARIO_NAME := "Punto 2 - Hidratacion"
const NA := "N/A"
const SAVE_DIRECTORY := "user://gta_s8_runs"
const OUTPUT_SOURCE := "gta_s8_benchmark"
const MODEL_KEYS: Array[String] = ["BASELINE", "PIXEL_TEST", "OBJECT_TEST", "OPT_1", "OPT_2"]

var main: MainController = null
var monitor: PerformanceMonitor = null
var pixel_renderer: PixelTestRenderer = null
var overlay: BenchmarkOverlay = null

var state: String = STATE_IDLE
var selected_condition: String = CONDITION_BASELINE
var current_run_id: String = ""
var detail_rows: Array[Dictionary] = []
var summary_rows: Array[Dictionary] = []
var last_detail_csv: String = ""
var last_summary_csv: String = ""
var last_saved_paths: Dictionary = {}
var export_directory: String = SAVE_DIRECTORY
var auto_save_local: bool = true

# Duraciones del protocolo (modificables solo por pruebas mediante apply_test_timing).
var warmup_s: float = DEFAULT_WARMUP_S
var replica_s: float = DEFAULT_REPLICA_S
var replica_count: int = DEFAULT_REPLICA_COUNT
var pause_s: float = DEFAULT_PAUSE_S
var sample_interval_s: float = DEFAULT_SAMPLE_INTERVAL_S

var _condition_ready: bool = false
var _condition_error: String = ""
var _condition_render_info: Dictionary = {}
var _condition_switching: bool = false
var _object_visibility_snapshot: Dictionary = {}
var _object_selection_summary: Dictionary = {}
var _thermal_state: String = "no_declarado"
var _power_choice: String = "auto"
var _resolved_power_status: String = NA
var _web_power_status: String = ""
var _run_static_meta: Dictionary = {}
var _run_thermal_state: String = "no_declarado"
var _run_power_status: String = NA
var _static_metadata_cache: Dictionary = {}
var _run_sequence: int = 0

var _gameplay_snapshot: Dictionary = {}
var _snapshot_taken: bool = false
var _display_snapshot: Dictionary = {}
var _display_config: Dictionary = {}
var _experiment_config_applied: bool = false
var _display_config_error: String = ""

var _phase_start_usec: int = 0
var _pause_next_replica: int = 1
var _current_replica_index: int = 1
var _current_attempt: int = 0
var _attempt_by_replica: Dictionary = {}
var _current_replica_base: Dictionary = {}
var _phase_blocked: bool = false
var _blocked_phase_elapsed_s: float = 0.0
var _last_monitor_ui_usec: int = 0
var _last_progress_ui_usec: int = 0
var _battery_poll_accum_usec: int = 0
var _finalizing: bool = false
var _cancel_requested_during_load: bool = false
var _run_active: bool = false


func _ready() -> void:
	main = get_parent() as MainController
	monitor = PerformanceMonitor.new()
	monitor.name = "PerformanceMonitor"
	add_child(monitor)
	pixel_renderer = PixelTestRenderer.new()
	pixel_renderer.name = "PixelTestRenderer"
	add_child(pixel_renderer)
	overlay = BenchmarkOverlay.new()
	overlay.name = "BenchmarkOverlay"
	add_child(overlay)
	overlay.toggle_requested.connect(_handle_toggle_requested)
	overlay.start_requested.connect(_handle_start_requested)
	overlay.cancel_requested.connect(_handle_cancel_requested)
	overlay.condition_selected.connect(_handle_condition_selected)
	overlay.thermal_selected.connect(_handle_thermal_selected)
	overlay.power_selected.connect(_handle_power_selected)
	overlay.download_detail_requested.connect(_handle_download_detail)
	overlay.download_summary_requested.connect(_handle_download_summary)
	overlay.set_conditions(
		PackedStringArray(CONDITION_NAMES), RESERVED_CONDITIONS, _default_condition_index(), UNAVAILABLE_CONDITIONS
	)
	overlay.show_collapsed()
	overlay.set_phase(BenchmarkOverlay.PHASE_IDLE)
	set_process(true)


func _default_condition_index() -> int:
	var profile_index: int = CONDITION_NAMES.find(ACTIVE_BUILD_PROFILE)
	return maxi(profile_index, 0)


func is_active_measurement() -> bool:
	return state == STATE_WARMUP or state == STATE_PAUSE or state == STATE_REPLICA


func is_finalizing() -> bool:
	return _finalizing


func is_condition_ready() -> bool:
	return _condition_ready


func get_condition_error() -> String:
	return _condition_error


func get_condition_render_info() -> Dictionary:
	return _condition_render_info.duplicate(true)


func get_display_config() -> Dictionary:
	return _display_config.duplicate(true)


func get_snapshot() -> Dictionary:
	return _gameplay_snapshot.duplicate(true)


func apply_test_timing(
	p_warmup_s: float,
	p_replica_s: float,
	p_replica_count: int,
	p_pause_s: float,
	p_sample_interval_s: float
) -> void:
	warmup_s = maxf(0.01, p_warmup_s)
	replica_s = maxf(0.05, p_replica_s)
	replica_count = maxi(1, p_replica_count)
	pause_s = maxf(0.0, p_pause_s)
	sample_interval_s = maxf(0.01, p_sample_interval_s)
	monitor.sample_interval_s = sample_interval_s


func reset_default_timing() -> void:
	apply_test_timing(
		DEFAULT_WARMUP_S, DEFAULT_REPLICA_S, DEFAULT_REPLICA_COUNT,
		DEFAULT_PAUSE_S, DEFAULT_SAMPLE_INTERVAL_S
	)


# --- Entrada / estados ---------------------------------------------------------

func _handle_toggle_requested() -> void:
	await toggle_benchmark_mode()


func _handle_start_requested() -> void:
	start_or_retry()


func _handle_cancel_requested() -> void:
	if state == STATE_FINISHED or state == STATE_CANCELLED:
		close_results()
		return
	await cancel_run()


func _handle_condition_selected(index: int) -> void:
	if state != STATE_READY or _condition_switching:
		return
	if index < 0 or index >= CONDITION_NAMES.size():
		return
	await select_condition(CONDITION_NAMES[index])


func _handle_thermal_selected(index: int) -> void:
	_thermal_state = overlay.selected_thermal_value()
	overlay.set_state_text(_ready_state_message())


func _handle_power_selected(_index: int) -> void:
	_power_choice = overlay.selected_power_value()
	_refresh_power_status()


func _handle_download_detail() -> void:
	_export_detail()


func _handle_download_summary() -> void:
	_export_summary()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	var handled: bool = false
	if _matches_key_action(key_event, "benchmark_toggle", KEY_F8):
		handled = true
		if state == STATE_IDLE:
			await enter_benchmark_mode()
		elif state == STATE_READY:
			await cancel_run()
		elif state == STATE_FINISHED or state == STATE_CANCELLED:
			close_results()
	elif _matches_key_action(key_event, "benchmark_start", KEY_F9):
		handled = true
		if state == STATE_READY or state == STATE_INTERRUPTED:
			start_or_retry()
	elif _matches_key_action(key_event, "benchmark_cancel", KEY_F10):
		handled = true
		if state == STATE_FINISHED or state == STATE_CANCELLED:
			close_results()
		elif state != STATE_IDLE:
			await cancel_run()
	if handled:
		get_viewport().set_input_as_handled()


func _matches_key_action(event: InputEventKey, action_name: String, fallback_key: int) -> bool:
	if event.keycode == fallback_key or event.physical_keycode == fallback_key:
		return true
	if InputMap.has_action(action_name) and event.is_action_pressed(action_name):
		return true
	return false


func toggle_benchmark_mode() -> void:
	match state:
		STATE_IDLE:
			await enter_benchmark_mode()
		STATE_READY:
			await cancel_run()
		STATE_FINISHED, STATE_CANCELLED:
			close_results()
		_:
			# Durante calentamiento/replica/pausa el HUD debe permanecer visible;
			# F8 no oculta el panel ni cancela la medicion.
			pass


# --- Ciclo de vida del benchmark ----------------------------------------------

func _is_main_loaded() -> bool:
	return main != null and is_instance_valid(main) and main.is_node_ready() and not main.current_scenario_dict.is_empty()


func enter_benchmark_mode() -> bool:
	if state != STATE_IDLE or _finalizing:
		return false
	if not _is_main_loaded():
		return false
	if main.player == null or main.player.xr_active or main._transition_in_progress:
		overlay.show_expanded()
		overlay.set_phase(BenchmarkOverlay.PHASE_READY)
		overlay.set_state_text("Salga de WebXR y espere a que termine cualquier transicion antes de abrir el benchmark experimental.")
		overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_READY, false, false)
		return false

	_cancel_requested_during_load = false
	# Cada sesion de benchmark parte sin resultados en memoria para no
	# arrastrar datos de una ejecucion anterior al cancelar desde READY.
	detail_rows = []
	summary_rows = []
	last_detail_csv = ""
	last_summary_csv = ""
	last_saved_paths = {}
	current_run_id = ""
	_run_active = false
	state = STATE_LOADING
	overlay.show_expanded()
	overlay.set_phase(BenchmarkOverlay.PHASE_LOADING)
	overlay.set_state_text("Cargando escenario fijo e02 (Punto 2 - Hidratacion) y preparando estado reproducible...")
	overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_LOADING, false, false)
	overlay.set_progress("Preparando benchmark", "Escenario fijo: e02", "Espere...", 0.0)

	_capture_gameplay_snapshot()
	_snapshot_taken = true
	main.experimental_input_locked = true
	_block_gameplay_inputs_for_benchmark()

	_reset_benchmark_gameplay_state()
	await main._load_scenario(SCENARIO_ID)
	if _cancel_requested_during_load or state != STATE_LOADING:
		_cancel_requested_during_load = false
		await _abort_enter_benchmark("Carga del benchmark cancelada. Estado de juego restaurado.")
		return false
	if not bool(main.last_spawn_resolution.get("ok", false)):
		await _abort_enter_benchmark("No se pudo cargar e02 con spawn seguro.")
		return false
	_reset_benchmark_gameplay_state()
	_apply_fixed_pose()
	_block_gameplay_inputs_for_benchmark()
	if OS.has_feature("web"):
		BenchmarkMetadata.start_web_battery_probe()
		_poll_web_battery_status(0)

	selected_condition = CONDITION_NAMES[clampi(overlay.condition_option.selected, 0, CONDITION_NAMES.size() - 1)]
	monitor.reset_availability()
	monitor.end_live()
	await _apply_condition(selected_condition)
	state = STATE_READY
	overlay.set_phase(BenchmarkOverlay.PHASE_READY)
	overlay.set_state_text(_ready_state_message())
	overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_READY, _condition_ready, false)
	overlay.set_progress(
		"Listo para iniciar",
		"Replicas: 0/%d | Condicion: %s" % [replica_count, selected_condition],
		"Calentamiento %.0f s | Replicas %.0f s x %d | Pausa %.0f s | Muestreo %.0f s" % [
			warmup_s, replica_s, replica_count, pause_s, sample_interval_s,
		],
		0.0
	)
	overlay.set_monitor_text(_build_waiting_monitor_text())
	_update_overlay_config_text()
	return true


func _abort_enter_benchmark(message: String) -> void:
	_cancel_requested_during_load = false
	_restore_condition_render()
	_restore_experimental_display_config()
	monitor.end_live()
	await _restore_gameplay_snapshot()
	state = STATE_IDLE
	overlay.set_phase(BenchmarkOverlay.PHASE_IDLE)
	overlay.show_collapsed()
	overlay.set_state_text(message)


func _ready_state_message() -> String:
	if _condition_error != "":
		return "Condicion %s no ejecutable: %s" % [selected_condition, _condition_error]
	if UNAVAILABLE_CONDITIONS.has(selected_condition):
		return "Condicion %s no disponible en este build: %s" % [
			selected_condition, str(UNAVAILABLE_CONDITIONS.get(selected_condition, "")),
		]
	if RESERVED_CONDITIONS.has(selected_condition):
		return "Condicion %s reservada: sin optimizacion implementada en este build." % selected_condition
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Listo. Escenario fijo e02, jugador estatico y camara reproducible.")
	lines.append("Perfil de optimizacion compilado: %s. El commit de origen y la configuracion efectiva se registran en cada fila CSV." % ACTIVE_BUILD_PROFILE)
	lines.append("Pulse Iniciar [F9] o el boton tactil. Cada condicion parte del mismo estado y restaura la configuracion al terminar o cancelar.")
	if selected_condition == CONDITION_PIXEL_TEST:
		lines.append("PIXEL_TEST: Viewport.scaling_3d_scale no reduce el buffer en Compatibility; se usa SubViewport 3D a 0.5 con upscale bilineal (HUD a resolucion completa).")
	elif selected_condition == CONDITION_OBJECT_TEST:
		lines.append("OBJECT_TEST: se oculta solo VegetacionYRocas (10 arboles + 8 rocas; 38 mallas logicas visuales sin colision; %s)." % _vegetation_structure_label())
	elif selected_condition == CONDITION_OPT_1:
		lines.append("OPT_1: VegetacionYRocas agrupada en 4 MultiMeshInstance3D (38 instancias logicas, mismas mallas/materiales/transformadas); 38 mallas con sombra, 0 sin sombra.")
	elif selected_condition == CONDITION_OPT_2:
		lines.append("OPT_2: MultiMesh de OPT_1 + sombras selectivas: CopaAlta (10) y Roca (8) sin proyectar sombra; Tronco (10) y CopaBase (10) conservan sombra (20 con sombra, 18 sin sombra).")
	if _condition_error != "":
		lines.append("Detalle: %s" % _condition_error)
	return "\n".join(lines)


func select_condition(condition_name: String) -> bool:
	if state != STATE_READY or _condition_switching:
		return false
	if not (condition_name in CONDITION_NAMES):
		return false
	_condition_switching = true
	selected_condition = condition_name
	for index in range(CONDITION_NAMES.size()):
		if CONDITION_NAMES[index] == condition_name:
			overlay.set_selected_condition(index)
			break
	overlay.set_state_text("Aplicando condicion %s desde estado reproducible..." % condition_name)
	overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_READY, false, false)
	_restore_condition_render()
	_reset_benchmark_gameplay_state()
	_apply_fixed_pose()
	await _apply_condition(condition_name)
	_condition_switching = false
	if state != STATE_READY:
		return false
	overlay.set_state_text(_ready_state_message())
	overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_READY, _condition_ready, false)
	overlay.set_monitor_text(_build_waiting_monitor_text())
	_update_overlay_config_text()
	overlay.set_progress(
		"Listo para iniciar",
		"Replicas: 0/%d | Condicion: %s" % [replica_count, selected_condition],
		"Calentamiento %.0f s | Replicas %.0f s x %d | Pausa %.0f s" % [warmup_s, replica_s, replica_count, pause_s],
		0.0
	)
	return _condition_ready


func start_or_retry() -> bool:
	if state == STATE_READY:
		if not _verify_condition_before_start():
			overlay.set_state_text(_ready_state_message())
			overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_READY, false, false)
			return false
		_begin_new_run()
		_apply_experimental_display_config()
		_begin_warmup()
		return true
	if state == STATE_INTERRUPTED:
		if not _verify_condition_before_start():
			state = STATE_READY
			overlay.set_phase(BenchmarkOverlay.PHASE_READY)
			overlay.set_state_text(_ready_state_message())
			overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_READY, false, false)
			return false
		if not _run_active:
			_begin_new_run()
		if not _experiment_config_applied:
			_apply_experimental_display_config()
		_start_replica(_current_replica_index)
		return true
	return false


func _begin_new_run() -> void:
	_run_sequence += 1
	if _static_metadata_cache.is_empty():
		_static_metadata_cache = BenchmarkMetadata.collect_static_metadata()
	_run_static_meta = _static_metadata_cache.duplicate(true)
	_run_thermal_state = _thermal_state
	_refresh_power_status()
	_run_power_status = _resolved_power_status
	current_run_id = _generate_run_id()
	detail_rows = []
	summary_rows = []
	last_detail_csv = ""
	last_summary_csv = ""
	last_saved_paths = {}
	_attempt_by_replica = {}
	_current_replica_index = 1
	_current_attempt = 0
	_current_replica_base = {}
	_run_active = true
	_cancel_requested_during_load = false


func _generate_run_id() -> String:
	var stamp: String = Time.get_datetime_string_from_system(true, true)
	stamp = stamp.replace(" ", "T").replace(":", "").replace("-", "")
	return "gta_s8_%s_%04d" % [stamp, _run_sequence]


func _utc_timestamp() -> String:
	return Time.get_datetime_string_from_system(true, true).replace(" ", "T") + "Z"


func _begin_warmup() -> void:
	var now: int = Time.get_ticks_usec()
	state = STATE_WARMUP
	_phase_start_usec = now
	_phase_blocked = false
	monitor.sample_interval_s = sample_interval_s
	monitor.begin_live(now)
	monitor.begin_probe()
	overlay.set_phase(BenchmarkOverlay.PHASE_WARMUP)
	overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_WARMUP, false, false)
	overlay.set_state_text("Calentamiento en curso. No se registran replicas aun; el HUD experimental permanece visible.")
	overlay.set_results_text("")
	_last_monitor_ui_usec = 0
	_last_progress_ui_usec = 0
	_update_progress_ui(now, true)


func _start_pause(next_replica: int) -> void:
	var now: int = Time.get_ticks_usec()
	state = STATE_PAUSE
	_pause_next_replica = next_replica
	_phase_start_usec = now
	_phase_blocked = false
	_blocked_phase_elapsed_s = 0.0
	overlay.set_phase(BenchmarkOverlay.PHASE_PAUSE)
	overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_PAUSE, false, false)
	overlay.set_state_text("Pausa de %.0f s antes de la replica %d/%d. El HUD experimental permanece visible." % [pause_s, next_replica, replica_count])
	_update_progress_ui(now, true)


func _start_replica(replica_index: int) -> void:
	var now: int = Time.get_ticks_usec()
	if not _experiment_config_applied:
		_apply_experimental_display_config()
	_current_replica_index = clampi(replica_index, 1, replica_count)
	_current_attempt = int(_attempt_by_replica.get(_current_replica_index, 0)) + 1
	_attempt_by_replica[_current_replica_index] = _current_attempt
	_reset_benchmark_gameplay_state()
	_apply_fixed_pose()
	_current_replica_base = _build_replica_base(_current_replica_index, _current_attempt)
	state = STATE_REPLICA
	_phase_start_usec = now
	_phase_blocked = false
	_blocked_phase_elapsed_s = 0.0
	monitor.sample_interval_s = sample_interval_s
	monitor.begin_live(now)
	monitor.start_replica(now)
	overlay.set_phase(BenchmarkOverlay.PHASE_REPLICA)
	overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_REPLICA, false, false)
	overlay.set_state_text("Midiendo replica %d/%d (intento %d). Condicion: %s." % [_current_replica_index, replica_count, _current_attempt, selected_condition])
	_last_monitor_ui_usec = 0
	_last_progress_ui_usec = 0
	_update_progress_ui(now, true)


func _finish_replica_normally(now: int) -> void:
	var summary: Dictionary = monitor.stop_replica(now)
	if summary.is_empty():
		_enter_interrupted("sin_datos", "La replica no produjo muestras.")
		return
	var invalid_reason: String = ""
	if bool(summary.get("frame_gap_exceeded", false)):
		invalid_reason = "frame_gap_exceeded"
	elif int(summary.get("total_frames", 0)) <= 0:
		invalid_reason = "sin_fotogramas"
	_record_replica_summary(summary, invalid_reason == "", invalid_reason)
	monitor.end_live()
	if invalid_reason != "":
		_enter_interrupted(invalid_reason, "Replica %d marcada como no valida (%s). Datos originales conservados." % [_current_replica_index, invalid_reason])
		return
	_current_replica_index += 1
	if _current_replica_index > replica_count:
		_finish_run(false)
	else:
		_start_pause(_current_replica_index)


func _enter_interrupted(reason: String, message: String) -> void:
	state = STATE_INTERRUPTED
	overlay.set_phase(BenchmarkOverlay.PHASE_INTERRUPTED)
	overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_INTERRUPTED, _condition_ready, not summary_rows.is_empty())
	overlay.set_state_text("%s Pulse Reintentar [F9] para repetir la replica %d (se conservaran los intentos previos) o Cancelar [F10]." % [message, _current_replica_index])
	overlay.set_progress(
		"Replica interrumpida - datos conservados",
		"Replica %d/%d | intento %d invalido | motivo: %s" % [_current_replica_index, replica_count, _current_attempt, reason],
		"Pulse Reintentar [F9] o Cancelar [F10]",
		clampf(_phase_elapsed_fraction(Time.get_ticks_usec(), replica_s), 0.0, 1.0)
	)
	_refresh_results_text("")
	_update_config_text_for_phase()


func notify_interruption(reason: String) -> void:
	if not is_active_measurement():
		return
	if state == STATE_PAUSE:
		if not _phase_blocked:
			_blocked_phase_elapsed_s = _phase_elapsed_s(Time.get_ticks_usec())
			_phase_blocked = true
			overlay.set_state_text("Pausa en espera de foco: el temporizador de pausa se reanudara al recuperar la ventana.")
			_update_progress_ui(Time.get_ticks_usec(), true)
		return
	if state == STATE_WARMUP:
		_abort_warmup_by_interruption(reason)
		return
	if state == STATE_REPLICA:
		var now: int = Time.get_ticks_usec()
		var summary: Dictionary = monitor.stop_replica(now)
		monitor.end_live()
		if not summary.is_empty():
			_record_replica_summary(summary, false, reason)
		_enter_interrupted(reason, "Replica %d (%d/%d) marcada como no valida por %s. Datos originales conservados." % [_current_replica_index, _current_replica_index, replica_count, reason])


func _abort_warmup_by_interruption(reason: String) -> void:
	monitor.end_live()
	monitor.reset_availability()
	_restore_experimental_display_config()
	state = STATE_READY
	_phase_blocked = false
	_reset_benchmark_gameplay_state()
	_apply_fixed_pose()
	overlay.set_phase(BenchmarkOverlay.PHASE_READY)
	overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_READY, _condition_ready, not summary_rows.is_empty())
	overlay.set_state_text("Calentamiento interrumpido (%s). No se registro ninguna replica; pulse Iniciar [F9] para reiniciar el protocolo." % reason)
	overlay.set_progress(
		"Calentamiento interrumpido",
		"Replicas: 0/%d | Condicion: %s" % [replica_count, selected_condition],
		"Pulse Iniciar [F9] para reiniciar",
		0.0
	)
	overlay.set_monitor_text(_build_waiting_monitor_text())
	_update_overlay_config_text()


func _notification(what: int) -> void:
	if DisplayServer.get_name() == "headless":
		# En headless las pruebas simulan interrupciones con notify_interruption().
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		notify_interruption("focus_lost")
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		notify_interruption("application_paused")
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_APPLICATION_RESUMED:
		if state == STATE_PAUSE and _phase_blocked:
			_phase_blocked = false
			_phase_start_usec = Time.get_ticks_usec() - int(_blocked_phase_elapsed_s * 1000000.0)
			overlay.set_state_text("Pausa reanudada tras recuperar el foco de la ventana.")
			_update_progress_ui(Time.get_ticks_usec(), true)


# --- Bucle de medicion ---------------------------------------------------------

func _process(_delta: float) -> void:
	if state == STATE_IDLE or _finalizing or _condition_switching:
		return
	var now: int = Time.get_ticks_usec()
	if state == STATE_WARMUP or state == STATE_REPLICA or state == STATE_PAUSE:
		monitor.tick_live(now)
		if state == STATE_REPLICA:
			monitor.record_frame(now)
		elif state == STATE_WARMUP:
			monitor.capture_probe()
		_update_live_monitor_ui(now)
		_update_progress_ui(now, false)
		_advance_phase(now)
		_poll_web_battery_status(now)
	elif state == STATE_READY or state == STATE_INTERRUPTED:
		_poll_web_battery_status(now)


func _advance_phase(now: int) -> void:
	if state == STATE_WARMUP:
		if _phase_elapsed_s(now) >= warmup_s:
			monitor.finalize_probe()
			_start_pause(1)
	elif state == STATE_PAUSE:
		if _phase_blocked:
			return
		if _phase_elapsed_s(now) >= pause_s:
			_start_replica(_pause_next_replica)
	elif state == STATE_REPLICA:
		if _phase_elapsed_s(now) >= replica_s:
			_finish_replica_normally(now)


func _phase_elapsed_s(now_usec: int) -> float:
	return maxf(float(now_usec - _phase_start_usec) / 1000000.0, 0.0)


func _phase_elapsed_fraction(now_usec: int, duration_s: float) -> float:
	if duration_s <= 0.0:
		return 1.0
	if state == STATE_PAUSE and _phase_blocked:
		return clampf(_blocked_phase_elapsed_s / duration_s, 0.0, 1.0)
	return clampf(_phase_elapsed_s(now_usec) / duration_s, 0.0, 1.0)


func _update_progress_ui(now_usec: int, force: bool) -> void:
	if not force and now_usec - _last_progress_ui_usec < 100000:
		return
	_last_progress_ui_usec = now_usec
	match state:
		STATE_WARMUP:
			var elapsed: float = _phase_elapsed_s(now_usec)
			var remaining: float = maxf(0.0, warmup_s - elapsed)
			overlay.set_progress(
				"Calentamiento",
				"Calentamiento previo | sin registro de replica | condicion: %s" % selected_condition,
				"Tiempo restante de calentamiento: %.1f s" % remaining,
				clampf(elapsed / maxf(warmup_s, 0.001), 0.0, 1.0)
			)
		STATE_PAUSE:
			var elapsed: float = _blocked_phase_elapsed_s if _phase_blocked else _phase_elapsed_s(now_usec)
			var remaining: float = maxf(0.0, pause_s - elapsed)
			var suffix: String = " (en espera de foco)" if _phase_blocked else ""
			overlay.set_progress(
				"Pausa",
				"Proxima: replica %d/%d | condicion: %s" % [_pause_next_replica, replica_count, selected_condition],
				"Tiempo restante de pausa: %.1f s%s" % [remaining, suffix],
				clampf(elapsed / maxf(pause_s, 0.001), 0.0, 1.0) if pause_s > 0.0 else 1.0
			)
		STATE_REPLICA:
			var elapsed: float = _phase_elapsed_s(now_usec)
			var remaining: float = maxf(0.0, replica_s - elapsed)
			overlay.set_progress(
				"Midiendo replica",
				"Replica %d/%d | intento %d | condicion: %s" % [_current_replica_index, replica_count, _current_attempt, selected_condition],
				"Tiempo restante de replica: %.1f s | duracion real objetivo: %.1f s" % [remaining, replica_s],
				clampf(elapsed / maxf(replica_s, 0.001), 0.0, 1.0)
			)


func _update_live_monitor_ui(now_usec: int) -> void:
	if now_usec - _last_monitor_ui_usec < 250000:
		return
	_last_monitor_ui_usec = now_usec
	overlay.set_monitor_text(_build_live_monitor_text())


func _build_live_monitor_text() -> String:
	var live: Dictionary = monitor.get_live_metrics()
	var info: Dictionary = _condition_render_info
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Escenario: e02 - %s" % SCENARIO_NAME)
	lines.append("FPS en vivo: %.1f | frame real (reloj monotonico): %.2f ms" % [float(live.get("fps", 0.0)), float(live.get("frame_ms", 0.0))])
	lines.append("process_ms: %s | physics_ms: %s" % [_format_metric(live.get("process_ms", NA), false), _format_metric(live.get("physics_ms", NA), false)])
	lines.append("Draw calls: %s | primitivas: %s | objetos renderizados: %s" % [
		_format_metric(live.get("draw_calls", NA), true),
		_format_metric(live.get("primitives", NA), true),
		_format_metric(live.get("rendered_objects", NA), true),
	])
	lines.append("Memoria (MB, vista de proceso): %s" % _format_metric(live.get("memory_mb", NA), false))
	lines.append("Viewport: %dx%d | resolucion interna: %sx%s" % [
		int(info.get("viewport_width", 0)), int(info.get("viewport_height", 0)),
		str(info.get("internal_width", NA)), str(info.get("internal_height", NA)),
	])
	var verified: Variant = info.get("pixel_reduction_verified", NA)
	lines.append("Escala render solicitada: %s | efectiva: %s | metodo: %s | verificada: %s" % [
		str(info.get("requested_scale", NA)), str(info.get("effective_scale", NA)),
		str(info.get("method", NA)), str(verified),
	])
	lines.append("V-Sync solicitado: %s | V-Sync efectivo/observado: %s | limite FPS: %s" % [
		str(_display_config.get("vsync_requested", NA)),
		str(_display_config.get("vsync_effective", NA)),
		str(_display_config.get("fps_limit_effective", Engine.max_fps)),
	])
	return "\n".join(lines)


func _build_waiting_monitor_text() -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Monitor: en espera de iniciar.")
	lines.append("Escenario: e02 - %s | Condicion: %s" % [SCENARIO_NAME, selected_condition])
	lines.append("Las metricas de render se muestran como N/A hasta el calentamiento si el renderizador no las expone.")
	lines.append("El frame real se medira con Time.get_ticks_usec(); process/physics ms son monitores separados de Godot.")
	return "\n".join(lines)


# --- Condiciones ---------------------------------------------------------------

func _root_render_info(method: String) -> Dictionary:
	var vp_size: Vector2i = _get_root_viewport_size()
	return {
		"requested_scale": 1.0,
		"effective_scale": 1.0,
		"method": method,
		"viewport_width": vp_size.x,
		"viewport_height": vp_size.y,
		"internal_width": vp_size.x,
		"internal_height": vp_size.y,
		"pixel_reduction_verified": NA,
	}


func _get_root_viewport_size() -> Vector2i:
	var root_viewport: Viewport = get_viewport()
	if root_viewport == null:
		return Vector2i.ZERO
	var rect: Rect2 = root_viewport.get_visible_rect()
	return Vector2i(maxi(1, int(round(rect.size.x))), maxi(1, int(round(rect.size.y))))


func _vegetation_structure_label() -> String:
	var selection: Dictionary = ObjectTestDiagnostics.get_selection_summary(main.scenario_generator)
	if str(selection.get("generation_mode", "")) == "multimesh":
		return "%d lotes MultiMesh, %d instancias" % [
			int(selection.get("multimesh_nodes", 0)),
			int(selection.get("multimesh_instances", 0)),
		]
	return "%d MeshInstance3D" % int(selection.get("mesh_instance_nodes", selection.get("hidden_meshes", 0)))


func _collect_optimization_config_info() -> Dictionary:
	var selection: Dictionary = ObjectTestDiagnostics.get_selection_summary(main.scenario_generator)
	var light: DirectionalLight3D = main.get_node_or_null("DirectionalLight3D") as DirectionalLight3D
	var directional_shadow: bool = light != null and light.shadow_enabled
	var render_mode: String = str(selection.get("generation_mode", "unknown"))
	var batches: int = int(selection.get("multimesh_nodes", 0))
	var instances: int = int(selection.get("multimesh_instances", 0))
	var logical_meshes: int = int(selection.get("hidden_meshes", 0))
	var shadow_on_meshes: int = int(selection.get("cast_shadow_on_meshes", 0))
	var shadow_off_meshes: int = int(selection.get("shadow_disabled_meshes", 0))
	var shadow_on_batches: int = int(selection.get("cast_shadow_batches", 0))
	var shadow_off_batches: int = int(selection.get("shadow_disabled_batches", 0))
	var config_text: String = (
		"profile=%s;vegetation=%s;batches=%d;instances=%d;logical_meshes=%d;"
		+ "shadow_on_meshes=%d;shadow_off_meshes=%d;shadow_on_batches=%d;shadow_off_batches=%d;"
		+ "directional_light_shadow=%s"
	) % [
		ACTIVE_BUILD_PROFILE, render_mode, batches, instances, logical_meshes,
		shadow_on_meshes, shadow_off_meshes, shadow_on_batches, shadow_off_batches,
		str(directional_shadow).to_lower(),
	]
	return {
		"build_profile": ACTIVE_BUILD_PROFILE,
		"optimization_config": config_text,
		"vegetation_render_mode": render_mode,
		"scene_multimesh_batches": batches,
		"scene_multimesh_instances": instances,
		"scene_logical_meshes": logical_meshes,
		"shadow_casting_meshes": shadow_on_meshes,
		"shadow_disabled_meshes": shadow_off_meshes,
		"shadow_casting_batches": shadow_on_batches,
		"shadow_disabled_batches": shadow_off_batches,
		"directional_light_shadow_enabled": directional_shadow,
	}


func _apply_optimization_metadata(info: Dictionary) -> void:
	var config: Dictionary = _collect_optimization_config_info()
	for key in config.keys():
		info[key] = config[key]


func _apply_condition(condition_name: String) -> void:
	_restore_condition_render()
	_condition_ready = false
	_condition_error = ""
	_object_selection_summary = {}
	_condition_render_info = _root_render_info("root_viewport_compatibility")
	_apply_optimization_metadata(_condition_render_info)
	if UNAVAILABLE_CONDITIONS.has(condition_name):
		_condition_error = str(UNAVAILABLE_CONDITIONS.get(condition_name, "condicion_no_disponible"))
		_update_overlay_config_text()
		return
	if RESERVED_CONDITIONS.has(condition_name):
		_condition_error = "reservada_sin_optimizacion"
		_update_overlay_config_text()
		return
	match condition_name:
		CONDITION_BASELINE:
			if ACTIVE_BUILD_PROFILE != "BASELINE":
				_condition_error = "baseline_no_disponible_en_build_optimizado"
				_update_overlay_config_text()
				return
			_condition_render_info = _root_render_info("root_viewport_compatibility")
			_apply_optimization_metadata(_condition_render_info)
			_condition_ready = true
		CONDITION_OPT_1:
			if ACTIVE_BUILD_PROFILE != "OPT_1":
				_condition_error = "opt1_no_disponible_en_build_opt2"
				_update_overlay_config_text()
				return
			var opt1_check: Dictionary = ObjectTestDiagnostics.verify_optimization_state(
				main.scenario_generator, "OPT_1"
			)
			if not bool(opt1_check.get("ok", false)):
				_condition_error = "opt1_estado_invalido:%s" % str(opt1_check.get("reason", "desconocido"))
				_update_overlay_config_text()
				return
			_condition_render_info = _root_render_info("root_viewport_compatibility")
			_apply_optimization_metadata(_condition_render_info)
			_condition_ready = true
		CONDITION_OPT_2:
			var opt2_check: Dictionary = ObjectTestDiagnostics.verify_optimization_state(
				main.scenario_generator, "OPT_2"
			)
			if not bool(opt2_check.get("ok", false)):
				_condition_error = "opt2_estado_invalido:%s" % str(opt2_check.get("reason", "desconocido"))
				_update_overlay_config_text()
				return
			_condition_render_info = _root_render_info("root_viewport_compatibility")
			_apply_optimization_metadata(_condition_render_info)
			_condition_ready = true
		CONDITION_OBJECT_TEST:
			var selection: Dictionary = ObjectTestDiagnostics.get_selection_summary(main.scenario_generator)
			if not bool(selection.get("ok", false)):
				_condition_error = str(selection.get("reason", "grupo_no_encontrado"))
				_update_overlay_config_text()
				return
			if int(selection.get("collision_nodes", 0)) > 0 or int(selection.get("script_nodes", 0)) > 0 or int(selection.get("interactable_nodes", 0)) > 0:
				_condition_error = "grupo_con_logica_o_colision_no_ocultable"
				_update_overlay_config_text()
				return
			var snapshot: Dictionary = ObjectTestDiagnostics.hide_selected_group(main.scenario_generator)
			if not bool(snapshot.get("ok", false)):
				_condition_error = str(snapshot.get("reason", "no_se_pudo_ocultar"))
				_update_overlay_config_text()
				return
			_object_visibility_snapshot = snapshot
			_object_selection_summary = selection
			_condition_render_info = _root_render_info("root_viewport_compatibility_object_test")
			_condition_render_info["object_test_target"] = str(selection.get("target", ""))
			_condition_render_info["object_test_hidden_props"] = int(selection.get("hidden_props", 0))
			_condition_render_info["object_test_hidden_meshes"] = int(selection.get("hidden_meshes", 0))
			_apply_optimization_metadata(_condition_render_info)
			_condition_ready = true
		CONDITION_PIXEL_TEST:
			var info: Dictionary = pixel_renderer.enable(main.player.window_camera, PixelTestRenderer.REQUESTED_SCALE)
			await get_tree().process_frame
			if pixel_renderer.is_active():
				info = pixel_renderer.verify()
			if bool(info.get("ok", false)):
				_condition_render_info = {
					"requested_scale": float(info.get("requested_scale", PixelTestRenderer.REQUESTED_SCALE)),
					"effective_scale": float(info.get("effective_scale", 0.0)),
					"method": str(info.get("method", PixelTestRenderer.METHOD)),
					"viewport_width": int(info.get("viewport_width", 0)),
					"viewport_height": int(info.get("viewport_height", 0)),
					"internal_width": int(info.get("internal_width", 0)),
					"internal_height": int(info.get("internal_height", 0)),
					"pixel_reduction_verified": true,
					"verification_detail": str(info.get("verification_detail", "ok")),
				}
				_apply_optimization_metadata(_condition_render_info)
				_condition_ready = true
			else:
				_condition_error = "pixel_test_no_verificado:%s" % str(info.get("verification_detail", "desconocido"))
				pixel_renderer.disable()
				_condition_render_info = _root_render_info("root_viewport_compatibility")
				_condition_render_info["pixel_reduction_verified"] = false
				_apply_optimization_metadata(_condition_render_info)
				_condition_ready = false
		_:
			_condition_error = "condicion_desconocida"
	_update_overlay_config_text()


func _verify_condition_before_start() -> bool:
	if not _condition_ready:
		return false
	if selected_condition == CONDITION_PIXEL_TEST:
		if not pixel_renderer.is_active():
			_condition_error = "pixel_test_inactivo"
			_condition_ready = false
			return false
		var info: Dictionary = pixel_renderer.verify()
		if not bool(info.get("ok", false)):
			_condition_error = "pixel_test_no_verificado:%s" % str(info.get("verification_detail", "desconocido"))
			_condition_ready = false
			return false
		_condition_render_info["requested_scale"] = float(info.get("requested_scale", 0.5))
		_condition_render_info["effective_scale"] = float(info.get("effective_scale", 0.0))
		_condition_render_info["method"] = str(info.get("method", PixelTestRenderer.METHOD))
		_condition_render_info["viewport_width"] = int(info.get("viewport_width", 0))
		_condition_render_info["viewport_height"] = int(info.get("viewport_height", 0))
		_condition_render_info["internal_width"] = int(info.get("internal_width", 0))
		_condition_render_info["internal_height"] = int(info.get("internal_height", 0))
		_condition_render_info["pixel_reduction_verified"] = true
		_condition_ready = true
	elif selected_condition == CONDITION_OBJECT_TEST:
		if _object_visibility_snapshot.is_empty() or not bool(_object_visibility_snapshot.get("ok", false)):
			_condition_error = "object_test_sin_grupo_oculto"
			_condition_ready = false
			return false
		var node: Variant = _object_visibility_snapshot.get("node", null)
		if node == null or not is_instance_valid(node) or (node as Node3D).visible:
			_condition_error = "object_test_grupo_no_oculto"
			_condition_ready = false
			return false
	elif selected_condition == CONDITION_OPT_1 or selected_condition == CONDITION_OPT_2:
		var check: Dictionary = ObjectTestDiagnostics.verify_optimization_state(
			main.scenario_generator, selected_condition
		)
		if not bool(check.get("ok", false)):
			_condition_error = "%s_estado_invalido:%s" % [
				selected_condition.to_lower(), str(check.get("reason", "desconocido")),
			]
			_condition_ready = false
			return false
		_apply_optimization_metadata(_condition_render_info)
	_condition_error = ""
	return true


func _restore_condition_render() -> void:
	if pixel_renderer != null and pixel_renderer.is_active():
		pixel_renderer.disable()
	if not _object_visibility_snapshot.is_empty():
		ObjectTestDiagnostics.restore_visibility(_object_visibility_snapshot)
		_object_visibility_snapshot = {}
	if _condition_render_info.is_empty():
		_condition_render_info = _root_render_info("root_viewport_compatibility")


# --- Configuracion V-Sync / limite artificial de FPS ---------------------------

func _apply_experimental_display_config() -> void:
	if _experiment_config_applied:
		return
	_display_config_error = ""
	var original_max_fps: int = Engine.max_fps
	var is_headless: bool = DisplayServer.get_name() == "headless"
	var supports_vsync: bool = DisplayServer.has_method("window_get_vsync_mode") and DisplayServer.has_method("window_set_vsync_mode") and not is_headless
	var original_vsync_mode: int = -1
	if supports_vsync:
		original_vsync_mode = int(DisplayServer.window_get_vsync_mode())
	_display_snapshot = {
		"max_fps": original_max_fps,
		"supports_vsync": supports_vsync,
		"vsync_mode": original_vsync_mode,
	}
	Engine.max_fps = 0
	var requested_vsync: String = "disabled"
	var effective_vsync: String = NA
	if OS.has_feature("web"):
		# En Web el navegador/WebXR impone su propio ciclo de presentacion; no se
		# puede desactivar V-Sync de forma fiable desde el juego.
		effective_vsync = NA
	elif supports_vsync:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var observed_mode: int = int(DisplayServer.window_get_vsync_mode())
		effective_vsync = BenchmarkMetadata.vsync_mode_name(observed_mode)
	else:
		effective_vsync = NA
	_display_config = {
		"vsync_requested": requested_vsync,
		"vsync_effective": effective_vsync,
		"fps_limit": Engine.max_fps,
		"fps_limit_requested": "0 (sin limite artificial)",
		"fps_limit_effective": Engine.max_fps,
	}
	_experiment_config_applied = true
	_update_overlay_config_text()


func _restore_experimental_display_config() -> void:
	if not _experiment_config_applied:
		return
	var original_max_fps: int = int(_display_snapshot.get("max_fps", 0))
	Engine.max_fps = original_max_fps
	if bool(_display_snapshot.get("supports_vsync", false)):
		var original_mode: int = int(_display_snapshot.get("vsync_mode", DisplayServer.VSYNC_ENABLED))
		DisplayServer.window_set_vsync_mode(original_mode)
	_experiment_config_applied = false
	_display_config = {}
	_update_overlay_config_text()


func _refresh_power_status() -> void:
	if _power_choice == "auto":
		var web_status: String = _web_power_status
		if OS.has_feature("web") and (web_status.is_empty() or web_status == "pending"):
			web_status = BenchmarkMetadata.poll_web_battery_status()
			if not web_status.is_empty():
				_web_power_status = web_status
		_resolved_power_status = BenchmarkMetadata.resolve_power_status("auto", web_status)
	else:
		_resolved_power_status = BenchmarkMetadata.resolve_power_status(_power_choice, _web_power_status)
	if overlay != null:
		overlay.set_auto_power_status(_resolved_power_status)


func _poll_web_battery_status(now_usec: int) -> void:
	if not OS.has_feature("web"):
		return
	if now_usec - _battery_poll_accum_usec < 1000000:
		return
	_battery_poll_accum_usec = now_usec
	var status: String = BenchmarkMetadata.poll_web_battery_status()
	if status.is_empty():
		status = NA
	if status != _web_power_status:
		_web_power_status = status
		_refresh_power_status()


# --- Snapshot y restauracion del juego ----------------------------------------

func _capture_gameplay_snapshot() -> void:
	var cond: PlayerCondition = main.player_condition
	var player: HybridPlayer = main.player
	var cam: Camera3D = player.window_camera
	_gameplay_snapshot = {
		"scenario_id": str(main.current_scenario_dict.get("id", cond.current_scenario_id)),
		"condition": {
			"stamina": cond.stamina,
			"hydration": cond.hydration,
			"energy": cond.energy,
			"fatigue": cond.fatigue,
			"carried_weight_kg": cond.carried_weight_kg,
			"is_resting": cond.is_resting,
			"walked_distance_m": cond.walked_distance_m,
			"portal_skipped_distance_m": cond.portal_skipped_distance_m,
			"virtual_distance_m": cond.virtual_distance_m,
			"current_scenario_id": cond.current_scenario_id,
			"current_geo_km": cond.current_geo_km,
		},
		"inventory_slots": cond.inventory.get_slots_snapshot(),
		"inventory_selected_index": cond.inventory.selected_index,
		"inventory_local_uid_counter": cond.inventory._local_uid_counter,
		"world_collected_uids": main.world_state.collected_uids.duplicate(true),
		"world_dropped_by_scenario": main.world_state.dropped_by_scenario.duplicate(true),
		"player_transform": player.global_transform,
		"player_rotation": player.rotation,
		"player_velocity": player.velocity,
		"player_last_safe_position": player.last_safe_position,
		"player_fall_recovery_count": player.fall_recovery_count,
		"camera_transform": cam.transform,
		"camera_current": cam.current,
		"camera_pitch": player._pitch_rad,
		"player_locomotion_enabled": player.locomotion_enabled,
		"player_mouse_captured": player.mouse_captured,
		"player_touch_move": player._touch_move,
		"player_xr_active": player.xr_active,
		"mouse_mode": Input.mouse_mode,
		"player_unhandled_input": player.is_processing_unhandled_input(),
		"inventory_open": main._inventory_open,
		"drop_counter": main._drop_counter,
	}


func _restore_gameplay_snapshot() -> void:
	if not _snapshot_taken:
		return
	var snap: Dictionary = _gameplay_snapshot
	if snap.is_empty():
		return
	var cond: PlayerCondition = main.player_condition
	var player: HybridPlayer = main.player
	main.world_state.collected_uids = (snap.get("world_collected_uids", {}) as Dictionary).duplicate(true)
	main.world_state.dropped_by_scenario = (snap.get("world_dropped_by_scenario", {}) as Dictionary).duplicate(true)
	_assign_inventory(cond.inventory, snap.get("inventory_slots", []), int(snap.get("inventory_selected_index", 0)), int(snap.get("inventory_local_uid_counter", 0)))
	_assign_condition_fields(cond, snap.get("condition", {}))
	main._drop_counter = int(snap.get("drop_counter", 0))
	main._inventory_open = bool(snap.get("inventory_open", true))
	main.hud.set_inventory_open(main._inventory_open)
	main.experimental_input_locked = false
	var original_scenario: String = str(snap.get("scenario_id", "e01"))
	if original_scenario.is_empty():
		original_scenario = "e01"
	await main._load_scenario(original_scenario)
	_assign_condition_fields(cond, snap.get("condition", {}))
	player.global_transform = snap.get("player_transform", player.global_transform)
	player.rotation = snap.get("player_rotation", player.rotation)
	player.velocity = snap.get("player_velocity", Vector3.ZERO)
	player.last_safe_position = snap.get("player_last_safe_position", player.last_safe_position)
	player.fall_recovery_count = int(snap.get("player_fall_recovery_count", 0))
	player.set_locomotion_enabled(bool(snap.get("player_locomotion_enabled", true)))
	player.window_camera.transform = snap.get("camera_transform", player.window_camera.transform)
	player.window_camera.current = bool(snap.get("camera_current", true))
	player._pitch_rad = float(snap.get("camera_pitch", 0.0))
	player._touch_move = snap.get("player_touch_move", Vector2.ZERO)
	player.mouse_captured = bool(snap.get("player_mouse_captured", false))
	player.set_process_unhandled_input(bool(snap.get("player_unhandled_input", true)))
	Input.mouse_mode = int(snap.get("mouse_mode", Input.MOUSE_MODE_VISIBLE))
	cond.is_resting = bool(snap.get("condition", {}).get("is_resting", false))
	if main != null:
		main._on_rest_changed(cond.is_resting)
		main._on_condition_changed()
		main.interaction_detector.refresh_now()
		main.hud.set_feedback("Benchmark GTA S8 cerrado. Estado de juego y configuracion restaurados.", MainController.FEEDBACK_INFO)
	_snapshot_taken = false


func _assign_inventory(inv: InventoryModel, slots_snapshot: Variant, selected_index: int, local_uid_counter: int) -> void:
	inv.slots.clear()
	var source_slots: Array = slots_snapshot if slots_snapshot is Array else []
	for i in range(inv.slot_count):
		if i < source_slots.size() and source_slots[i] is Dictionary:
			inv.slots.append((source_slots[i] as Dictionary).duplicate(true))
		else:
			inv.slots.append({})
	inv.selected_index = clampi(selected_index, 0, maxi(inv.slot_count - 1, 0))
	inv._local_uid_counter = local_uid_counter


func _assign_condition_fields(cond: PlayerCondition, data: Dictionary) -> void:
	if data.is_empty():
		return
	cond.stamina = float(data.get("stamina", cond.stamina))
	cond.hydration = float(data.get("hydration", cond.hydration))
	cond.energy = float(data.get("energy", cond.energy))
	cond.fatigue = float(data.get("fatigue", cond.fatigue))
	cond.carried_weight_kg = float(data.get("carried_weight_kg", cond.carried_weight_kg))
	cond.is_resting = bool(data.get("is_resting", cond.is_resting))
	cond.walked_distance_m = float(data.get("walked_distance_m", cond.walked_distance_m))
	cond.portal_skipped_distance_m = float(data.get("portal_skipped_distance_m", cond.portal_skipped_distance_m))
	cond.virtual_distance_m = float(data.get("virtual_distance_m", cond.virtual_distance_m))
	cond.current_scenario_id = str(data.get("current_scenario_id", cond.current_scenario_id))
	cond.current_geo_km = float(data.get("current_geo_km", cond.current_geo_km))


func _reset_benchmark_gameplay_state() -> void:
	var cond: PlayerCondition = main.player_condition
	cond.stamina = cond.config.initial_stamina
	cond.hydration = cond.config.initial_hydration
	cond.energy = cond.config.initial_energy
	cond.fatigue = cond.config.initial_fatigue
	cond.carried_weight_kg = 0.0
	cond.is_resting = false
	cond.walked_distance_m = 0.0
	cond.portal_skipped_distance_m = 0.0
	cond.virtual_distance_m = 0.0
	var inv: InventoryModel = cond.inventory
	inv.slots.clear()
	for _i in range(inv.slot_count):
		inv.slots.append({})
	inv.selected_index = 0
	inv._local_uid_counter = 0
	main.world_state.collected_uids.clear()
	main.world_state.dropped_by_scenario.clear()
	main._drop_counter = 0
	cond.current_scenario_id = SCENARIO_ID
	cond.current_geo_km = _get_scenario_geo_km(SCENARIO_ID)
	main._on_condition_changed()


func _get_scenario_geo_km(scenario_id: String) -> float:
	if main != null and main.route_repo != null:
		var scenario: Dictionary = main.route_repo.get_scenario(scenario_id)
		if not scenario.is_empty():
			return float(scenario.get("gpx", {}).get("route_dist_km", 0.0)) if scenario.get("gpx", {}).has("route_dist_km") else float(scenario.get("gpx", {}).get("route_dist_m", 0.0)) / 1000.0
	return 4.486411 if scenario_id == SCENARIO_ID else 2.87032


func _block_gameplay_inputs_for_benchmark() -> void:
	var player: HybridPlayer = main.player
	player.set_locomotion_enabled(false)
	player.velocity = Vector3.ZERO
	player._touch_move = Vector2.ZERO
	player.mouse_captured = false
	player.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main.hud.set_interaction_prompt(false, "")
	# El panel de inventario ocupa la esquina inferior derecha; se oculta solo
	# durante el benchmark para no tapar el HUD experimental y se restaura al salir.
	main._inventory_open = false
	main.hud.set_inventory_open(false)


func _apply_fixed_pose() -> void:
	var player: HybridPlayer = main.player
	var pose: Dictionary = _compute_fixed_pose()
	var pos: Vector3 = pose.get("player_pos", main.scenario_generator.spawn_local_pos)
	var yaw: float = float(pose.get("yaw", 0.0))
	var pitch: float = float(pose.get("pitch", 0.0))
	player.global_position = pos
	player.rotation = Vector3(0.0, yaw, 0.0)
	player.velocity = Vector3.ZERO
	player._touch_move = Vector2.ZERO
	player.window_camera.position = Vector3(0.0, 1.6, 0.0)
	player.window_camera.rotation = Vector3(pitch, 0.0, 0.0)
	player._pitch_rad = pitch
	player.window_camera.current = true
	player.set_locomotion_enabled(false)
	player.set_process_unhandled_input(false)
	player.mouse_captured = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	main.experimental_input_locked = true


func _compute_fixed_pose() -> Dictionary:
	var spawn: Vector3 = main.scenario_generator.spawn_local_pos
	var station: Node3D = main.scenario_generator.get_node_or_null("Estacion_e02") as Node3D
	var target: Vector3 = station.global_position + Vector3(0.0, 1.35, 0.0) if station != null else Vector3(4.6, spawn.y + 1.2, 0.0)
	var cam_height: float = 1.6
	var dx: float = target.x - spawn.x
	var dz: float = target.z - spawn.z
	var dy: float = target.y - (spawn.y + cam_height)
	var horizontal: float = sqrt(dx * dx + dz * dz)
	var yaw: float = atan2(-dx, -dz) if horizontal > 0.0001 else 0.0
	var pitch: float = atan2(dy, maxf(horizontal, 0.0001))
	return {
		"player_pos": Vector3(spawn.x, spawn.y, spawn.z),
		"yaw": yaw,
		"pitch": pitch,
		"target": target,
	}


# --- Metadatos y CSV -----------------------------------------------------------

func _collect_camera_metadata() -> Dictionary:
	var cam: Camera3D = main.player.window_camera
	var global_pos: Vector3 = cam.global_position
	var rot_deg: Vector3 = cam.global_rotation_degrees
	return {
		"camera_pos_x": snappedf(global_pos.x, 0.0001),
		"camera_pos_y": snappedf(global_pos.y, 0.0001),
		"camera_pos_z": snappedf(global_pos.z, 0.0001),
		"camera_rot_x": snappedf(rot_deg.x, 0.0001),
		"camera_rot_y": snappedf(rot_deg.y, 0.0001),
		"camera_rot_z": snappedf(rot_deg.z, 0.0001),
		"camera_fov": snappedf(cam.fov, 0.001),
	}


func _build_replica_base(replica: int, attempt: int) -> Dictionary:
	var info: Dictionary = _condition_render_info
	var static_meta: Dictionary = _run_static_meta
	var base := {
		"run_id": current_run_id,
		"timestamp": _utc_timestamp(),
		"platform": str(static_meta.get("platform", NA)),
		"device": str(static_meta.get("device", NA)),
		"browser": str(static_meta.get("browser", NA)),
		"browser_version": str(static_meta.get("browser_version", NA)),
		"condition": selected_condition,
		"replica": replica,
		"attempt": attempt,
		"valid": 0,
		"invalid_reason": "",
		"render_scale": info.get("effective_scale", 1.0),
		"render_scale_requested": info.get("requested_scale", 1.0),
		"render_scale_effective": info.get("effective_scale", 1.0),
		"render_method": str(info.get("method", NA)),
		"viewport_width": int(info.get("viewport_width", 0)),
		"viewport_height": int(info.get("viewport_height", 0)),
		"internal_width": int(info.get("internal_width", NA)),
		"internal_height": int(info.get("internal_height", NA)),
		"pixel_reduction_verified": info.get("pixel_reduction_verified", NA),
		"scenario": SCENARIO_ID,
		"scenario_name": SCENARIO_NAME,
		"project_version": str(static_meta.get("project_version", "unknown")),
		"engine_version": str(static_meta.get("engine_version", "unknown")),
		"commit": str(static_meta.get("commit", "unknown")),
		"build_branch": str(static_meta.get("build_branch", "unknown")),
		"build_profile": str(info.get("build_profile", ACTIVE_BUILD_PROFILE)),
		"optimization_config": str(info.get("optimization_config", "")),
		"vegetation_render_mode": str(info.get("vegetation_render_mode", NA)),
		"scene_multimesh_batches": int(info.get("scene_multimesh_batches", 0)),
		"scene_multimesh_instances": int(info.get("scene_multimesh_instances", 0)),
		"scene_logical_meshes": int(info.get("scene_logical_meshes", 0)),
		"shadow_casting_meshes": int(info.get("shadow_casting_meshes", 0)),
		"shadow_disabled_meshes": int(info.get("shadow_disabled_meshes", 0)),
		"shadow_casting_batches": int(info.get("shadow_casting_batches", 0)),
		"shadow_disabled_batches": int(info.get("shadow_disabled_batches", 0)),
		"directional_light_shadow_enabled": bool(info.get("directional_light_shadow_enabled", false)),
		"vsync_requested": str(_display_config.get("vsync_requested", NA)),
		"vsync_effective": str(_display_config.get("vsync_effective", NA)),
		"fps_limit": _display_config.get("fps_limit", Engine.max_fps),
		"fps_limit_requested": str(_display_config.get("fps_limit_requested", NA)),
		"fps_limit_effective": _display_config.get("fps_limit_effective", Engine.max_fps),
		"charger_status": _run_power_status,
		"thermal_state": _run_thermal_state,
		"warmup_s": warmup_s,
		"pause_s": pause_s,
		"user_agent": str(static_meta.get("user_agent", NA)),
		"pair_key": "",
		"object_test_target": str(info.get("object_test_target", "")),
		"object_test_hidden_props": int(info.get("object_test_hidden_props", 0)),
		"object_test_hidden_meshes": int(info.get("object_test_hidden_meshes", 0)),
		"source": OUTPUT_SOURCE,
	}
	base.merge(_collect_camera_metadata(), true)
	return base


func _record_replica_summary(summary: Dictionary, valid: bool, invalid_reason: String) -> void:
	if _current_replica_base.is_empty():
		_current_replica_base = _build_replica_base(_current_replica_index, maxi(_current_attempt, 1))
	var base: Dictionary = _current_replica_base.duplicate(true)
	base["valid"] = 1 if valid else 0
	base["invalid_reason"] = "" if valid else invalid_reason
	var samples: Array = summary.get("samples", [])
	for sample_variant in samples:
		if not (sample_variant is Dictionary):
			continue
		var sample: Dictionary = sample_variant as Dictionary
		var detail: Dictionary = base.duplicate(true)
		for key in ["sample_index", "elapsed_s", "fps", "frame_ms", "process_ms", "physics_ms", "draw_calls", "primitives", "rendered_objects", "memory_mb"]:
			detail[key] = sample.get(key, NA)
		detail_rows.append(detail)
	var summary_row: Dictionary = base.duplicate(true)
	summary_row["elapsed_s"] = summary.get("elapsed_s", 0.0)
	summary_row["fps"] = summary.get("fps", 0.0)
	summary_row["frame_ms"] = summary.get("frame_ms", 0.0)
	summary_row["frame_ms_min"] = summary.get("frame_ms_min", 0.0)
	summary_row["frame_ms_max"] = summary.get("frame_ms_max", 0.0)
	summary_row["frame_ms_p95"] = summary.get("frame_ms_p95", 0.0)
	summary_row["total_frames"] = int(summary.get("total_frames", 0))
	summary_row["valid_samples"] = int(summary.get("valid_samples", 0))
	summary_row["max_frame_gap_ms"] = summary.get("max_frame_gap_ms", 0.0)
	summary_row["process_ms"] = _mean_from_samples(samples, "process_ms")
	summary_row["physics_ms"] = _mean_from_samples(samples, "physics_ms")
	summary_row["draw_calls"] = _mean_from_samples(samples, "draw_calls")
	summary_row["primitives"] = _mean_from_samples(samples, "primitives")
	summary_row["rendered_objects"] = _mean_from_samples(samples, "rendered_objects")
	summary_row["memory_mb"] = _mean_from_samples(samples, "memory_mb")
	summary_rows.append(summary_row)


func _mean_from_samples(samples: Array, key: String) -> Variant:
	var total: float = 0.0
	var count: int = 0
	for sample_variant in samples:
		if not (sample_variant is Dictionary):
			continue
		var sample: Dictionary = sample_variant as Dictionary
		var value: Variant = sample.get(key, NA)
		if value is int or value is float:
			total += float(value)
			count += 1
	if count == 0:
		return NA
	return snappedf(total / float(count), 0.001)


func _finalize_csv_and_save() -> void:
	last_detail_csv = BenchmarkCsv.build_csv(detail_rows, BenchmarkCsv.DETAIL_COLUMNS)
	last_summary_csv = BenchmarkCsv.build_csv(summary_rows, BenchmarkCsv.SUMMARY_COLUMNS)
	last_saved_paths = {}
	if not auto_save_local:
		return
	_save_local_both()


func _save_local_both() -> Dictionary:
	var paths := {"detail": "", "summary": ""}
	if current_run_id.is_empty():
		return paths
	if not last_detail_csv.is_empty():
		paths["detail"] = BenchmarkCsv.save_local(export_directory, "%s_detalle.csv" % current_run_id, last_detail_csv)
	if not last_summary_csv.is_empty():
		paths["summary"] = BenchmarkCsv.save_local(export_directory, "%s_resumen.csv" % current_run_id, last_summary_csv)
	last_saved_paths = paths
	return paths


func _export_detail() -> bool:
	if last_detail_csv.is_empty() and not detail_rows.is_empty():
		last_detail_csv = BenchmarkCsv.build_csv(detail_rows, BenchmarkCsv.DETAIL_COLUMNS)
	if last_detail_csv.is_empty():
		return false
	var filename: String = "%s_detalle.csv" % current_run_id
	return _export_csv(filename, last_detail_csv, "detail")


func _export_summary() -> bool:
	if last_summary_csv.is_empty() and not summary_rows.is_empty():
		last_summary_csv = BenchmarkCsv.build_csv(summary_rows, BenchmarkCsv.SUMMARY_COLUMNS)
	if last_summary_csv.is_empty():
		return false
	var filename: String = "%s_resumen.csv" % current_run_id
	return _export_csv(filename, last_summary_csv, "summary")


func _export_csv(filename: String, content: String, kind: String) -> bool:
	if OS.has_feature("web"):
		var downloaded: bool = BenchmarkCsv.download_web(filename, content)
		if downloaded:
			last_saved_paths[kind] = "web_download:" + filename
			_results_append_line("Descarga iniciada en el navegador: %s" % filename)
			return true
		var fallback_path: String = BenchmarkCsv.save_local(export_directory, filename, content)
		if not fallback_path.is_empty():
			last_saved_paths[kind] = fallback_path
			_results_append_line("No se pudo iniciar la descarga Web; respaldo local: %s" % fallback_path)
			return true
		_results_append_line("No se pudo descargar %s. Revise permisos del navegador." % filename)
		return false
	var path: String = BenchmarkCsv.save_local(export_directory, filename, content)
	if not path.is_empty():
		last_saved_paths[kind] = path
		_results_append_line("CSV guardado: %s" % path)
		return true
	_results_append_line("No se pudo guardar %s en %s" % [filename, export_directory])
	return false


# --- Finalizacion / cancelacion ------------------------------------------------

func _finish_run(cancelled: bool) -> void:
	if _finalizing:
		return
	_finalizing = true
	_run_active = false
	monitor.end_live()
	_restore_condition_render()
	_restore_experimental_display_config()
	_finalize_csv_and_save()
	var has_data: bool = not summary_rows.is_empty()
	var target_state: String = STATE_CANCELLED if (cancelled and has_data) else (STATE_FINISHED if not cancelled else STATE_IDLE)
	state = target_state
	_phase_blocked = false
	if target_state == STATE_IDLE:
		overlay.set_phase(BenchmarkOverlay.PHASE_IDLE)
		overlay.show_collapsed()
	else:
		var overlay_phase: String = BenchmarkOverlay.PHASE_FINISHED if target_state == STATE_FINISHED else BenchmarkOverlay.PHASE_CANCELLED
		overlay.set_phase(overlay_phase)
		overlay.set_controls_for_phase(overlay_phase, false, has_data)
		overlay.set_progress(
			"Finalizado" if target_state == STATE_FINISHED else "Cancelado - datos parciales conservados",
			"Replicas registradas: %d | validas: %d" % [summary_rows.size(), _count_valid_replicas()],
			"Configuracion experimental restaurada; descargue los CSV antes de cerrar.",
			1.0
		)
		_refresh_results_text("")
	await _restore_gameplay_snapshot()
	_finalizing = false


func cancel_run() -> void:
	if state == STATE_IDLE or state == STATE_FINISHED or state == STATE_CANCELLED or _finalizing:
		return
	if state == STATE_LOADING:
		_cancel_requested_during_load = true
		return
	_finalizing = true
	var now: int = Time.get_ticks_usec()
	if state == STATE_REPLICA and monitor.is_replica_active():
		var summary: Dictionary = monitor.stop_replica(now)
		monitor.end_live()
		if not summary.is_empty():
			_record_replica_summary(summary, false, "cancelled")
	elif state == STATE_INTERRUPTED:
		monitor.end_live()
	else:
		monitor.end_live()
	_run_active = false
	_restore_condition_render()
	_restore_experimental_display_config()
	if state != STATE_READY and (not detail_rows.is_empty() or not summary_rows.is_empty()):
		_finalize_csv_and_save()
	await _restore_gameplay_snapshot()
	var has_data: bool = not summary_rows.is_empty()
	if has_data:
		state = STATE_CANCELLED
		overlay.set_phase(BenchmarkOverlay.PHASE_CANCELLED)
		overlay.set_controls_for_phase(BenchmarkOverlay.PHASE_CANCELLED, false, true)
		overlay.set_progress(
			"Cancelado - datos parciales conservados",
			"Replicas registradas: %d | validas: %d" % [summary_rows.size(), _count_valid_replicas()],
			"Estado de juego restaurado. Descargue los CSV parciales antes de cerrar.",
			1.0
		)
		_refresh_results_text("")
	else:
		state = STATE_IDLE
		overlay.set_phase(BenchmarkOverlay.PHASE_IDLE)
		overlay.show_collapsed()
		overlay.set_state_text("Benchmark cancelado. Estado de juego y configuracion restaurados.")
		overlay.set_results_text("")
	_finalizing = false


func close_results() -> void:
	if state != STATE_FINISHED and state != STATE_CANCELLED:
		return
	state = STATE_IDLE
	overlay.set_phase(BenchmarkOverlay.PHASE_IDLE)
	overlay.show_collapsed()


func _count_valid_replicas() -> int:
	var count: int = 0
	for row in summary_rows:
		if int(row.get("valid", 0)) == 1 and str(row.get("condition", "")) == selected_condition:
			count += 1
	return count


# --- Texto de estado / resultados ---------------------------------------------

func _update_overlay_config_text() -> void:
	if overlay == null:
		return
	var info: Dictionary = _condition_render_info
	var lines: PackedStringArray = PackedStringArray()
	lines.append("Condicion: %s | Escala 3D: solicitada %s, efectiva %s, metodo %s | Viewport %dx%d -> interno %sx%s" % [
		selected_condition,
		str(info.get("requested_scale", NA)),
		str(info.get("effective_scale", NA)),
		str(info.get("method", NA)),
		int(info.get("viewport_width", 0)), int(info.get("viewport_height", 0)),
		str(info.get("internal_width", NA)), str(info.get("internal_height", NA)),
	])
	lines.append("Build/perfil: %s | Commit origen: %s | Config: %s" % [
		str(info.get("build_profile", ACTIVE_BUILD_PROFILE)),
		str(_static_metadata_cache.get("commit", "se registra al iniciar")),
		str(info.get("optimization_config", "pendiente de calcular")),
	])
	if _experiment_config_applied:
		lines.append("Config experimental activa: V-Sync solicitado=%s | observado=%s | limite FPS=%s" % [
			str(_display_config.get("vsync_requested", NA)),
			str(_display_config.get("vsync_effective", NA)),
			str(_display_config.get("fps_limit_effective", Engine.max_fps)),
		])
	else:
		lines.append("Config normal: V-Sync sin cambios | limite FPS actual=%d" % Engine.max_fps)
	lines.append("Protocolo: calentamiento %.0f s + %d replicas de %.0f s + pausa %.0f s; muestreo cada %.0f s." % [
		warmup_s, replica_count, replica_s, pause_s, sample_interval_s,
	])
	overlay.set_config_text("\n".join(lines))


func _update_config_text_for_phase() -> void:
	_update_overlay_config_text()


func _refresh_results_text(extra_line: String) -> void:
	if overlay == null:
		return
	var lines: PackedStringArray = PackedStringArray()
	if not current_run_id.is_empty():
		lines.append("run_id: %s | condicion: %s" % [current_run_id, selected_condition])
		lines.append("Replicas registradas: %d (validas: %d, invalidas/conservadas: %d)" % [
			summary_rows.size(), _count_valid_replicas(), summary_rows.size() - _count_valid_replicas(),
		])
		var saved_detail: String = str(last_saved_paths.get("detail", ""))
		var saved_summary: String = str(last_saved_paths.get("summary", ""))
		if not saved_detail.is_empty():
			lines.append("Detalle guardado: %s" % saved_detail)
		if not saved_summary.is_empty():
			lines.append("Resumen guardado: %s" % saved_summary)
		if OS.has_feature("web"):
			lines.append("Web: use los botones Descargar para bajar los dos CSV (Blob + JavaScriptBridge).")
	if not extra_line.is_empty():
		lines.append(extra_line)
	overlay.set_results_text("\n".join(lines))


func _results_append_line(extra_line: String) -> void:
	_refresh_results_text(extra_line)


func _format_metric(value: Variant, as_integer: bool) -> String:
	if value is String:
		return str(value)
	if value is int or value is float:
		if as_integer:
			return str(int(round(float(value))))
		return "%.3f" % float(value)
	return NA
