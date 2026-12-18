class_name RouteRepository
extends RefCounted

## Repositorio de solo lectura para los JSON geoespaciales y la configuracion de eventos.

const ROUTE_PATH := "res://geodata/processed/route.json"
const WAYPOINTS_PATH := "res://geodata/processed/waypoints.json"
const ELEVATION_PATH := "res://geodata/processed/elevation_profile.json"
const SEGMENTS_PATH := "res://geodata/processed/segments.json"
const SCENARIOS_PATH := "res://geodata/processed/scenarios.json"
const EVENTS_PATH := "res://geodata/config/events.json"

var route_data: Dictionary = {}
var waypoints_data: Dictionary = {}
var elevation_data: Dictionary = {}
var segments_data: Dictionary = {}
var scenarios_data: Dictionary = {}
var events_config: Dictionary = {}

var _loaded: bool = false


func load_all() -> bool:
	route_data = _read_json(ROUTE_PATH)
	waypoints_data = _read_json(WAYPOINTS_PATH)
	elevation_data = _read_json(ELEVATION_PATH)
	segments_data = _read_json(SEGMENTS_PATH)
	scenarios_data = _read_json(SCENARIOS_PATH)
	events_config = _read_json(EVENTS_PATH)

	_loaded = (
		not route_data.is_empty()
		and not waypoints_data.is_empty()
		and not elevation_data.is_empty()
		and not segments_data.is_empty()
		and not scenarios_data.is_empty()
		and not events_config.is_empty()
	)
	return _loaded


func is_loaded() -> bool:
	return _loaded


func get_scenario(scenario_id: String) -> Dictionary:
	for sc in scenarios_data.get("scenarios", []):
		if sc.get("id", "") == scenario_id:
			return sc
	return {}


func get_link(link_id: String) -> Dictionary:
	for lnk in scenarios_data.get("links", []):
		if lnk.get("link_id", "") == link_id:
			return lnk
	return {}


func get_route_points() -> Array:
	return route_data.get("points", [])


func sample_elevation_at_distance(dist_m: float) -> Dictionary:
	var samples: Array = elevation_data.get("samples", [])
	if samples.is_empty():
		return {"ele_smooth_m": 0.0, "slope_pct": 0.0}
	if dist_m <= float(samples[0].get("dist_m", 0.0)):
		return samples[0]
	if dist_m >= float(samples[-1].get("dist_m", 0.0)):
		return samples[-1]

	var lo: int = 0
	var hi: int = samples.size() - 1
	while lo + 1 < hi:
		var mid: int = (lo + hi) >> 1
		if float(samples[mid].get("dist_m", 0.0)) <= dist_m:
			lo = mid
		else:
			hi = mid

	var a: Dictionary = samples[lo]
	var b: Dictionary = samples[hi]
	var da: float = float(a.get("dist_m", 0.0))
	var db: float = float(b.get("dist_m", 0.0))
	var t: float = clampf((dist_m - da) / maxf(0.001, db - da), 0.0, 1.0)
	return {
		"ele_smooth_m": lerpf(float(a.get("ele_smooth_m", 0.0)), float(b.get("ele_smooth_m", 0.0)), t),
		"slope_pct": lerpf(float(a.get("slope_pct", 0.0)), float(b.get("slope_pct", 0.0)), t),
	}


func get_local_relief_disclaimer() -> String:
	return "Relieve lateral procedural provisional basado en perfil longitudinal GPX (sin DEM)."


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("RouteRepository: no existe archivo %s" % path)
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("RouteRepository: JSON invalido en %s" % path)
		return {}
	return parsed
