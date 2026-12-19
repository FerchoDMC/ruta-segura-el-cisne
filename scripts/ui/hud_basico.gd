class_name HudBasico
extends CanvasLayer

## HUD 2D para Modo Ventana (PC/Movil), estado de simulacion, FPS y controles tactiles.

signal enter_vr_pressed
signal touch_move_changed(vec: Vector2)
signal touch_interact_pressed
signal touch_teleport_pressed
signal inventory_toggle_pressed
signal slot_selected(index: int)
signal consume_pressed
signal drop_pressed

const VERSION_LABEL := "v0.3.0-dev"
const DEFAULT_FEEDBACK := "Selecciona un espacio del inventario y usa [F] para consumir o [G] para soltar."
const FEEDBACK_DURATION_MS := 4500

@onready var panel_superior: PanelContainer = $PanelSuperior
@onready var title_label: Label = $PanelSuperior/VBox/TituloLabel
@onready var scenario_label: Label = $PanelSuperior/VBox/EscenarioLabel
@onready var distance_label: Label = $PanelSuperior/VBox/DistanciaLabel
@onready var stamina_label: Label = $PanelSuperior/VBox/ResistenciaLabel
@onready var stamina_bar: ProgressBar = $PanelSuperior/VBox/ResistenciaBar
@onready var hydration_label: Label = $PanelSuperior/VBox/HidratacionLabel
@onready var hydration_bar: ProgressBar = $PanelSuperior/VBox/HidratacionBar
@onready var energy_label: Label = $PanelSuperior/VBox/EnergiaLabel
@onready var energy_bar: ProgressBar = $PanelSuperior/VBox/EnergiaBar
@onready var fatigue_label: Label = $PanelSuperior/VBox/FatigaLabel
@onready var fatigue_bar: ProgressBar = $PanelSuperior/VBox/FatigaBar
@onready var weight_label: Label = $PanelSuperior/VBox/PesoLabel
@onready var fps_label: Label = $PanelSuperior/VBox/FpsLabel
@onready var status_label: Label = $PanelSuperior/VBox/EstadoLabel
@onready var vr_button: Button = $PanelSuperior/VBox/EntrarRvButton
@onready var warning_label: Label = $CentroNotificaciones/WarningLabel
@onready var rest_label: Label = $CentroNotificaciones/RestLabel
@onready var interaction_prompt_panel: PanelContainer = $PromptInteraccion
@onready var interact_label: Label = $PromptInteraccion/Texto
@onready var inventory_panel: PanelContainer = $PanelInventario
@onready var inventory_label: Label = $PanelInventario/VBox/InventarioLabel
@onready var slots_container: HBoxContainer = $PanelInventario/VBox/SlotsContainer
@onready var selected_icon: TextureRect = $PanelInventario/VBox/SelectedRow/SelectedIcon
@onready var selected_item_label: Label = $PanelInventario/VBox/SelectedRow/SelectedItemLabel
@onready var feedback_label: Label = $PanelInventario/VBox/FeedbackLabel
@onready var consume_button: Button = $PanelInventario/VBox/ActionsContainer/BtnConsumir
@onready var drop_button: Button = $PanelInventario/VBox/ActionsContainer/BtnSoltar
@onready var debug_physics_label: Label = $DebugPhysicsLabel
@onready var fade_rect: ColorRect = $FadeOverlay
@onready var touch_controls: Control = $ControlesTactiles
@onready var touch_inventory_button: Button = $ControlesTactiles/BtnMochila
@onready var touch_consume_button: Button = $ControlesTactiles/BtnConsumirTactil
@onready var touch_drop_button: Button = $ControlesTactiles/BtnSoltarTactil

var slot_buttons: Array[Button] = []
var _feedback_expires_at_ms: int = 0
var _inventory_open: bool = true


func _ready() -> void:
	title_label.text = "Ruta Segura El Cisne - %s" % VERSION_LABEL
	vr_button.pressed.connect(func(): enter_vr_pressed.emit())
	_connect_touch_button("BtnAdelante", Vector2(0, 1))
	_connect_touch_button("BtnAtras", Vector2(0, -1))
	_connect_touch_button("BtnIzq", Vector2(-1, 0))
	_connect_touch_button("BtnDer", Vector2(1, 0))
	$ControlesTactiles/BtnInteractuar.pressed.connect(func(): touch_interact_pressed.emit())
	$ControlesTactiles/BtnTeletransporte.pressed.connect(func(): touch_teleport_pressed.emit())
	touch_inventory_button.pressed.connect(func(): inventory_toggle_pressed.emit())
	touch_consume_button.pressed.connect(func(): consume_pressed.emit())
	touch_drop_button.pressed.connect(func(): drop_pressed.emit())
	consume_button.pressed.connect(func(): consume_pressed.emit())
	drop_button.pressed.connect(func(): drop_pressed.emit())

	_build_slot_buttons()
	_style_bar(stamina_bar, Color(0.24, 0.8, 0.45, 1.0))
	_style_bar(hydration_bar, Color(0.22, 0.65, 0.96, 1.0))
	_style_bar(energy_bar, Color(0.96, 0.7, 0.2, 1.0))
	_style_bar(fatigue_bar, Color(0.72, 0.42, 0.88, 1.0))

	touch_controls.visible = DisplayServer.is_touchscreen_available()
	interaction_prompt_panel.visible = false
	warning_label.visible = false
	rest_label.visible = false
	fade_rect.color = Color(0, 0, 0, 0)
	inventory_panel.visible = true
	set_feedback(DEFAULT_FEEDBACK, "info", 0)


