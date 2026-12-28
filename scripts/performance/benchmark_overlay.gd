class_name BenchmarkOverlay
extends CanvasLayer

## HUD experimental del benchmark GTA S8. Construye su interfaz por codigo para
## no alterar el HUD de juego y ofrece botones tactiles equivalentes a F8/F9/F10.

signal toggle_requested
signal start_requested
signal cancel_requested
signal condition_selected(index: int)
signal thermal_selected(index: int)
signal power_selected(index: int)
signal download_detail_requested
signal download_summary_requested

const THERMAL_LABELS := [
	"No declarado", "Normal", "Tibio", "Caliente",
]
const THERMAL_VALUES := [
	"no_declarado", "normal", "tibio", "caliente",
]
const POWER_LABELS := [
	"Auto / N/A", "Cargando", "Bateria (descargando)", "Bateria llena",
	"Alimentacion externa", "Desconocido",
]
const POWER_VALUES := [
	"auto", "charging", "discharging", "full", "ac", "unknown",
]
const PHASE_IDLE := "idle"
const PHASE_LOADING := "loading"
const PHASE_READY := "ready"
const PHASE_WARMUP := "warmup"
const PHASE_PAUSE := "pause"
const PHASE_REPLICA := "replica"
const PHASE_INTERRUPTED := "interrupted"
const PHASE_FINISHED := "finished"
const PHASE_CANCELLED := "cancelled"

var root_control: Control
var toggle_button: Button
var panel: PanelContainer
var scroll: ScrollContainer
var content: VBoxContainer
var title_label: Label
var state_label: Label
var condition_option: OptionButton
var thermal_option: OptionButton
var power_option: OptionButton
var config_label: Label
var phase_label: Label
var replica_label: Label
var time_label: Label
var progress_bar: ProgressBar
var monitor_label: Label
var results_label: Label
var start_button: Button
var cancel_button: Button
var detail_button: Button
var summary_button: Button

var _current_phase: String = PHASE_IDLE
var _condition_count: int = 0


func _ready() -> void:
	layer = 20
	_build_ui()
	show_collapsed()


