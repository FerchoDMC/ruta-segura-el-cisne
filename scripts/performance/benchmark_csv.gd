class_name BenchmarkCsv
extends RefCounted

## Serializacion CSV y exportacion de archivos del benchmark GTA S8.
## No realiza escrituras durante el muestreo: solo al finalizar una ejecucion
## o cuando el usuario solicita una descarga.

const SHARED_META_COLUMNS := [
	"run_id", "timestamp", "platform", "device", "browser", "browser_version",
	"condition", "replica", "attempt", "valid", "invalid_reason",
	"render_scale", "render_scale_requested", "render_scale_effective", "render_method",
	"viewport_width", "viewport_height", "internal_width", "internal_height",
	"pixel_reduction_verified", "scenario", "scenario_name", "project_version",
	"engine_version", "commit", "build_branch", "build_profile", "optimization_config",
	"vegetation_render_mode", "scene_multimesh_batches", "scene_multimesh_instances",
	"scene_logical_meshes", "shadow_casting_meshes", "shadow_disabled_meshes",
	"shadow_casting_batches", "shadow_disabled_batches", "directional_light_shadow_enabled",
	"vsync_requested", "vsync_effective",
	"fps_limit", "fps_limit_requested", "fps_limit_effective", "charger_status",
	"thermal_state", "camera_pos_x", "camera_pos_y", "camera_pos_z", "camera_rot_x",
	"camera_rot_y", "camera_rot_z", "camera_fov", "warmup_s", "pause_s", "user_agent",
	"pair_key", "object_test_target", "object_test_hidden_props",
	"object_test_hidden_meshes", "source",
]

const DETAIL_COLUMNS := [
	"run_id", "timestamp", "platform", "device", "browser", "browser_version",
	"condition", "replica", "attempt", "valid", "invalid_reason", "sample_index",
	"elapsed_s", "fps", "frame_ms", "process_ms", "physics_ms", "draw_calls",
	"primitives", "rendered_objects", "memory_mb", "render_scale",
	"render_scale_requested", "render_scale_effective", "render_method",
	"viewport_width", "viewport_height", "internal_width", "internal_height",
	"pixel_reduction_verified", "scenario", "scenario_name", "project_version",
	"engine_version", "commit", "build_branch", "build_profile", "optimization_config",
	"vegetation_render_mode", "scene_multimesh_batches", "scene_multimesh_instances",
	"scene_logical_meshes", "shadow_casting_meshes", "shadow_disabled_meshes",
	"shadow_casting_batches", "shadow_disabled_batches", "directional_light_shadow_enabled",
	"vsync_requested", "vsync_effective",
	"fps_limit", "fps_limit_requested", "fps_limit_effective", "charger_status",
	"thermal_state", "camera_pos_x", "camera_pos_y", "camera_pos_z", "camera_rot_x",
	"camera_rot_y", "camera_rot_z", "camera_fov", "warmup_s", "pause_s", "user_agent",
	"pair_key", "object_test_target", "object_test_hidden_props",
	"object_test_hidden_meshes", "source",
]

const SUMMARY_COLUMNS := [
	"run_id", "timestamp", "platform", "device", "browser", "browser_version",
	"condition", "replica", "attempt", "valid", "invalid_reason", "elapsed_s",
	"fps", "frame_ms", "frame_ms_min", "frame_ms_max", "frame_ms_p95",
	"total_frames", "valid_samples", "max_frame_gap_ms", "process_ms", "physics_ms",
	"draw_calls", "primitives", "rendered_objects", "memory_mb", "render_scale",
	"render_scale_requested", "render_scale_effective", "render_method",
	"viewport_width", "viewport_height", "internal_width", "internal_height",
	"pixel_reduction_verified", "scenario", "scenario_name", "project_version",
	"engine_version", "commit", "build_branch", "build_profile", "optimization_config",
	"vegetation_render_mode", "scene_multimesh_batches", "scene_multimesh_instances",
	"scene_logical_meshes", "shadow_casting_meshes", "shadow_disabled_meshes",
	"shadow_casting_batches", "shadow_disabled_batches", "directional_light_shadow_enabled",
	"vsync_requested", "vsync_effective",
	"fps_limit", "fps_limit_requested", "fps_limit_effective", "charger_status",
	"thermal_state", "camera_pos_x", "camera_pos_y", "camera_pos_z", "camera_rot_x",
	"camera_rot_y", "camera_rot_z", "camera_fov", "warmup_s", "pause_s", "user_agent",
	"pair_key", "object_test_target", "object_test_hidden_props",
	"object_test_hidden_meshes", "source",
]


static func build_csv(rows: Array[Dictionary], columns: Array) -> String:
	var lines: PackedStringArray = PackedStringArray()
	lines.append(_join_row(columns))
	for row in rows:
		var fields: PackedStringArray = PackedStringArray()
		for column in columns:
			fields.append(_escape(row.get(column, "")))
		lines.append(",".join(fields))
	return "\n".join(lines) + "\n"


static func _join_row(columns: Array) -> String:
	var header: PackedStringArray = PackedStringArray()
	for column in columns:
		header.append(_escape(column))
	return ",".join(header)


static func _escape(value: Variant) -> String:
	var text: String = ""
	if value == null:
		text = ""
	elif value is float:
		text = _format_float(value as float)
	else:
		text = str(value)
	if text.contains(",") or text.contains("\"") or text.contains("\n") or text.contains("\r"):
		return "\"" + text.replace("\"", "\"\"") + "\""
	return text


static func _format_float(value: float) -> String:
	if is_nan(value) or is_inf(value):
		return "N/A"
	var text: String = String.num(value, 6)
	if text.contains("."):
		text = text.rstrip("0").rstrip(".")
	return text


static func save_local(directory: String, filename: String, content: String) -> String:
	var dir_path: String = directory.rstrip("/\\")
	var absolute_dir: String = dir_path
	if dir_path.begins_with("user://") or dir_path.begins_with("res://"):
		absolute_dir = ProjectSettings.globalize_path(dir_path)
	var err: Error = DirAccess.make_dir_recursive_absolute(absolute_dir)
	if err != OK and err != ERR_ALREADY_EXISTS:
		return ""
	var path: String = absolute_dir.path_join(filename)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(content)
	file.close()
	return path


static func download_web(filename: String, content: String) -> bool:
	if not OS.has_feature("web"):
		return false
	if not ClassDB.class_exists("JavaScriptBridge"):
		return false
	var safe_name: String = JSON.stringify(filename)
	var safe_content: String = JSON.stringify(content)
	var script: String = """
(function () {
	try {
		var blob = new Blob([%s], { type: 'text/csv;charset=utf-8' });
		var url = URL.createObjectURL(blob);
		var a = document.createElement('a');
		a.href = url;
		a.download = %s;
		a.style.display = 'none';
		document.body.appendChild(a);
		a.click();
		setTimeout(function () {
			if (a.parentNode) { a.parentNode.removeChild(a); }
			URL.revokeObjectURL(url);
		}, 2000);
		return true;
	} catch (err) {
		return false;
	}
})();
""" % [safe_content, safe_name]
	var result: Variant = JavaScriptBridge.eval(script, true)
	return bool(result) if result != null else false
