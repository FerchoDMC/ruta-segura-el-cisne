class_name BenchmarkMetadata
extends RefCounted

## Metadatos de entorno, dispositivo, navegador, energia y compilacion para GTA S8.

const BUILD_INFO_PATH := "res://recursos/config/gta_s8_build_info.json"
const NA := "N/A"

const POWER_STATUS_VALUES := [
	"auto", "charging", "discharging", "full", "ac", "unknown",
]
const THERMAL_STATE_VALUES := [
	"no_declarado", "normal", "tibio", "caliente",
]


static func collect_static_metadata() -> Dictionary:
	var platform: String = "web" if OS.has_feature("web") else "native"
	var ua: String = _web_eval_string("navigator.userAgent")
	if ua.is_empty():
		ua = NA
	var browser_info: Dictionary = _detect_browser(ua)
	var device: String = _get_device(platform, ua)
	var build_info: Dictionary = get_build_info()
	var version_info: Dictionary = Engine.get_version_info()
	return {
		"platform": platform,
		"device": device,
		"browser": str(browser_info.get("browser", NA)),
		"browser_version": str(browser_info.get("version", NA)),
		"user_agent": ua,
		"project_version": str(ProjectSettings.get_setting("application/config/version", "unknown")),
		"engine_version": str(version_info.get("string", "unknown")),
		"commit": str(build_info.get("commit", "unknown")),
		"build_branch": str(build_info.get("branch", "unknown")),
		"build_info_profile": str(build_info.get("profile", "unknown")),
		"build_info_file": str(build_info.get("source", "unknown")),
	}


static func get_build_info() -> Dictionary:
	var info := {
		"commit": "unknown",
		"branch": "unknown",
		"profile": "unknown",
		"built_at": "unknown",
		"source": "unknown",
	}
	var env_commit: String = OS.get_environment("GTA_S8_COMMIT")
	if not env_commit.is_empty():
		info["commit"] = env_commit
		info["source"] = "env:GTA_S8_COMMIT"
	var env_branch: String = OS.get_environment("GTA_S8_BRANCH")
	if not env_branch.is_empty():
		info["branch"] = env_branch
	if FileAccess.file_exists(BUILD_INFO_PATH):
		var file := FileAccess.open(BUILD_INFO_PATH, FileAccess.READ)
		if file != null:
			var parsed: Variant = JSON.parse_string(file.get_as_text())
			file.close()
			if parsed is Dictionary:
				var data := parsed as Dictionary
				if not str(data.get("commit", "")).is_empty():
					info["commit"] = str(data.get("commit", ""))
				if not str(data.get("branch", "")).is_empty():
					info["branch"] = str(data.get("branch", ""))
				if not str(data.get("built_at", "")).is_empty():
					info["built_at"] = str(data.get("built_at", ""))
				if not str(data.get("profile", "")).is_empty():
					info["profile"] = str(data.get("profile", ""))
				info["source"] = "json:" + BUILD_INFO_PATH
	if not OS.has_feature("web"):
		var git_commit: String = _git_value(["rev-parse", "HEAD"])
		var git_branch: String = _git_value(["rev-parse", "--abbrev-ref", "HEAD"])
		if not git_commit.is_empty():
			info["commit"] = git_commit
			info["source"] = "git"
		if not git_branch.is_empty():
			info["branch"] = git_branch
	return info


static func _git_value(args: Array) -> String:
	if OS.has_feature("web"):
		return ""
	var output: Array = []
	var command_args: PackedStringArray = PackedStringArray()
	for arg in args:
		command_args.append(str(arg))
	var exit_code: int = OS.execute("git", command_args, output, true)
	if exit_code != 0 or output.is_empty():
		return ""
	return str(output[0]).strip_edges()


static func _get_device(platform: String, _user_agent: String) -> String:
	if platform == "web":
		var ua_platform: String = _web_eval_string("(navigator.userAgentData && navigator.userAgentData.platform) ? navigator.userAgentData.platform : (navigator.platform || 'N/A')")
		var cores: String = _web_eval_string("(typeof navigator.hardwareConcurrency === 'number') ? String(navigator.hardwareConcurrency) : 'N/A'")
		if ua_platform.is_empty():
			ua_platform = NA
		if cores.is_empty():
			cores = NA
		return "%s | cores=%s" % [ua_platform, cores]
	var model: String = OS.get_model_name()
	var processor: String = OS.get_processor_name()
	if model.is_empty() or model == "Unknown":
		model = "Desktop"
	if processor.is_empty():
		processor = "N/A"
	return "%s | %s | %s" % [model, processor, OS.get_name()]