func _connect_touch_button(button_name: String, direction: Vector2) -> void:
	var button := $ControlesTactiles.get_node(button_name) as Button
	button.button_down.connect(func(): touch_move_changed.emit(direction))
	button.button_up.connect(func(): touch_move_changed.emit(Vector2.ZERO))


func _build_slot_buttons() -> void:
	for child in slots_container.get_children():
		slots_container.remove_child(child)
		child.queue_free()
	slot_buttons.clear()
	for index in range(6):
		var button := Button.new()
		button.name = "Espacio%d" % (index + 1)
		button.custom_minimum_size = Vector2(62.0, 58.0)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.toggle_mode = true
		button.focus_mode = Control.FOCUS_NONE
		button.clip_text = true
		button.add_theme_font_size_override("font_size", 11)
		button.add_theme_constant_override("icon_max_width", 24)
		button.tooltip_text = "Espacio %d ([%d])" % [index + 1, index + 1]
		var captured_index: int = index
		button.pressed.connect(func(): slot_selected.emit(captured_index))
		slots_container.add_child(button)
		slot_buttons.append(button)


func _style_bar(bar: ProgressBar, fill_color: Color) -> void:
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.07, 0.11, 0.16, 0.95)
	background.corner_radius_top_left = 4
	background.corner_radius_top_right = 4
	background.corner_radius_bottom_left = 4
	background.corner_radius_bottom_right = 4
	var fill := StyleBoxFlat.new()
	fill.bg_color = fill_color
	fill.corner_radius_top_left = 4
	fill.corner_radius_top_right = 4
	fill.corner_radius_bottom_left = 4
	fill.corner_radius_bottom_right = 4
	bar.add_theme_stylebox_override("background", background)
	bar.add_theme_stylebox_override("fill", fill)
	bar.show_percentage = false


func _process(_delta: float) -> void:
	fps_label.text = "FPS: %d" % Engine.get_frames_per_second()
	if _feedback_expires_at_ms > 0 and Time.get_ticks_msec() >= _feedback_expires_at_ms:
		_feedback_expires_at_ms = 0
		set_feedback(DEFAULT_FEEDBACK, "info", 0)


func update_condition(cond: PlayerCondition, scenario_name: String) -> void:
	var max_stat: float = cond.config.max_stat_value
	scenario_label.text = "Escenario: %s (%s) | km %.3f" % [
		scenario_name,
		cond.current_scenario_id,
		cond.current_geo_km
	]
	distance_label.text = "Caminado: %.1f m | Representado: %.1f m" % [
		cond.walked_distance_m,
		cond.virtual_distance_m
	]
	stamina_bar.max_value = max_stat
	hydration_bar.max_value = max_stat
	energy_bar.max_value = max_stat
	fatigue_bar.max_value = max_stat
	stamina_bar.value = cond.stamina
	hydration_bar.value = cond.hydration
	energy_bar.value = cond.energy
	fatigue_bar.value = cond.fatigue
	stamina_label.text = "Resistencia: %.0f / %.0f  [descanso]" % [cond.stamina, max_stat]
	hydration_label.text = "Hidratacion: %.0f / %.0f  [bebidas]" % [cond.hydration, max_stat]
	energy_label.text = "Energia: %.0f / %.0f  [alimentos]" % [cond.energy, max_stat]
	fatigue_label.text = "Fatiga: %.0f / %.0f  [deseable: baja]" % [cond.fatigue, max_stat]
	var load_percent: float = cond.get_load_ratio() * 100.0
	weight_label.text = "Peso: %.2f / %.2f kg | Carga %.0f%% | Vel. x%.2f" % [
		cond.carried_weight_kg,
		cond.config.max_carried_weight_kg,
		load_percent,
		cond.get_weight_speed_multiplier(),
	]

	var inv: InventoryModel = cond.inventory
	inventory_label.text = "Inventario %d / %d | Peso %.2f / %.2f kg" % [
		inv.get_occupied_count(),
		inv.slot_count,
		inv.get_carried_weight_kg(),
		inv.max_weight_kg,
	]
	_update_slots_ui(cond)
	_update_selected_ui(cond)
	_update_alerts(cond)


