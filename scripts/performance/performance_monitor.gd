class_name PerformanceMonitor
extends Node

## Monitor reutilizable de metricas de rendimiento para GTA S8.
## Distingue explicitamente el tiempo real de fotograma (reloj monotonico de alta
## resolucion) de TIME_PROCESS y TIME_PHYSICS_PROCESS de Godot.
## Acumula en memoria y solo entrega muestras al controlador; no escribe a disco.

const NA := "N/A"
const METRIC_KEYS: Array[String] = [
	"draw_calls", "primitives", "rendered_objects", "process_ms", "physics_ms", "memory_mb",
]
const RENDER_KEYS: Array[String] = ["draw_calls", "primitives", "rendered_objects"]

var sample_interval_s: float = 1.0
var interruption_gap_ms: float = 2000.0

# Ventana de visualizacion en vivo (no forma parte de las muestras de replica).
var _live_active: bool = false
var _live_window_start_usec: int = 0
var _live_last_usec: int = 0
var _live_window_frames: int = 0
var _live_window_frame_ms: float = 0.0
var _live_fps: float = 0.0
var _live_frame_ms: float = 0.0

# Replica en curso.
var _replica_active: bool = false
var _replica_start_usec: int = 0
var _last_frame_usec: int = 0
var _window_start_usec: int = 0
var _window_frames: int = 0
var _window_frame_ms: float = 0.0
var _total_frames: int = 0
var _total_frame_ms: float = 0.0
var _frame_durations_ms: PackedFloat64Array = PackedFloat64Array()
var _samples: Array[Dictionary] = []
var _max_frame_gap_ms: float = 0.0
var _gap_exceeded: bool = false

# Sondeo de disponibilidad durante el calentamiento.
var _probe_active: bool = false
var _probe_max: Dictionary = {}
var _availability: Dictionary = {}
var _metrics_finalized: bool = false


func _init() -> void:
	for key in METRIC_KEYS:
		_probe_max[key] = 0.0
		_availability[key] = false


func _ready() -> void:
	# El controlador llama a tick_live()/record_frame() una vez por fotograma para
	# mantener una unica fuente de verdad y una sobrecarga minima e identica.
	set_process(false)


func is_replica_active() -> bool:
	return _replica_active


func is_live_active() -> bool:
	return _live_active


func reset_availability() -> void:
	for key in METRIC_KEYS:
		_availability[key] = false
		_probe_max[key] = 0.0
	_metrics_finalized = false
	_probe_active = false


func begin_probe() -> void:
	_probe_active = true
	_metrics_finalized = false
	for key in METRIC_KEYS:
		_probe_max[key] = 0.0
		_availability[key] = false


func capture_probe() -> void:
	if not _probe_active:
		return
	var values := _read_all_metrics()
	for key in METRIC_KEYS:
		var value: float = float(values.get(key, 0.0))
		if value > float(_probe_max[key]):
			_probe_max[key] = value


func finalize_probe() -> Dictionary:
	_probe_active = false
	_metrics_finalized = true
	var is_headless: bool = DisplayServer.get_name() == "headless"
	for key in METRIC_KEYS:
		var observed: bool = float(_probe_max.get(key, 0.0)) > 0.0
		if key in RENDER_KEYS and is_headless:
			observed = false
		# Si un contador permanece en 0 durante todo el calentamiento se registra
		# N/A en lugar de interpretar el cero como coste nulo.
		_availability[key] = observed
	return get_metric_availability()


func get_metric_availability() -> Dictionary:
	return _availability.duplicate(true)


func get_probe_max() -> Dictionary:
	return _probe_max.duplicate(true)


func begin_live(now_usec: int = -1) -> void:
	var now: int = Time.get_ticks_usec() if now_usec < 0 else now_usec
	_live_active = true
	_live_window_start_usec = now
	_live_last_usec = now
	_live_window_frames = 0
	_live_window_frame_ms = 0.0
	_live_fps = 0.0
	_live_frame_ms = 0.0