func _build_ui() -> void:
	root_control = Control.new()
	root_control.name = "BenchmarkRoot"
	root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root_control)

	toggle_button = Button.new()
	toggle_button.name = "BtnBenchmarkToggle"
	toggle_button.anchor_left = 1.0
	toggle_button.anchor_right = 1.0
	toggle_button.offset_left = -282.0
	toggle_button.offset_top = 12.0
	toggle_button.offset_right = -12.0
	toggle_button.offset_bottom = 56.0
	toggle_button.text = "Benchmark GTA S8 [F8]"
	toggle_button.focus_mode = Control.FOCUS_NONE
	toggle_button.pressed.connect(func(): toggle_requested.emit())
	root_control.add_child(toggle_button)

	panel = PanelContainer.new()
	panel.name = "PanelBenchmark"
	panel.anchor_left = 1.0
	panel.anchor_top = 0.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -632.0
	panel.offset_top = 66.0
	panel.offset_right = -12.0
	panel.offset_bottom = -8.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.025, 0.055, 0.085, 0.96)
	panel_style.border_color = Color(0.35, 0.62, 0.82, 0.9)
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(8)
	panel_style.content_margin_left = 10.0
	panel_style.content_margin_top = 8.0
	panel_style.content_margin_right = 10.0
	panel_style.content_margin_bottom = 8.0
	panel.add_theme_stylebox_override("panel", panel_style)
	root_control.add_child(panel)

	scroll = ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	panel.add_child(scroll)

	content = VBoxContainer.new()
	content.name = "Content"
	content.custom_minimum_size = Vector2(566.0, 0.0)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content.add_theme_constant_override("separation", 4)
	scroll.add_child(content)

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.text = "GTA S8 - Benchmark experimental (e02)"
	title_label.add_theme_font_size_override("font_size", 18)
	title_label.add_theme_color_override("font_color", Color(0.98, 0.9, 0.55, 1.0))
	content.add_child(title_label)

	state_label = Label.new()
	state_label.name = "StateLabel"
	state_label.text = "Modo normal. Pulsa F8 o el boton para abrir el benchmark."
	state_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	state_label.add_theme_font_size_override("font_size", 12)
	content.add_child(state_label)

	content.add_child(_make_row_label("Condicion:"))
	condition_option = OptionButton.new()
	condition_option.name = "ConditionOption"
	condition_option.custom_minimum_size = Vector2(0.0, 36.0)
	condition_option.focus_mode = Control.FOCUS_NONE
	condition_option.item_selected.connect(func(index: int): condition_selected.emit(index))
	content.add_child(condition_option)

	var metadata_row := HBoxContainer.new()
	metadata_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	metadata_row.add_theme_constant_override("separation", 6)
	content.add_child(metadata_row)

	var thermal_box := VBoxContainer.new()
	thermal_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	thermal_box.add_child(_make_small_label("Estado termico declarado:"))
	thermal_option = OptionButton.new()
	thermal_option.name = "ThermalOption"
	thermal_option.custom_minimum_size = Vector2(0.0, 34.0)
	thermal_option.focus_mode = Control.FOCUS_NONE
	for label_text in THERMAL_LABELS:
		thermal_option.add_item(label_text)
	thermal_option.select(0)
	thermal_option.item_selected.connect(func(index: int): thermal_selected.emit(index))
	thermal_box.add_child(thermal_option)
	metadata_row.add_child(thermal_box)

	var power_box := VBoxContainer.new()
	power_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	power_box.add_child(_make_small_label("Alimentacion electrica:"))
	power_option = OptionButton.new()
	power_option.name = "PowerOption"
	power_option.custom_minimum_size = Vector2(0.0, 34.0)
	power_option.focus_mode = Control.FOCUS_NONE
	for label_text in POWER_LABELS:
		power_option.add_item(label_text)
	power_option.select(0)
	power_option.item_selected.connect(func(index: int): power_selected.emit(index))
	power_box.add_child(power_option)
	metadata_row.add_child(power_box)

	config_label = Label.new()
	config_label.name = "ConfigLabel"
	config_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	config_label.add_theme_font_size_override("font_size", 11)
	config_label.add_theme_color_override("font_color", Color(0.72, 0.86, 0.96, 1.0))
	content.add_child(config_label)

	phase_label = Label.new()
	phase_label.name = "PhaseLabel"
	phase_label.text = "Fase: en espera"
	phase_label.add_theme_font_size_override("font_size", 14)
	phase_label.add_theme_color_override("font_color", Color(0.98, 0.9, 0.55, 1.0))
	content.add_child(phase_label)

	replica_label = Label.new()
	replica_label.name = "ReplicaLabel"
	replica_label.text = ""
	replica_label.add_theme_font_size_override("font_size", 12)
	content.add_child(replica_label)

	time_label = Label.new()
	time_label.name = "TimeLabel"
	time_label.text = ""
	time_label.add_theme_font_size_override("font_size", 12)
	content.add_child(time_label)

	progress_bar = ProgressBar.new()
	progress_bar.name = "ProgressBar"
	progress_bar.custom_minimum_size = Vector2(0.0, 14.0)
	progress_bar.min_value = 0.0
	progress_bar.max_value = 1.0
	progress_bar.step = 0.001
	progress_bar.show_percentage = false
	content.add_child(progress_bar)

	monitor_label = Label.new()
	monitor_label.name = "MonitorLabel"
	monitor_label.text = "Monitor: en espera"
	monitor_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	monitor_label.add_theme_font_size_override("font_size", 12)
	monitor_label.add_theme_color_override("font_color", Color(0.86, 0.96, 0.9, 1.0))
	content.add_child(monitor_label)

	results_label = Label.new()
	results_label.name = "ResultsLabel"
	results_label.text = ""
	results_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	results_label.add_theme_font_size_override("font_size", 11)
	results_label.add_theme_color_override("font_color", Color(0.98, 0.84, 0.58, 1.0))
	content.add_child(results_label)

	var actions_row := HBoxContainer.new()
	actions_row.add_theme_constant_override("separation", 8)
	content.add_child(actions_row)

	start_button = Button.new()
	start_button.name = "BtnIniciarBenchmark"
	start_button.text = "Iniciar benchmark [F9]"
	start_button.custom_minimum_size = Vector2(0.0, 42.0)
	start_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_button.focus_mode = Control.FOCUS_NONE
	start_button.pressed.connect(func(): start_requested.emit())
	actions_row.add_child(start_button)

	cancel_button = Button.new()
	cancel_button.name = "BtnCancelarBenchmark"
	cancel_button.text = "Cancelar [F10]"
	cancel_button.custom_minimum_size = Vector2(0.0, 42.0)
	cancel_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel_button.focus_mode = Control.FOCUS_NONE
	cancel_button.pressed.connect(func(): cancel_requested.emit())
	actions_row.add_child(cancel_button)

	var download_row := HBoxContainer.new()
	download_row.add_theme_constant_override("separation", 8)
	content.add_child(download_row)

	detail_button = Button.new()
	detail_button.name = "BtnDescargarDetalle"
	detail_button.text = "Descargar detalle CSV"
	detail_button.custom_minimum_size = Vector2(0.0, 40.0)
	detail_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_button.focus_mode = Control.FOCUS_NONE
	detail_button.disabled = true
	detail_button.pressed.connect(func(): download_detail_requested.emit())
	download_row.add_child(detail_button)

	summary_button = Button.new()
	summary_button.name = "BtnDescargarResumen"
	summary_button.text = "Descargar resumen CSV"
	summary_button.custom_minimum_size = Vector2(0.0, 40.0)
	summary_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	summary_button.focus_mode = Control.FOCUS_NONE
	summary_button.disabled = true
	summary_button.pressed.connect(func(): download_summary_requested.emit())
	download_row.add_child(summary_button)