static func _detect_browser(ua: String) -> Dictionary:
	var text: String = ua
	if text.is_empty() or text == NA:
		return {"browser": NA, "version": NA}
	var patterns: Array = [
		["Edge", "Edg/"],
		["Opera", "OPR/"],
		["Firefox", "Firefox/"],
		["Chrome", "Chrome/"],
		["Safari", "Version/"],
	]
	for pair in patterns:
		var index: int = text.find(str(pair[1]))
		if index >= 0:
			var rest: String = text.substr(index + str(pair[1]).length())
			var end_index: int = rest.find(" ")
			var version: String = rest.substr(0, end_index) if end_index >= 0 else rest
			version = version.split(";")[0]
			return {"browser": str(pair[0]), "version": version}
	if text.find("Safari/") >= 0:
		var safari_idx: int = text.find("Safari/")
		return {"browser": "Safari", "version": text.substr(safari_idx + 7).split(" ")[0]}
	return {"browser": "Unknown", "version": NA}


static func _web_eval_string(expression: String) -> String:
	if not OS.has_feature("web"):
		return ""
	if not ClassDB.class_exists("JavaScriptBridge"):
		return ""
	var result: Variant = JavaScriptBridge.eval(expression, true)
	if result == null:
		return ""
	return str(result)


static func start_web_battery_probe() -> void:
	if not OS.has_feature("web"):
		return
	if not ClassDB.class_exists("JavaScriptBridge"):
		return
	var script: String = """
(function () {
	window.__gta_s8_battery_status = 'pending';
	if (!navigator.getBattery) {
		window.__gta_s8_battery_status = 'N/A';
		return true;
	}
	navigator.getBattery().then(function (battery) {
		function update() {
			if (battery.charging) {
				window.__gta_s8_battery_status = (battery.level >= 0.999) ? 'full' : 'charging';
			} else {
				window.__gta_s8_battery_status = 'discharging';
			}
		}
		update();
		battery.addEventListener('chargingchange', update);
		battery.addEventListener('levelchange', update);
	}).catch(function () {
		window.__gta_s8_battery_status = 'N/A';
	});
	return true;
})();
"""
	JavaScriptBridge.eval(script, true)


static func poll_web_battery_status() -> String:
	if not OS.has_feature("web"):
		return ""
	if not ClassDB.class_exists("JavaScriptBridge"):
		return ""
	var result: Variant = JavaScriptBridge.eval(
		"(typeof window.__gta_s8_battery_status === 'string' && window.__gta_s8_battery_status !== 'pending') ? window.__gta_s8_battery_status : 'N/A'",
		true
	)
	if result == null:
		return ""
	return str(result)


static func detect_power_status(web_battery_status: String = "") -> String:
	if OS.has_feature("web"):
		if not web_battery_status.is_empty() and web_battery_status != "pending":
			return web_battery_status
		return NA
	# En nativo Godot 4.8 no expone un monitor de bateria portable; se deja N/A
	# salvo que el usuario lo declare manualmente en el panel experimental.
	if OS.has_method("get_power_state"):
		var state: Variant = OS.call("get_power_state")
		match int(state):
			1:
				return "discharging"
			2:
				return "ac"
			3:
				return "charging"
			4:
				return "full"
		return NA
	return NA


static func resolve_power_status(manual_choice: String, web_battery_status: String = "") -> String:
	var choice: String = manual_choice.strip_edges().to_lower()
	if choice.is_empty() or choice == "auto":
		return detect_power_status(web_battery_status)
	if choice in POWER_STATUS_VALUES:
		return choice
	return choice


static func vsync_mode_name(mode: int) -> String:
	if not DisplayServer.has_method("window_get_vsync_mode"):
		return NA
	match mode:
		DisplayServer.VSYNC_DISABLED:
			return "disabled"
		DisplayServer.VSYNC_ENABLED:
			return "enabled"
		DisplayServer.VSYNC_ADAPTIVE:
			return "adaptive"
		DisplayServer.VSYNC_MAILBOX:
			return "mailbox"
		_:
			return "unknown_%d" % mode