func _update_slots_ui(cond: PlayerCondition) -> void:
	var inv: InventoryModel = cond.inventory
	for index in range(slot_buttons.size()):
		var button: Button = slot_buttons[index]
		if index >= inv.slot_count:
			button.visible = false
			continue
		button.visible = true
		var slot: Dictionary = inv.get_slot(index)
		var definition: ItemDefinition = inv.get_definition_for_slot(index)
		var is_selected: bool = index == inv.selected_index
		if slot.is_empty() or definition == null:
			button.text = "%d\n-" % (index + 1)
			button.icon = null
			button.tooltip_text = "Espacio %d: vacio" % (index + 1)
		else:
			button.text = "%s%d\n%s" % [">" if is_selected else "", index + 1, _short_item_name(definition)]
			button.icon = definition.icon
			button.tooltip_text = "%s | %.2f kg" % [definition.display_name, definition.unit_weight_kg]
		button.set_pressed_no_signal(is_selected)
		button.modulate = Color(1.0, 0.93, 0.55) if is_selected else Color(1, 1, 1)
		button.add_theme_color_override("font_color", Color(1.0, 0.9, 0.45) if is_selected else Color(0.92, 0.95, 0.98))
		button.add_theme_color_override("font_pressed_color", Color(1.0, 0.9, 0.45))


func _short_item_name(definition: ItemDefinition) -> String:
	match definition.item_id:
		"agua":
			return "Agua"
		"agua_grande":
			return "Agua gr."
		"manzana":
			return "Manzana"
		"sandwich":
			return "Sandwich"
		"bebida_isotonica":
			return "Isotonica"
		"botiquin":
			return "Botiquin"
		"kit_suministros":
			return "Kit sum."
		_:
			return definition.display_name


func _update_selected_ui(cond: PlayerCondition) -> void:
	var inv: InventoryModel = cond.inventory
	var definition: ItemDefinition = inv.get_selected_definition()
	if definition == null:
		selected_icon.texture = null
		selected_item_label.text = "Seleccion: (espacio %d vacio)" % (inv.selected_index + 1)
		consume_button.disabled = true
		drop_button.disabled = true
		touch_consume_button.disabled = true
		touch_drop_button.disabled = true
		return

	selected_icon.texture = definition.icon
	var consumption_text := ""
	if definition.consumable:
		consumption_text = " | Hidratacion +%.0f | Energia +%.0f" % [definition.hydration_delta, definition.energy_delta]
	else:
		consumption_text = " | NO CONSUMIBLE"
	selected_item_label.text = "Seleccion [%d]: %s (%.2f kg)%s" % [
		inv.selected_index + 1, definition.display_name, definition.unit_weight_kg, consumption_text
	]
	consume_button.disabled = not definition.consumable
	drop_button.disabled = not definition.droppable
	touch_consume_button.disabled = not definition.consumable
	touch_drop_button.disabled = not definition.droppable


func _update_alerts(cond: PlayerCondition) -> void:
	var warnings: PackedStringArray = PackedStringArray()
	if cond.hydration <= cond.config.low_hydration_warning:
		warnings.append("! HIDRATACION BAJA (%.0f/100) | Busca una bebida" % cond.hydration)
	if cond.energy <= cond.config.low_energy_warning:
		warnings.append("! ENERGIA BAJA (%.0f/100) | Busca alimento" % cond.energy)
	warning_label.visible = not warnings.is_empty()
	warning_label.text = "\n".join(warnings)

	rest_label.visible = cond.is_resting
	rest_label.text = ">> DESCANSO ACTIVO | Recuperando resistencia | Fatiga disminuyendo | [E] Finalizar"


func set_feedback(text_str: String, tone: String = "info", duration_ms: int = FEEDBACK_DURATION_MS) -> void:
	feedback_label.text = text_str
	var color := Color(0.86, 0.92, 0.98)
	match tone:
		"success":
			color = Color(0.55, 0.93, 0.68)
		"warning":
			color = Color(1.0, 0.8, 0.4)
		"error":
			color = Color(1.0, 0.55, 0.55)
	feedback_label.add_theme_color_override("font_color", color)
	_feedback_expires_at_ms = Time.get_ticks_msec() + duration_ms if duration_ms > 0 else 0


func set_inventory_open(open: bool) -> void:
	_inventory_open = open
	inventory_panel.visible = open
	touch_inventory_button.text = "Cerrar mochila" if open else "Abrir mochila"


func is_inventory_open() -> bool:
	return _inventory_open


func set_vr_status(supported: bool, message: String) -> void:
	vr_button.disabled = not supported
	vr_button.text = "Entrar en RV" if supported else "RV no disponible"
	status_label.text = message


func set_interaction_prompt(visible_flag: bool, text_str: String) -> void:
	interaction_prompt_panel.visible = visible_flag
	interact_label.text = text_str


func set_physics_debug_text(visible_flag: bool, text_str: String) -> void:
	if debug_physics_label:
		debug_physics_label.visible = visible_flag
		debug_physics_label.text = text_str


func play_fade_transition(on_midpoint: Callable) -> void:
	var tw := create_tween()
	tw.tween_property(fade_rect, "color:a", 1.0, 0.25)
	tw.tween_callback(on_midpoint)
	tw.tween_property(fade_rect, "color:a", 0.0, 0.30)