func end_live() -> void:
	_live_active = false


func tick_live(now_usec: int = -1) -> void:
	if not _live_active:
		return
	var now: int = Time.get_ticks_usec() if now_usec < 0 else now_usec
	var frame_ms: float = maxf(float(now - _live_last_usec) / 1000.0, 0.0)
	_live_last_usec = now
	_live_window_frames += 1
	_live_window_frame_ms += frame_ms
	var elapsed_s: float = float(now - _live_window_start_usec) / 1000000.0
	if elapsed_s >= 0.5:
		_live_fps = float(_live_window_frames) / elapsed_s
		_live_frame_ms = _live_window_frame_ms / float(_live_window_frames)
		_live_window_start_usec = now
		_live_window_frames = 0
		_live_window_frame_ms = 0.0


func start_replica(now_usec: int = -1) -> void:
	var now: int = Time.get_ticks_usec() if now_usec < 0 else now_usec
	_replica_active = true
	_replica_start_usec = now
	_last_frame_usec = now
	_window_start_usec = now
	_window_frames = 0
	_window_frame_ms = 0.0
	_total_frames = 0
	_total_frame_ms = 0.0
	_frame_durations_ms = PackedFloat64Array()
	_samples = []
	_max_frame_gap_ms = 0.0
	_gap_exceeded = false


func record_frame(now_usec: int = -1) -> void:
	if not _replica_active:
		return
	var now: int = Time.get_ticks_usec() if now_usec < 0 else now_usec
	var frame_ms: float = maxf(float(now - _last_frame_usec) / 1000.0, 0.0)
	_last_frame_usec = now
	if frame_ms > _max_frame_gap_ms:
		_max_frame_gap_ms = frame_ms
	if frame_ms > interruption_gap_ms:
		_gap_exceeded = true

	_total_frames += 1
	_total_frame_ms += frame_ms
	_frame_durations_ms.append(frame_ms)
	_window_frames += 1
	_window_frame_ms += frame_ms

	var sample_elapsed_s: float = float(now - _window_start_usec) / 1000000.0
	if sample_elapsed_s >= sample_interval_s:
		_emit_sample(now, sample_elapsed_s)


func stop_replica(now_usec: int = -1) -> Dictionary:
	if not _replica_active:
		return {}
	var now: int = Time.get_ticks_usec() if now_usec < 0 else now_usec
	var elapsed_s: float = maxf(float(now - _replica_start_usec) / 1000000.0, 0.000001)
	if _window_frames > 0:
		var window_elapsed_s: float = maxf(float(now - _window_start_usec) / 1000000.0, 0.000001)
		_emit_sample(now, window_elapsed_s, elapsed_s)

	var sorted_frames: PackedFloat64Array = _frame_durations_ms.duplicate()
	sorted_frames.sort()
	var count: int = sorted_frames.size()
	var frame_ms_mean: float = _total_frame_ms / float(_total_frames) if _total_frames > 0 else 0.0
	var frame_ms_min: float = sorted_frames[0] if count > 0 else 0.0
	var frame_ms_max: float = sorted_frames[count - 1] if count > 0 else 0.0
	var frame_ms_p95: float = _percentile_nearest_rank(sorted_frames, 0.95)
	var fps_effective: float = float(_total_frames) / elapsed_s

	var summary := {
		"elapsed_s": snappedf(elapsed_s, 0.000001),
		"replica_elapsed_s": snappedf(elapsed_s, 0.000001),
		"total_frames": _total_frames,
		"fps": snappedf(fps_effective, 0.001),
		"frame_ms": snappedf(frame_ms_mean, 0.0001),
		"frame_ms_mean": snappedf(frame_ms_mean, 0.0001),
		"frame_ms_min": snappedf(frame_ms_min, 0.0001),
		"frame_ms_max": snappedf(frame_ms_max, 0.0001),
		"frame_ms_p95": snappedf(frame_ms_p95, 0.0001),
		"max_frame_gap_ms": snappedf(_max_frame_gap_ms, 0.0001),
		"frame_gap_exceeded": _gap_exceeded,
		"valid_samples": _samples.size(),
		"samples": _samples.duplicate(true),
	}
	_replica_active = false
	return summary