func _make_row_label(text_value: String) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", 12)
	return label


func _make_small_label(text_value: String) -> Label:
	var label := Label.new()
	label.text = text_value
	label.add_theme_font_size_override("font_size", 11)
	return label


func set_conditions(
	names: PackedStringArray,
	reserved: Dictionary,
	selected_index: int,
	unavailable: Dictionary = {}
) -> void:
	_condition_count = names.size()
	condition_option.clear()
	for index in range(names.size()):
		var name_text: String = names[index]
		var suffix: String = ""
		var disabled: bool = false
		if unavailable.has(name_text):
			suffix = " (no disponible en este build)"
			disabled = true
		elif bool(reserved.get(name_text, false)):
			suffix = " (reservada, sin optimizacion)"
			disabled = true
		condition_option.add_item(name_text + suffix)
		if disabled:
			condition_option.set_item_disabled(index, true)
	if _condition_count > 0:
		condition_option.select(clampi(selected_index, 0, _condition_count - 1))


func set_selected_condition(index: int) -> void:
	if index >= 0 and index < _condition_count:
		condition_option.select(index)


func set_auto_power_status(status: String) -> void:
	if power_option == null:
		return
	var shown: String = status if not status.is_empty() else "N/A"
	power_option.set_item_text(0, "Auto / N/A (detectado: %s)" % shown)


func selected_thermal_index() -> int:
	return thermal_option.selected


func selected_power_index() -> int:
	return power_option.selected


func selected_thermal_value() -> String:
	var index: int = clampi(thermal_option.selected, 0, THERMAL_VALUES.size() - 1)
	return THERMAL_VALUES[index]


func selected_power_value() -> String:
	var index: int = clampi(power_option.selected, 0, POWER_VALUES.size() - 1)
	return POWER_VALUES[index]


func set_state_text(text_value: String) -> void:
	state_label.text = text_value


func set_config_text(text_value: String) -> void:
	config_label.text = text_value


func set_phase(phase: String) -> void:
	_current_phase = phase
	if phase == PHASE_IDLE:
		panel.visible = false
		toggle_button.visible = true
		toggle_button.disabled = false
		return
	panel.visible = true
	toggle_button.visible = false
	progress_bar.visible = phase != PHASE_READY and phase != PHASE_IDLE


func set_progress(phase_text: String, replica_text: String, time_text: String, ratio: float) -> void:
	phase_label.text = phase_text
	replica_label.text = replica_text
	time_label.text = time_text
	progress_bar.value = clampf(ratio, 0.0, 1.0)


func set_monitor_text(text_value: String) -> void:
	monitor_label.text = text_value


func set_results_text(text_value: String) -> void:
	results_label.text = text_value


func set_controls_for_phase(phase: String, can_start: bool, has_results: bool) -> void:
	_current_phase = phase
	var editable: bool = phase == PHASE_READY
	condition_option.disabled = not editable
	thermal_option.disabled = not editable and phase != PHASE_LOADING and phase != PHASE_INTERRUPTED
	power_option.disabled = not editable and phase != PHASE_LOADING and phase != PHASE_INTERRUPTED
	start_button.visible = phase != PHASE_FINISHED and phase != PHASE_CANCELLED
	start_button.disabled = not can_start
	start_button.text = "Reintentar replica [F9]" if phase == PHASE_INTERRUPTED else "Iniciar benchmark [F9]"
	cancel_button.text = "Cerrar [F10]" if phase == PHASE_FINISHED or phase == PHASE_CANCELLED else "Cancelar [F10]"
	detail_button.disabled = not has_results
	summary_button.disabled = not has_results
	progress_bar.visible = phase == PHASE_WARMUP or phase == PHASE_PAUSE or phase == PHASE_REPLICA


func show_collapsed() -> void:
	_current_phase = PHASE_IDLE
	panel.visible = false
	toggle_button.visible = true
	toggle_button.disabled = false


func show_expanded() -> void:
	panel.visible = true
	toggle_button.visible = false


func get_phase() -> String:
	return _current_phase