func get_live_metrics() -> Dictionary:
	var raw := _read_all_metrics()
	var is_headless: bool = DisplayServer.get_name() == "headless"
	var availability := _availability.duplicate(true)
	if not _metrics_finalized:
		for key in METRIC_KEYS:
			var available: bool = float(raw.get(key, 0.0)) > 0.0
			if key in RENDER_KEYS and is_headless:
				available = false
			availability[key] = available
	return {
		"fps": _live_fps if _live_active else 0.0,
		"frame_ms": _live_frame_ms if _live_active else 0.0,
		"process_ms": _format_or_na("process_ms", raw, availability, false),
		"physics_ms": _format_or_na("physics_ms", raw, availability, false),
		"draw_calls": _format_or_na("draw_calls", raw, availability, true),
		"primitives": _format_or_na("primitives", raw, availability, true),
		"rendered_objects": _format_or_na("rendered_objects", raw, availability, true),
		"memory_mb": _format_or_na("memory_mb", raw, availability, false),
		"availability": availability,
	}


func _format_or_na(key: String, raw: Dictionary, availability: Dictionary, as_integer: bool) -> Variant:
	if not bool(availability.get(key, false)):
		return NA
	var value: float = float(raw.get(key, 0.0))
	if as_integer:
		return int(round(value))
	return snappedf(value, 0.001)


func _emit_sample(now_usec: int, window_elapsed_s: float, replica_elapsed_s: float = -1.0) -> void:
	var fps_sample: float = float(_window_frames) / maxf(window_elapsed_s, 0.000001)
	var frame_ms_sample: float = _window_frame_ms / float(_window_frames) if _window_frames > 0 else 0.0
	var total_elapsed_s: float = float(now_usec - _replica_start_usec) / 1000000.0
	var raw := _read_all_metrics()
	var sample := {
		"sample_index": _samples.size() + 1,
		"elapsed_s": snappedf(replica_elapsed_s if replica_elapsed_s >= 0.0 else total_elapsed_s, 0.001),
		"sample_elapsed_s": snappedf(window_elapsed_s, 0.001),
		"sample_frames": _window_frames,
		"fps": snappedf(fps_sample, 0.001),
		"frame_ms": snappedf(frame_ms_sample, 0.0001),
		"process_ms": _format_or_na("process_ms", raw, _availability, false),
		"physics_ms": _format_or_na("physics_ms", raw, _availability, false),
		"draw_calls": _format_or_na("draw_calls", raw, _availability, true),
		"primitives": _format_or_na("primitives", raw, _availability, true),
		"rendered_objects": _format_or_na("rendered_objects", raw, _availability, true),
		"memory_mb": _format_or_na("memory_mb", raw, _availability, false),
	}
	_samples.append(sample)
	_window_start_usec = now_usec
	_window_frames = 0
	_window_frame_ms = 0.0


func _read_all_metrics() -> Dictionary:
	return {
		"process_ms": snappedf(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0, 0.0001),
		"physics_ms": snappedf(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0, 0.0001),
		"draw_calls": float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"primitives": float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"rendered_objects": float(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"memory_mb": snappedf(float(Performance.get_monitor(Performance.MEMORY_STATIC)) / 1048576.0, 0.001),
	}


func _percentile_nearest_rank(sorted_values: PackedFloat64Array, percentile: float) -> float:
	var count: int = sorted_values.size()
	if count <= 0:
		return 0.0
	var rank: int = int(ceil(percentile * float(count)))
	rank = clampi(rank, 1, count)
	return sorted_values[rank - 1]


func reset_availability_for_tests(availability: Dictionary) -> void:
	_metrics_finalized = true
	for key in METRIC_KEYS:
		_availability[key] = bool(availability.get(key, false))
		if bool(availability.get(key, false)):
			_probe_max[key] = 1.0
